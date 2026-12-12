import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:crypto/crypto.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:path_provider/path_provider.dart';

import 'firebase_options.dart';
import 'google_auth.dart';
import 'drive_backup.dart';
import 'store.dart';

/// Firestore ile kayıt bazında iki yönlü eşitleme.
///
/// Yapı: users/{uid}/{koleksiyon}/{kayıtId} = {d: kayıt, u: zaman, dev: cihaz}
///        users/{uid}/meta/settings          = {d: ortak ayarlar}
/// Her kaydın son eşitlenen hâlinin özeti (hash) telefonda tutulur; yalnızca değişen kayıtlar gönderilir.
/// Çakışmada son yazan kazanır. Fotoğraflar şimdilik sadece telefonda kalır.
class CloudSync extends ChangeNotifier {
  CloudSync._();
  static final CloudSync instance = CloudSync._();

  AppStore? _store;
  bool ready = false;
  String? error;
  bool syncing = false;
  DateTime? lastSync;
  bool _initialPulled = false;
  final Set<String> _firstSnapshots = {};
  final List<StreamSubscription> _subs = [];
  StreamSubscription<User?>? _authSub;
  Timer? _debounce;
  File? _stateFile;
  String _deviceId = '';
  Map<String, Map<String, String>> _last = {};

  User? get user => ready ? FirebaseAuth.instance.currentUser : null;
  bool get signedIn => user != null;

  static String canonical(dynamic v) {
    if (v is Map) {
      final keys = v.keys.map((k) => k.toString()).toList()..sort();
      return '{${keys.map((k) => '${jsonEncode(k)}:${canonical(v[k])}').join(',')}}';
    }
    if (v is List) return '[${v.map(canonical).join(',')}]';
    if (v is num && v == v.roundToDouble() && v.abs() < 1e15) return v.toInt().toString();
    return jsonEncode(v);
  }

  static String _hash(dynamic v) => sha1.convert(utf8.encode(canonical(v))).toString();

  Future<void> init(AppStore store) async {
    _store = store;
    try {
      await Firebase.initializeApp(options: DefaultFirebaseOptions.android);
      await FirebaseAppCheck.instance.activate(
        providerAndroid: appCheckDebugToken.isEmpty
            ? const AndroidPlayIntegrityProvider()
            : AndroidDebugProvider(debugToken: appCheckDebugToken),
      );
      ready = true;
    } catch (e) {
      error = '$e';
      debugPrint('Firebase başlatılamadı: $e');
      notifyListeners();
      return;
    }
    await _loadState();
    store.addListener(_onLocalChange);
    _authSub = FirebaseAuth.instance.authStateChanges().listen((u) {
      if (u != null) {
        _start(u.uid);
      } else {
        _stop();
      }
      notifyListeners();
    });
  }

  // ---------- Giriş / çıkış ----------
  /// Android'in kendi Google hesap seçicisiyle giriş (tarayıcı açılmaz).
  Future<void> signIn() async {
    if (!ready) throw StateError(error ?? 'Firebase hazır değil');
    final gs = await googleSignIn();
    // Drive yedek izni de aynı giriş penceresinde istenir
    final account = await gs.authenticate(scopeHint: [DriveBackup.scope]);
    final idToken = account.authentication.idToken;
    if (idToken == null) throw StateError('Google kimlik bilgisi alınamadı');
    await FirebaseAuth.instance.signInWithCredential(GoogleAuthProvider.credential(idToken: idToken));
  }

  Future<void> signOut() async {
    if (!ready) return;
    _stop();
    _last = {};
    await _saveState();
    try {
      await GoogleSignIn.instance.signOut();
    } catch (_) {}
    await FirebaseAuth.instance.signOut();
    notifyListeners();
  }

  // ---------- Durum dosyası ----------
  Future<void> _loadState() async {
    final dir = await getApplicationDocumentsDirectory();
    _stateFile = File('${dir.path}/sync_state.json');
    try {
      if (await _stateFile!.exists()) {
        final m = jsonDecode(await _stateFile!.readAsString()) as Map<String, dynamic>;
        _deviceId = m['device'] as String? ?? '';
        final last = (m['last'] as Map?) ?? {};
        _last = {
          for (final e in last.entries) e.key.toString(): Map<String, String>.from(e.value as Map),
        };
        final ls = m['lastSync'] as String?;
        if (ls != null) lastSync = DateTime.tryParse(ls);
      }
    } catch (_) {}
    if (_deviceId.isEmpty) {
      _deviceId = List.generate(12, (_) => Random.secure().nextInt(36).toRadixString(36)).join();
      await _saveState();
    }
  }

  Future<void> _saveState() async {
    final f = _stateFile;
    if (f == null) return;
    try {
      await f.writeAsString(jsonEncode({
        'device': _deviceId,
        'last': _last,
        'lastSync': lastSync?.toIso8601String(),
      }));
    } catch (_) {}
  }

  // ---------- Dinleme (buluttan gelen) ----------
  DocumentReference<Map<String, dynamic>> _root(String uid) =>
      FirebaseFirestore.instance.collection('users').doc(uid);

  void _start(String uid) {
    _stop();
    _initialPulled = false;
    _firstSnapshots.clear();
    final root = _root(uid);
    for (final c in AppStore.syncCollections) {
      _subs.add(root.collection(c).snapshots().listen(
            (snap) => _onRemote(c, snap),
            onError: (e) => _setError('$e'),
          ));
    }
    _subs.add(root.collection('meta').doc('settings').snapshots().listen(
          (doc) => _onRemoteSettings(doc),
          onError: (e) => _setError('$e'),
        ));
  }

  void _stop() {
    for (final s in _subs) {
      s.cancel();
    }
    _subs.clear();
    _initialPulled = false;
  }

  void _setError(String e) {
    error = e;
    syncing = false;
    notifyListeners();
  }

  void _markFirst(String key) {
    if (_initialPulled) return;
    _firstSnapshots.add(key);
    if (_firstSnapshots.length >= AppStore.syncCollections.length + 1) {
      _initialPulled = true;
      push(); // telefondaki, bulutta olmayan kayıtları gönder
    }
  }

  void _onRemote(String c, QuerySnapshot<Map<String, dynamic>> snap) {
    final store = _store;
    if (store == null) return;
    final last = _last[c] ??= {};
    final changes = <(String, String, Map<String, dynamic>?)>[];
    for (final ch in snap.docChanges) {
      final doc = ch.doc;
      if (doc.metadata.hasPendingWrites) continue; // kendi yazdığımız, henüz onaylanmamış
      final id = doc.id;
      if (ch.type == DocumentChangeType.removed) {
        if (store.collectionMap(c).containsKey(id)) changes.add((c, id, null));
        last.remove(id);
        continue;
      }
      final raw = doc.data()?['d'];
      if (raw is! Map) continue;
      final data = Map<String, dynamic>.from(raw);
      final h = _hash(data);
      if (last[id] == h) continue; // zaten bizde aynısı var
      changes.add((c, id, data));
      last[id] = h;
    }
    if (changes.isNotEmpty) {
      store.applyRemoteBatch(changes);
      // Uygulanan kayıtların yerel hâlinin özetini sakla (temsil farklarına karşı)
      final local = store.collectionMap(c);
      for (final (_, id, d) in changes) {
        if (d != null && local.containsKey(id)) last[id] = _hash(local[id]);
      }
      _touch();
    }
    _markFirst(c);
  }

  void _onRemoteSettings(DocumentSnapshot<Map<String, dynamic>> doc) {
    final store = _store;
    if (store == null) return;
    if (!doc.metadata.hasPendingWrites && doc.exists) {
      final raw = doc.data()?['d'];
      if (raw is Map) {
        final data = Map<String, dynamic>.from(raw);
        final last = _last['_meta'] ??= {};
        final h = _hash(data);
        if (last['settings'] != h) {
          store.applyRemoteBatch(const [], sharedSettings: data);
          last['settings'] = _hash(store.sharedSettings());
          _touch();
        }
      }
    }
    _markFirst('_meta');
  }

  void _touch() {
    lastSync = DateTime.now();
    _saveState();
    notifyListeners();
  }

  // ---------- Gönderme (telefondan bulut) ----------
  void _onLocalChange() {
    if (!signedIn) return;
    _debounce?.cancel();
    _debounce = Timer(const Duration(seconds: 3), push);
  }

  Future<void> push() async {
    final store = _store;
    final u = user;
    if (store == null || u == null || !_initialPulled || syncing) return;
    syncing = true;
    error = null;
    notifyListeners();
    try {
      final root = _root(u.uid);
      final ops = <(DocumentReference<Map<String, dynamic>>, Map<String, dynamic>?)>[];
      final newLast = <String, Map<String, String>>{};
      for (final c in AppStore.syncCollections) {
        final current = store.collectionMap(c);
        final last = _last[c] ?? {};
        final nl = <String, String>{};
        current.forEach((id, data) {
          final h = _hash(data);
          nl[id] = h;
          if (last[id] != h) {
            ops.add((root.collection(c).doc(id), {'d': data, 'u': FieldValue.serverTimestamp(), 'dev': _deviceId}));
          }
        });
        for (final id in last.keys) {
          if (!current.containsKey(id)) ops.add((root.collection(c).doc(id), null));
        }
        newLast[c] = nl;
      }
      final shared = store.sharedSettings();
      final sh = _hash(shared);
      if ((_last['_meta'] ?? {})['settings'] != sh) {
        ops.add((root.collection('meta').doc('settings'), {'d': shared, 'u': FieldValue.serverTimestamp(), 'dev': _deviceId}));
      }
      newLast['_meta'] = {'settings': sh};

      for (var i = 0; i < ops.length; i += 400) {
        final batch = FirebaseFirestore.instance.batch();
        for (final (ref, data) in ops.sublist(i, min(i + 400, ops.length))) {
          if (data == null) {
            batch.delete(ref);
          } else {
            batch.set(ref, data);
          }
        }
        await batch.commit();
      }
      _last = newLast;
      lastSync = DateTime.now();
      await _saveState();
    } catch (e) {
      error = '$e';
    } finally {
      syncing = false;
      notifyListeners();
    }
  }

  /// "Şimdi eşitle": dinleyicileri yeniden kurar ve gönderir.
  Future<void> syncNow() async {
    final u = user;
    if (u == null) return;
    _start(u.uid);
  }

  @override
  void dispose() {
    _authSub?.cancel();
    _stop();
    super.dispose();
  }
}
