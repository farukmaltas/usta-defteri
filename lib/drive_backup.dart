import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import 'google_auth.dart';
import 'store.dart';

/// Kullanıcının KENDİ Google Drive'ına otomatik yedek.
/// Yedekler Drive'daki gizli uygulama klasörüne (appDataFolder) yazılır:
/// kullanıcı Drive'da göremez/yanlışlıkla silemez, başka uygulamalar erişemez,
/// yer kullanıcının kendi Drive kotasından kullanılır. Son 5 yedek tutulur.
class DriveFile {
  final String id;
  final String name;
  final int size;
  final DateTime? created;
  DriveFile(this.id, this.name, this.size, this.created);
}

class DriveBackup extends ChangeNotifier {
  DriveBackup._();
  static final DriveBackup instance = DriveBackup._();

  static const _scope = 'https://www.googleapis.com/auth/drive.appdata';
  static const _keep = 5;

  bool busy = false;
  String? error;

  Future<Map<String, String>> _headers({bool prompt = false}) async {
    final gs = await googleSignIn();
    final h = await gs.authorizationClient.authorizationHeaders([_scope], promptIfNecessary: prompt);
    if (h == null) throw StateError('Drive izni verilmedi');
    return h;
  }

  /// İlk bağlantı: kullanıcıdan Drive izni ister, açar ve hemen yedekler.
  Future<void> connect(AppStore store) async {
    await _headers(prompt: true);
    store.settings.driveEnabled = true;
    store.saveSettings();
    await backupNow(store, prompt: true);
  }

  void disable(AppStore store) {
    store.settings.driveEnabled = false;
    store.saveSettings();
    notifyListeners();
  }

  Future<void> backupNow(AppStore store, {bool prompt = true}) async {
    if (busy) return;
    busy = true;
    error = null;
    notifyListeners();
    try {
      final h = await _headers(prompt: prompt);
      final bytes = await store.createBackupZip();
      final name = store.backupZipName;
      // Devam ettirilebilir yükleme (büyük yedekler için güvenli)
      final init = await http.post(
        Uri.parse('https://www.googleapis.com/upload/drive/v3/files?uploadType=resumable'),
        headers: {
          ...h,
          'Content-Type': 'application/json; charset=UTF-8',
          'X-Upload-Content-Type': 'application/zip',
          'X-Upload-Content-Length': '${bytes.length}',
        },
        body: jsonEncode({'name': name, 'parents': ['appDataFolder'], 'mimeType': 'application/zip'}),
      );
      final loc = init.headers['location'];
      if (init.statusCode >= 300 || loc == null) {
        throw HttpException('Drive ${init.statusCode}: ${_short(init.body)}');
      }
      final up = await http.put(Uri.parse(loc), headers: {'Content-Type': 'application/zip'}, body: bytes);
      if (up.statusCode >= 300) throw HttpException('Drive ${up.statusCode}: ${_short(up.body)}');
      store.settings
        ..driveLastBackup = DateTime.now().toIso8601String()
        ..driveLastSize = bytes.length;
      store.saveSettings();
      await _prune(h);
    } catch (e) {
      error = '$e';
      rethrow;
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  String _short(String s) => s.length > 200 ? s.substring(0, 200) : s;

  Future<List<DriveFile>> list({bool prompt = true}) async {
    final h = await _headers(prompt: prompt);
    return _list(h);
  }

  Future<List<DriveFile>> _list(Map<String, String> h) async {
    final r = await http.get(
      Uri.parse('https://www.googleapis.com/drive/v3/files'
          '?spaces=appDataFolder&pageSize=50&orderBy=createdTime%20desc'
          '&fields=files(id,name,size,createdTime)'),
      headers: h,
    );
    if (r.statusCode >= 300) throw HttpException('Drive ${r.statusCode}: ${_short(r.body)}');
    final files = (jsonDecode(r.body)['files'] as List?) ?? [];
    return files.map((f) {
      final m = Map<String, dynamic>.from(f as Map);
      return DriveFile(
        m['id'] as String,
        m['name'] as String? ?? '',
        int.tryParse('${m['size'] ?? 0}') ?? 0,
        DateTime.tryParse(m['createdTime'] as String? ?? '')?.toLocal(),
      );
    }).toList();
  }

  Future<void> _prune(Map<String, String> h) async {
    try {
      final files = await _list(h);
      for (final f in files.skip(_keep)) {
        await http.delete(Uri.parse('https://www.googleapis.com/drive/v3/files/${f.id}'), headers: h);
      }
    } catch (_) {}
  }

  /// Seçilen Drive yedeğini indirip geri yükler (mevcut verinin yerine geçer).
  Future<void> restore(AppStore store, DriveFile f) async {
    busy = true;
    notifyListeners();
    try {
      final h = await _headers(prompt: true);
      final r = await http.get(Uri.parse('https://www.googleapis.com/drive/v3/files/${f.id}?alt=media'), headers: h);
      if (r.statusCode >= 300) throw HttpException('Drive ${r.statusCode}');
      final tmp = File('${(await getTemporaryDirectory()).path}/drive_restore.zip');
      await tmp.writeAsBytes(r.bodyBytes, flush: true);
      await store.restoreBackup(tmp.path);
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  /// Açılışta/arka plana geçerken: açıksa ve son yedek 24 saatten eskiyse sessizce yedekler.
  Future<void> autoIfDue(AppStore store) async {
    final s = store.settings;
    if (!s.driveEnabled || busy) return;
    final last = DateTime.tryParse(s.driveLastBackup);
    if (last != null && DateTime.now().difference(last) < const Duration(hours: 24)) return;
    try {
      await backupNow(store, prompt: false);
    } catch (e) {
      debugPrint('Otomatik Drive yedeği yapılamadı: $e');
    }
  }
}
