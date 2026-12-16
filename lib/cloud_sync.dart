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
/// Çakışmada son yazan kazanır (işlerde ödemeler birleştirilir). Fotoğraflar sadece telefonda kalır.
///
/// Maliyet: her koleksiyon için en son görülen sunucu zamanı (imleç) saklanır; açılışta sadece
/// o zamandan sonra değişen kayıtlar okunur. Silmeler kaydı yok etmek yerine "silindi" işaretiyle
/// yazılır ki diğer telefonlar bu sorguda silmeyi de görsün.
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
  /// Gönderilmeyi bekleyen yerel değişiklik var mı (gönderim sürerken gelenler kaybolmasın)
  bool _dirty = false;
  /// Bekleyen (sunucu onayı gelmemiş) gönderim sayısı
  int pendingWrites = 0;
  final List<StreamSubscription> _subs = [];
  StreamSubscription<User?>? _authSub;
  Timer? _debounce;
  File? _stateFile;
  String _deviceId = '';
  Map<String, Map<String, String>> _last = {};
  /// Koleksiyon başına en son görülen sunucu yazma zamanı (ms)
  Map<String, int> _cursor = {};
  /// İmleçsiz (tam liste) dinlenen koleksiyonlar: sadece bunlarda eksik kayıt = silinmiş sayılır
  final Set<String> _fullListen = {};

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
    // Veri dosyası bozuk açıldıysa: buluttaki her şeyi yeniden indir (kurtarma),
    // ama kullanıcı karar verene kadar buluta hiçbir şey gönderme / silme.
    if (!store.safeToWrite) {
      _last = {};
      _cursor = {};
    }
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

  /// Telefondaki Google hesabını seçtirir; buluta giriş yapılan hesapla aynıysa true.
  Future<bool> verifyGoogleAccount() async {
    final u = user;
    if (u == null) return false;
    final gs = await googleSignIn();
    final account = await gs.authenticate();
    final idToken = account.authentication.idToken;
    if (idToken == null) return false;
    // Kimliği Firebase'e de doğrulat (sahte hesap seçimine karşı)
    final cred = await u.reauthenticateWithCredential(GoogleAuthProvider.credential(idToken: idToken));
    return cred.user?.uid == u.uid;
  }

  /// Google Play gereği: buluttaki tüm veriler, Drive yedekleri ve hesap kalıcı olarak silinir.
  /// Telefondaki veriler silinmez.
  Future<void> deleteCloudAccount() async {
    final u = user;
    if (u == null) return;
    _stop();
    _debounce?.cancel();
    // 1) Kimliği tazele (Firebase, hesap silmek için yakın zamanda giriş ister)
    final gs = await googleSignIn();
    final account = await gs.authenticate(scopeHint: [DriveBackup.scope]);
    final idToken = account.authentication.idToken;
    if (idToken == null) throw StateError('Google kimlik bilgisi alınamadı');
    await u.reauthenticateWithCredential(GoogleAuthProvider.credential(idToken: idToken));
    // 2) Buluttaki kayıtlar
    final root = _root(u.uid);
    for (final c in [...AppStore.syncCollections, 'meta']) {
      while (true) {
        final snap = await root.collection(c).limit(400).get(const GetOptions(source: Source.server));
        if (snap.docs.isEmpty) break;
        final batch = FirebaseFirestore.instance.batch();
        for (final d in snap.docs) {
          batch.delete(d.reference);
        }
        await batch.commit();
      }
    }
    // 3) Drive yedekleri
    try {
      await DriveBackup.instance.deleteAll();
    } catch (e) {
      debugPrint('Drive yedekleri silinemedi: $e');
    }
    final store = _store;
    if (store != null) DriveBackup.instance.disable(store);
    // 4) Hesap
    await u.delete();
    _last = {};
    _cursor = {};
    lastSync = null;
    await _saveState();
    try {
      await GoogleSignIn.instance.disconnect(); // verilen izinler de geri alınır
    } catch (_) {}
    notifyListeners();
  }

  Future<void> signOut() async {
    if (!ready) return;
    _stop();
    _last = {};
    _cursor = {};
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
        final cur = (m['cursor'] as Map?) ?? {};
        _cursor = {for (final e in cur.entries) e.key.toString(): (e.value as num).toInt()};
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
        'cursor': _cursor,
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
    _fullListen.clear();
    for (final c in AppStore.syncCollections) {
      final cur = _cursor[c];
      Query<Map<String, dynamic>> q = root.collection(c);
      if (cur == null || _last[c] == null) {
        _fullListen.add(c); // ilk eşitleme: tam liste (bir kez)
      } else {
        // Saat farkı ve geç onaylanan yazmalar için 10 dk pay
        q = q.where('u', isGreaterThan: Timestamp.fromMillisecondsSinceEpoch(cur - 10 * 60 * 1000));
      }
      _subs.add(q.snapshots(includeMetadataChanges: true).listen(
            (snap) => _onRemote(c, snap),
            onError: (e) => _setError('$e'),
          ));
    }
    _subs.add(root.collection('meta').doc('settings').snapshots(includeMetadataChanges: true).listen(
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
    final merged = <String, String>{}; // birleştirilen iş → bulut sürümünün özeti
    Map<String, Map<String, dynamic>>? localMap;
    var maxU = _cursor[c] ?? 0;
    for (final ch in snap.docChanges) {
      final doc = ch.doc;
      if (doc.metadata.hasPendingWrites) continue; // kendi yazdığımız, henüz onaylanmamış
      final id = doc.id;
      if (ch.type == DocumentChangeType.removed) {
        if (store.collectionMap(c).containsKey(id)) changes.add((c, id, null));
        last.remove(id);
        continue;
      }
      final docData = doc.data();
      final u = docData?['u'];
      if (u is Timestamp && u.millisecondsSinceEpoch > maxU) maxU = u.millisecondsSinceEpoch;
      // "Silindi" işareti: başka telefonda silinmiş
      if (docData?['del'] == true) {
        if (store.collectionMap(c).containsKey(id)) changes.add((c, id, null));
        last.remove(id);
        continue;
      }
      final raw = docData?['d'];
      if (raw is! Map) continue;
      final data = Map<String, dynamic>.from(raw);
      final h = _hash(data);
      if (last[id] == h) continue; // zaten bizde aynısı var
      // Bu telefonda da değişmiş (henüz gönderilmemiş) bir iş: üstüne yazma, birleştir
      if (c == 'jobs' && last[id] != null) {
        localMap ??= store.collectionMap(c);
        final local = localMap[id];
        if (local != null && _hash(local) != last[id]) {
          changes.add((c, id, AppStore.mergeJobJson(data, local)));
          merged[id] = h;
          continue;
        }
      }
      changes.add((c, id, data));
      last[id] = h;
    }
    // Başka telefonda, bu uygulama kapalıyken silinmiş kayıtlar:
    // sunucudan gelen ilk tam listede yoksa ve burada değiştirilmemişse, burada da silinir.
    if (!snap.metadata.isFromCache && !_firstSnapshots.contains(c) && _fullListen.contains(c)) {
      final present = {for (final d in snap.docs) d.id};
      final local = store.collectionMap(c);
      for (final id in last.keys.toList()) {
        if (present.contains(id)) continue;
        final cur = local[id];
        if (cur == null) {
          last.remove(id);
        } else if (_hash(cur) == last[id]) {
          changes.add((c, id, null));
          last.remove(id);
        }
        // Burada değiştirilmişse kalır ve tekrar gönderilir (düzenleme kazanır)
      }
    }
    if (changes.isNotEmpty) {
      store.applyRemoteBatch(changes);
      // Uygulanan kayıtların yerel hâlinin özetini sakla (temsil farklarına karşı)
      final local = store.collectionMap(c);
      for (final (_, id, d) in changes) {
        if (d != null && local.containsKey(id) && !merged.containsKey(id)) last[id] = _hash(local[id]);
      }
      // Birleştirilen işler: "bulutta bu var" olarak işaretlenir, birleşik hâli buluta gönderilir
      if (merged.isNotEmpty) {
        last.addAll(merged);
        _dirty = true;
        _debounce?.cancel();
        _debounce = Timer(const Duration(seconds: 2), push);
      }
      _touch();
    }
    // Sunucudan gelen listeyle imleci ilerlet (bir sonraki açılışta sadece yeniler okunur)
    if (!snap.metadata.isFromCache && maxU > (_cursor[c] ?? 0)) {
      _cursor[c] = maxU;
      _saveState();
    }
    // İlk eşitleme yalnızca sunucudan gelen güncel listeyle sayılır (önbellek eski olabilir)
    if (!snap.metadata.isFromCache) _markFirst(c);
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
    if (!doc.metadata.isFromCache) _markFirst('_meta');
  }

  void _touch() {
    lastSync = DateTime.now();
    _saveState();
    notifyListeners();
  }

  // ---------- Gönderme (telefondan bulut) ----------
  void _onLocalChange() {
    if (!signedIn) return;
    _dirty = true;
    _debounce?.cancel();
    _debounce = Timer(const Duration(seconds: 3), push);
  }

  Future<void> push() async {
    final store = _store;
    final u = user;
    if (store == null || u == null || !_initialPulled || syncing) return;
    if (!store.safeToWrite) return; // bozuk veri buluta yansıtılmaz
    syncing = true;
    _dirty = false;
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
          if (!current.containsKey(id)) {
            ops.add((root.collection(c).doc(id), {'del': true, 'u': FieldValue.serverTimestamp(), 'dev': _deviceId}));
          }
        }
        newLast[c] = nl;
      }
      final shared = store.sharedSettings();
      final sh = _hash(shared);
      if ((_last['_meta'] ?? {})['settings'] != sh) {
        ops.add((root.collection('meta').doc('settings'), {'d': shared, 'u': FieldValue.serverTimestamp(), 'dev': _deviceId}));
      }
      newLast['_meta'] = {'settings': sh};

      // Firestore yazmaları önce telefona kaydeder, internet gelince kendisi gönderir
      // (uygulama kapansa bile). Bu yüzden sunucu onayı beklenmeden devam edilir;
      // internet yokken "eşitleniyor" takılı kalmaz, yeni değişiklikler atlanmaz.
      final commits = <Future<void>>[];
      for (var i = 0; i < ops.length; i += 400) {
        final batch = FirebaseFirestore.instance.batch();
        for (final (ref, data) in ops.sublist(i, min(i + 400, ops.length))) {
          if (data == null) {
            batch.delete(ref);
          } else {
            batch.set(ref, data);
          }
        }
        commits.add(batch.commit());
      }
      _last = newLast;
      await _saveState();
      if (commits.isNotEmpty) {
        pendingWrites += commits.length;
        Future.wait(commits).then((_) {
          lastSync = DateTime.now();
          _saveState();
        }).catchError((e) {
          // Reddedildi (ör. izin/oturum): bir sonraki gönderimde tüm kayıtlar yeniden karşılaştırılsın
          error = '$e';
          for (final c in newLast.keys) {
            _last[c] = {for (final id in (newLast[c] ?? {}).keys) id: ''};
          }
          _dirty = true;
          _debounce?.cancel();
          _debounce = Timer(const Duration(seconds: 60), push);
        }).whenComplete(() {
          pendingWrites -= commits.length;
          notifyListeners();
        });
      } else {
        lastSync = DateTime.now();
      }
    } catch (e) {
      error = '$e';
      _dirty = true;
    } finally {
      syncing = false;
      notifyListeners();
      // Gönderim sırasında yeni değişiklik olduysa onu da gönder
      if (_dirty && signedIn) {
        _debounce?.cancel();
        _debounce = Timer(const Duration(seconds: 3), push);
      }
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
