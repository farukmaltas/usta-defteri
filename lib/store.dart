import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:path_provider/path_provider.dart';

import 'backup_crypto.dart';
import 'models.dart';
import 'utils.dart' show foldTr;

/// Tüm veriyi telefonda tek bir JSON dosyasında tutar (sunucu yok).
class AppStore extends ChangeNotifier {
  static const int freeMonthlyJobLimit = 10;
  /// Tanıtım kampanyası: ilk kullanımdan itibaren bu kadar gün tüm Pro özellikleri ücretsiz.
  static const int trialDays = 14;

  /// Tam sürüm derlemesi (--dart-define=FULL_EDITION=true): tüm Pro özellikleri süresiz açık.
  static const bool fullEdition = bool.fromEnvironment('FULL_EDITION');
  static const String _fileName = 'usta_data.json';

  final List<Customer> customers = [];
  final List<Job> jobs = [];
  final List<CatalogItem> catalog = [];
  final List<Expense> expenses = [];
  final List<Worker> workers = [];
  final List<WorkerEntry> workerEntries = [];
  AppSettings settings = AppSettings();

  late Directory _dir;
  Future<void> _saveQueue = Future.value();

  /// Veri dosyası okunamadıysa nedeni. Doluyken diske YAZILMAZ, fotoğraf temizliği
  /// ve buluta gönderim yapılmaz; kullanıcı karar verene kadar eski dosya korunur.
  String? loadError;

  /// Okunurken atlanan bozuk kayıt sayısı (dosyanın geri kalanı yüklendi).
  int skippedRecords = 0;
  bool get safeToWrite => loadError == null;
  final Random _rnd = Random();

  /// Testlerde ve ekran görüntüsü üretiminde dosya klasörünü elle vermek için.
  @visibleForTesting
  void attachDirectory(Directory d) => _dir = d;

  Future<void> load() async {
    _dir = await getApplicationDocumentsDirectory();
    await Directory('${_dir.path}/photos').create(recursive: true);
    final f = File('${_dir.path}/$_fileName');
    final tmp = File('${f.path}.tmp');
    if (await f.exists()) {
      try {
        _applyData(jsonDecode(await f.readAsString()) as Map<String, dynamic>);
      } catch (e) {
        debugPrint('Veri okunamadı: $e');
        // Bozuk dosyanın kopyası saklanır, hiçbir şey üstüne yazılmaz
        try {
          await f.copy('${_dir.path}/usta_data_bozuk_${_stamp()}.json');
        } catch (_) {}
        // Yarım kalmış son kayıt (tmp) sağlamsa ondan kurtar
        var recovered = false;
        if (await tmp.exists()) {
          try {
            _applyData(jsonDecode(await tmp.readAsString()) as Map<String, dynamic>);
            recovered = true;
          } catch (_) {}
        }
        if (!recovered) loadError = '$e';
      }
    } else if (await tmp.exists()) {
      try {
        _applyData(jsonDecode(await tmp.readAsString()) as Map<String, dynamic>);
      } catch (_) {}
    }
    if (skippedRecords > 0) {
      try {
        if (await f.exists()) await f.copy('${_dir.path}/usta_data_once_${_stamp()}.json');
      } catch (_) {}
    }
    // Satın alma altyapısı henüz yok: eski test anahtarından kalan Pro kapatılır.
    settings.isPro = false;
    if (settings.trialStart == null) {
      settings.trialStart = DateTime.now();
      _changed();
    }
    notifyListeners();
  }

  /// Denemenin kalan günü (0 = bitti).
  int get trialDaysLeft {
    final start = settings.trialStart;
    if (start == null) return trialDays;
    final end = start.add(const Duration(days: trialDays));
    final left = end.difference(DateTime.now());
    if (left.isNegative) return 0;
    return (left.inHours / 24).ceil();
  }

  bool get inTrial => !fullEdition && !settings.isPro && trialDaysLeft > 0;

  /// Satın alınmış Pro ya da süren tanıtım denemesi.
  bool get isProActive => fullEdition || settings.isPro || trialDaysLeft > 0;

  /// Kayıtları tek tek okur; bozuk bir kayıt diğerlerini götürmez.
  List<T> _parse<T>(dynamic v, T Function(Map<String, dynamic>) f) {
    final out = <T>[];
    if (v is! List) return out;
    for (final e in v) {
      try {
        out.add(f(Map<String, dynamic>.from(e as Map)));
      } catch (err) {
        skippedRecords++;
        debugPrint('Bozuk kayıt atlandı: $err');
      }
    }
    return out;
  }

  void _applyData(Map<String, dynamic> data) {
    // Önce hepsi okunur, sonra değiştirilir (yarıda hata olursa mevcut veri bozulmaz)
    final cu = _parse(data['customers'], Customer.fromJson);
    final jo = _parse(data['jobs'], Job.fromJson);
    final ca = _parse(data['catalog'], CatalogItem.fromJson);
    final ex = _parse(data['expenses'], Expense.fromJson);
    final wo = _parse(data['workers'], Worker.fromJson);
    final we = _parse(data['workerEntries'], WorkerEntry.fromJson);
    AppSettings? st;
    if (data['settings'] is Map) {
      try {
        st = AppSettings.fromJson(Map<String, dynamic>.from(data['settings'] as Map));
      } catch (_) {}
    }
    customers
      ..clear()
      ..addAll(cu);
    jobs
      ..clear()
      ..addAll(jo);
    catalog
      ..clear()
      ..addAll(ca);
    expenses
      ..clear()
      ..addAll(ex);
    workers
      ..clear()
      ..addAll(wo);
    workerEntries
      ..clear()
      ..addAll(we);
    if (st != null) settings = st;
  }

  Map<String, dynamic> _dataMap() => {
        'version': 2,
        'customers': customers.map((c) => c.toJson()).toList(),
        'jobs': jobs.map((j) => j.toJson()).toList(),
        'catalog': catalog.map((c) => c.toJson()).toList(),
        'expenses': expenses.map((e) => e.toJson()).toList(),
        'workers': workers.map((w) => w.toJson()).toList(),
        'workerEntries': workerEntries.map((w) => w.toJson()).toList(),
        'settings': settings.toJson(),
      };

  String newId() =>
      '${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}${_rnd.nextInt(1 << 20).toRadixString(36)}';

  void _changed() {
    notifyListeners();
    if (!safeToWrite) return; // bozuk dosyanın üstüne yazma
    _saveQueue = _saveQueue.then((_) async {
      try {
        await _writeNow();
      } catch (e) {
        debugPrint('Kaydetme hatası: $e');
      }
    });
  }

  Future<void> _writeNow() async {
    final f = File('${_dir.path}/$_fileName');
    final tmp = File('${f.path}.tmp');
    await tmp.writeAsString(jsonEncode(_dataMap()), flush: true);
    await tmp.rename(f.path);
  }

  /// Bozuk dosya uyarısından sonra kullanıcı mevcut (boş/kurtarılan) veriyle devam etmeyi seçti.
  void acceptLoadError() {
    loadError = null;
    _changed();
  }

  // ---------- Yedekleme ----------
  /// Tüm veri + fotoğraflar + logo tek bir .json dosyasına yazılır.
  Future<File> createBackup() async {
    await _saveQueue;
    final photos = <String, String>{};
    for (final j in jobs) {
      for (final name in [...j.beforePhotos, ...j.afterPhotos, if (j.signature != null) j.signature!]) {
        final f = photoFile(name);
        if (await f.exists()) photos[name] = base64Encode(await f.readAsBytes());
      }
    }
    String? logo;
    if (settings.hasLogo && await logoFile.exists()) logo = base64Encode(await logoFile.readAsBytes());
    final now = DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    final stamp = '${now.year}${two(now.month)}${two(now.day)}_${two(now.hour)}${two(now.minute)}';
    final tmpDir = await getTemporaryDirectory();
    final out = File('${tmpDir.path}/usta_yedek_$stamp.json');
    await out.writeAsString(jsonEncode({
      'app': 'usta_defteri',
      'createdAt': now.toIso8601String(),
      'data': _dataMap(),
      'photos': photos,
      'logo': logo,
    }));
    return out;
  }

  String _stamp() {
    final now = DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    return '${now.year}${two(now.month)}${two(now.day)}_${two(now.hour)}${two(now.minute)}';
  }

  String get backupZipName => 'usta_defteri_yedek_${_stamp()}.zip';
  /// Parolalı yedeğin adı (zip değil, şifreli dosya)
  String get backupEncName => 'usta_defteri_yedek_${_stamp()}.udyedek';

  /// Paylaşmak/indirmek için yedek: parola verilirse şifrelenir.
  Future<Uint8List> createBackupBytes({String? password}) async {
    final zip = await createBackupZip();
    if (password == null || password.isEmpty) return zip;
    return BackupCrypto.encrypt(zip, password);
  }

  /// Profesyonel yedek: data.json + photos/ klasörü + logo, tek .zip dosyası.
  Future<Uint8List> createBackupZip() async {
    await _saveQueue;
    final archive = Archive();
    void add(String name, List<int> bytes) => archive.addFile(ArchiveFile(name, bytes.length, bytes));
    final manifest = utf8.encode(jsonEncode({
      'app': 'usta_defteri',
      'format': 'zip-1',
      'createdAt': DateTime.now().toIso8601String(),
      'data': _dataMap(),
    }));
    add('data.json', manifest);
    for (final j in jobs) {
      for (final name in [...j.beforePhotos, ...j.afterPhotos, if (j.signature != null) j.signature!]) {
        final f = photoFile(name);
        if (await f.exists()) add('photos/$name', await f.readAsBytes());
      }
    }
    if (settings.hasLogo && await logoFile.exists()) add('logo.img', await logoFile.readAsBytes());
    final List<int>? zipped = ZipEncoder().encode(archive);
    return Uint8List.fromList(zipped ?? const []);
  }

  /// Zip yedeği geçici klasöre yazar (paylaşmak için).
  Future<File> createBackupZipFile({String? password}) async {
    final enc = password != null && password.isNotEmpty;
    final bytes = await createBackupBytes(password: password);
    final f = File('${(await getTemporaryDirectory()).path}/${enc ? backupEncName : backupZipName}');
    await f.writeAsBytes(bytes, flush: true);
    return f;
  }

  /// .zip ya da eski .json yedeği geri yükler.
  /// [merge] true: yedekteki kayıtlar eklenir/güncellenir, yedekte olmayanlar KORUNUR.
  /// [merge] false: mevcut veri yedektekiyle değiştirilir.
  /// Her iki durumda da bu telefona özel ayarlar (kilit/PIN, Drive, deneme) korunur.
  Future<void> restoreBackup(String path, {bool merge = false, String? password}) async {
    var raw = await File(path).readAsBytes();
    if (BackupCrypto.isEncrypted(raw)) {
      if (password == null || password.isEmpty) throw const PasswordRequiredException();
      raw = await BackupCrypto.decrypt(raw, password);
    }
    final isZip = raw.length > 4 && raw[0] == 0x50 && raw[1] == 0x4B; // "PK"
    if (isZip) {
      final archive = ZipDecoder().decodeBytes(raw);
      Map<String, dynamic>? data;
      for (final entry in archive) {
        if (!entry.isFile) continue;
        final bytes = entry.content as List<int>;
        if (entry.name == 'data.json') {
          final m = jsonDecode(utf8.decode(bytes));
          if (m is Map && m['app'] == 'usta_defteri' && m['data'] is Map) {
            data = Map<String, dynamic>.from(m['data'] as Map);
          }
        } else if (entry.name.startsWith('photos/')) {
          final name = entry.name.substring('photos/'.length);
          if (name.isNotEmpty && !name.contains('/') && !name.contains('..')) {
            await photoFile(name).writeAsBytes(bytes);
          }
        } else if (entry.name == 'logo.img') {
          await logoFile.writeAsBytes(bytes);
        }
      }
      if (data == null) throw const FormatException('Geçersiz yedek dosyası');
      _applyRestored(data, merge);
      return;
    }
    final m = jsonDecode(utf8.decode(raw));
    if (m is! Map || m['app'] != 'usta_defteri' || m['data'] is! Map) {
      throw const FormatException('Geçersiz yedek dosyası');
    }
    final photos = Map<String, dynamic>.from((m['photos'] as Map?) ?? {});
    for (final e in photos.entries) {
      await photoFile(e.key).writeAsBytes(base64Decode(e.value as String));
    }
    if (m['logo'] is String) await logoFile.writeAsBytes(base64Decode(m['logo'] as String));
    _applyRestored(Map<String, dynamic>.from(m['data'] as Map), merge);
  }

  void _applyRestored(Map<String, dynamic> data, bool merge) {
    final device = settings;
    if (merge) {
      final changes = <(String, String, Map<String, dynamic>?)>[];
      for (final c in syncCollections) {
        final list = data[c];
        if (list is! List) continue;
        for (final e in list) {
          if (e is Map && e['id'] is String) changes.add((c, e['id'] as String, Map<String, dynamic>.from(e)));
        }
      }
      applyRemoteBatch(changes);
      // Boş kalmış işletme bilgilerini yedekten tamamla
      if (data['settings'] is Map) {
        final b = Map<String, dynamic>.from(data['settings'] as Map);
        final cur = settings.toJson();
        for (final k in _sharedSettingKeys) {
          final v = cur[k];
          if ((v == null || v == '') && b[k] != null) cur[k] = b[k];
        }
        if (!settings.hasLogo && b['hasLogo'] == true) cur['hasLogo'] = true;
        settings = AppSettings.fromJson(cur);
        _changed();
      }
    } else {
      _applyData(data);
      settings
        ..lockEnabled = device.lockEnabled
        ..pinHash = device.pinHash
        ..lockBiometric = device.lockBiometric
        ..lockTimeoutMin = device.lockTimeoutMin
        ..driveEnabled = device.driveEnabled
        ..driveLastBackup = device.driveLastBackup
        ..driveLastSize = device.driveLastSize
        ..aiQuotaDay = device.aiQuotaDay
        ..aiQuotaCount = device.aiQuotaCount
        ..isPro = device.isPro;
      // Deneme süresi: ikisinden eski olan geçerli
      final a = device.trialStart, b = settings.trialStart;
      settings.trialStart = (a == null || (b != null && b.isBefore(a))) ? b : a;
      _changed();
    }
    loadError = null;
    _changed();
  }

  // ---------- Logo ----------
  File get logoFile => File('${_dir.path}/logo.img');

  Future<void> setLogo(String sourcePath) async {
    await File(sourcePath).copy(logoFile.path);
    settings.hasLogo = true;
    PaintingBinding.instance.imageCache.clear();
    _changed();
  }

  Future<void> removeLogo() async {
    try {
      if (await logoFile.exists()) await logoFile.delete();
    } catch (_) {}
    settings.hasLogo = false;
    _changed();
  }

  // ---------- Malzeme kataloğu ----------
  void _sortCatalog() => catalog.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

  /// İşe girilen malzemeleri kataloğa öğretir (yeni ad eklenir, fiyat güncellenir).
  void learnMaterials(List<MaterialItem> items) {
    for (final m in items) {
      final name = m.name.trim();
      if (name.isEmpty) continue;
      final existing = catalog.where((c) => c.name.toLowerCase() == name.toLowerCase());
      if (existing.isEmpty) {
        catalog.add(CatalogItem(id: newId(), name: name, unitPrice: m.unitPrice, unit: m.unit, costPrice: m.costPrice));
      } else {
        if (m.unitPrice > 0) existing.first.unitPrice = m.unitPrice;
        if (m.costPrice > 0) existing.first.costPrice = m.costPrice;
        existing.first.unit = m.unit;
      }
    }
    _sortCatalog();
    _changed();
  }

  void saveCatalogItem(CatalogItem item) {
    if (!catalog.any((c) => c.id == item.id)) catalog.add(item);
    _sortCatalog();
    _changed();
  }

  void deleteCatalogItem(CatalogItem item) {
    catalog.removeWhere((c) => c.id == item.id);
    _changed();
  }

  // ---------- Giderler ----------
  void saveExpense(Expense e) {
    if (!expenses.any((x) => x.id == e.id)) expenses.add(e);
    expenses.sort((a, b) => b.date.compareTo(a.date));
    _changed();
  }

  void deleteExpense(Expense e) {
    expenses.removeWhere((x) => x.id == e.id);
    _changed();
  }

  List<Expense> expensesForJob(String jobId) => expenses.where((e) => e.jobId == jobId).toList();

  // ---------- Finans (tek tanım: her ekranda aynı formül) ----------
  //
  // Tahsilat      : dönemde kasaya giren para (iadeler eksi olarak düşer)
  // Nakit akışı   : tahsilat − giderler − çalışanlara yapılan ödemeler
  // Tahmini kâr   : KDV hariç; tamamlanan işlerin cirosu − o işlerin maliyeti − işe bağlı olmayan giderler
  // İş maliyeti   : malzeme alış fiyatları + işe bağlı giderler + işe yazılan yevmiyeler (hepsi KDV hariç).
  //                 Malzemelere alış fiyatı girildiyse, işe bağlı "Malzeme" kategorisindeki fişler
  //                 aynı malzemeyi ikinci kez saymamak için maliyete eklenmez.

  /// İşin KDV hariç maliyeti.
  double jobCost(Job job) {
    var cost = job.materialCostTotal;
    for (final e in expenses) {
      if (e.jobId != job.id) continue;
      if (e.category == 'materials' && job.hasCostPrices) continue;
      cost += e.net;
    }
    for (final w in workerEntries) {
      if (!w.isPayment && w.jobId == job.id) cost += w.amount;
    }
    return cost;
  }

  /// İşin KDV hariç tahmini kârı.
  double jobProfit(Job job) => job.revenueNet - jobCost(job);

  /// Ödemenin içindeki KDV payı (işin KDV oranına göre).
  static double vatShare(Job j, double amount) => j.total <= 0 ? 0 : amount * j.vatAmount / j.total;

  PeriodReport reportBetween(DateTime from, DateTime to) {
    final r = PeriodReport();
    final jobIds = {for (final j in jobs) j.id: j};
    for (final j in jobs) {
      for (final p in j.payments) {
        if (!_inRange(p.date, from, to)) continue;
        r.collected += p.amount;
        r.vatCollected += vatShare(j, p.amount);
        if (j.status == JobStatus.cancelled) r.profit += p.amount - vatShare(j, p.amount); // tutulan kapora
      }
      if (j.status == JobStatus.done && _inRange(j.doneAt, from, to)) {
        r.doneJobs++;
        r.revenueNet += j.revenueNet;
        r.profit += jobProfit(j);
      }
    }
    for (final e in expenses) {
      if (!_inRange(e.date, from, to)) continue;
      r.expenses += e.amount;
      r.vatPaid += e.vat;
      final j = e.jobId == null ? null : jobIds[e.jobId];
      // İşe bağlı değilse (ya da iş iptal/silinmişse) genel gider olarak kârdan düşer
      if (j == null || j.status == JobStatus.cancelled) r.profit -= e.net;
    }
    for (final w in workerEntries) {
      if (!_inRange(w.date, from, to)) continue;
      if (w.isPayment) {
        r.workerPaid += w.amount;
      } else {
        final j = w.jobId == null ? null : jobIds[w.jobId];
        if (j == null || j.status == JobStatus.cancelled) r.profit -= w.amount;
      }
    }
    return r;
  }

  /// Fişten okunan alış fiyatlarını kataloğa işler (yoksa ekler).
  void learnPurchases(List<(String, double)> items) {
    for (final (name, cost) in items) {
      if (name.isEmpty || cost <= 0) continue;
      final existing = catalog.where((c) => c.name.toLowerCase() == name.toLowerCase());
      if (existing.isEmpty) {
        catalog.add(CatalogItem(id: newId(), name: name, costPrice: cost));
      } else {
        existing.first.costPrice = cost;
      }
    }
    _sortCatalog();
    _changed();
  }

  /// Günlük yapay zekâ kullanım sınırı (maliyet kontrolü). Hakkı varsa sayar ve true döner.
  bool useAiQuota(int limit) {
    final d = DateTime.now();
    final key = '${d.year}-${d.month}-${d.day}';
    if (settings.aiQuotaDay != key) {
      settings.aiQuotaDay = key;
      settings.aiQuotaCount = 0;
    }
    if (settings.aiQuotaCount >= limit) return false;
    settings.aiQuotaCount++;
    _changed();
    return true;
  }

  /// Yapay zekâ isteği başarısız olduysa kullanılan hakkı geri verir.
  void refundAiQuota() {
    if (settings.aiQuotaCount > 0) {
      settings.aiQuotaCount--;
      _changed();
    }
  }

  // ---------- Bulut eşitleme yardımcıları ----------
  static const syncCollections = ['customers', 'jobs', 'expenses', 'catalog', 'workers', 'workerEntries'];

  /// Bir koleksiyonun kayıtları: id → JSON.
  Map<String, Map<String, dynamic>> collectionMap(String c) => switch (c) {
        'customers' => {for (final x in customers) x.id: x.toJson()},
        'jobs' => {for (final x in jobs) x.id: x.toJson()},
        'expenses' => {for (final x in expenses) x.id: x.toJson()},
        'catalog' => {for (final x in catalog) x.id: x.toJson()},
        'workers' => {for (final x in workers) x.id: x.toJson()},
        'workerEntries' => {for (final x in workerEntries) x.id: x.toJson()},
        _ => const {},
      };

  /// Cihazlar arasında eşitlenen ayarlar (kilit, tema, dil gibi cihaza özel ayarlar hariç).
  static const _sharedSettingKeys = [
    'businessName', 'ownerName', 'phone', 'iban', 'currencySymbol', 'quoteValidityDays',
    'defaultVatRate', 'defaultVatIncluded', 'reviewLink', 'trade',
  ];

  Map<String, dynamic> sharedSettings() {
    final all = settings.toJson();
    return {for (final k in _sharedSettingKeys) k: all[k]};
  }

  static void _put<T>(List<T> list, String id, T? item, String Function(T) idOf) {
    final i = list.indexWhere((x) => idOf(x) == id);
    if (item == null) {
      if (i >= 0) list.removeAt(i);
    } else if (i >= 0) {
      list[i] = item;
    } else {
      list.add(item);
    }
  }

  /// Aynı iş iki telefonda değiştiyse: bulut sürümü esas alınır, ama bu telefonda
  /// eklenip henüz gönderilmemiş ödemeler ve fotoğraflar KAYBOLMAZ (birleştirilir).
  static Map<String, dynamic> mergeJobJson(Map<String, dynamic> remote, Map<String, dynamic> local) {
    final out = Map<String, dynamic>.from(remote);
    final rp = ((remote['payments'] as List?) ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    final ids = {for (final p in rp) p['id']};
    for (final e in (local['payments'] as List?) ?? []) {
      final p = Map<String, dynamic>.from(e as Map);
      if (!ids.contains(p['id'])) rp.add(p);
    }
    rp.sort((a, b) => '${a['date']}'.compareTo('${b['date']}'));
    out['payments'] = rp;
    for (final k in ['beforePhotos', 'afterPhotos']) {
      final list = [...((remote[k] as List?) ?? []).map((e) => '$e')];
      for (final e in (local[k] as List?) ?? []) {
        if (!list.contains('$e')) list.add('$e');
      }
      out[k] = list;
    }
    out['signature'] ??= local['signature'];
    return out;
  }

  /// Buluttan gelen değişiklikleri tek seferde uygular (data null = silindi).
  void applyRemoteBatch(List<(String, String, Map<String, dynamic>?)> changes, {Map<String, dynamic>? sharedSettings}) {
    for (final (c, id, d) in changes) {
      try {
      switch (c) {
        case 'customers':
          _put(customers, id, d == null ? null : Customer.fromJson(d), (x) => x.id);
        case 'jobs':
          _put(jobs, id, d == null ? null : Job.fromJson(d), (x) => x.id);
        case 'expenses':
          _put(expenses, id, d == null ? null : Expense.fromJson(d), (x) => x.id);
        case 'catalog':
          _put(catalog, id, d == null ? null : CatalogItem.fromJson(d), (x) => x.id);
        case 'workers':
          _put(workers, id, d == null ? null : Worker.fromJson(d), (x) => x.id);
        case 'workerEntries':
          _put(workerEntries, id, d == null ? null : WorkerEntry.fromJson(d), (x) => x.id);
      }
      } catch (e) {
        debugPrint('Buluttan gelen bozuk kayıt atlandı ($c/$id): $e');
      }
    }
    if (sharedSettings != null) {
      final merged = {...settings.toJson(), ...sharedSettings};
      settings = AppSettings.fromJson(merged);
    }
    customers.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    jobs.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    expenses.sort((a, b) => b.date.compareTo(a.date));
    _sortCatalog();
    workers.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    workerEntries.sort((a, b) => b.date.compareTo(a.date));
    _changed();
  }

  // ---------- Toplu zam ----------
  /// Katalogdaki satış fiyatlarını (istenirse alış fiyatlarını da) yüzde olarak artırır.
  void raiseCatalogPrices(double percent, {bool includeCost = false}) {
    final f = 1 + percent / 100;
    double r(double v) => (v * f * 100).roundToDouble() / 100;
    for (final c in catalog) {
      c.unitPrice = r(c.unitPrice);
      if (includeCost) c.costPrice = r(c.costPrice);
    }
    _changed();
  }

  // ---------- Çalışanlar ----------
  Worker? workerById(String id) {
    for (final w in workers) {
      if (w.id == id) return w;
    }
    return null;
  }

  void saveWorker(Worker w) {
    if (!workers.any((x) => x.id == w.id)) workers.add(w);
    workers.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    _changed();
  }

  void deleteWorker(Worker w) {
    workers.removeWhere((x) => x.id == w.id);
    workerEntries.removeWhere((e) => e.workerId == w.id);
    _changed();
  }

  void saveWorkerEntry(WorkerEntry e) {
    if (!workerEntries.any((x) => x.id == e.id)) workerEntries.add(e);
    workerEntries.sort((a, b) => b.date.compareTo(a.date));
    _changed();
  }

  void deleteWorkerEntry(WorkerEntry e) {
    workerEntries.removeWhere((x) => x.id == e.id);
    _changed();
  }

  List<WorkerEntry> entriesForWorker(String workerId) => workerEntries.where((e) => e.workerId == workerId).toList();
  List<WorkerEntry> workEntriesForJob(String jobId) =>
      workerEntries.where((e) => !e.isPayment && e.jobId == jobId).toList();

  /// Çalışana olan borç (yevmiyeler - ödemeler).
  double workerBalance(String workerId) => entriesForWorker(workerId)
      .fold(0.0, (s, e) => s + (e.isPayment ? -e.amount : e.amount));

  // ---------- İmza ----------
  Future<void> setSignature(Job job, List<int> pngBytes) async {
    if (job.signature != null) {
      try {
        final old = photoFile(job.signature!);
        if (await old.exists()) await old.delete();
      } catch (_) {}
    }
    final name = 'sig_${newId()}.png';
    await photoFile(name).writeAsBytes(pngBytes);
    job.signature = name;
    _changed();
  }

  // ---------- Hızlı müşteri bulma ----------
  /// Aynı telefon ya da aynı isimde müşteri varsa onu döndürür, yoksa ekler.
  Customer findOrAddCustomer(String name, String phone) {
    final digits = phone.replaceAll(RegExp(r'[^0-9]'), '');
    for (final c in customers) {
      final cd = c.phone.replaceAll(RegExp(r'[^0-9]'), '');
      if (digits.length >= 7 && cd.isNotEmpty && (cd.endsWith(digits.substring(digits.length - 7)))) return c;
    }
    for (final c in customers) {
      if (foldTr(c.name.trim()) == foldTr(name.trim())) {
        if (c.phone.isEmpty && phone.isNotEmpty) c.phone = phone;
        return c;
      }
    }
    return addCustomer(name: name.trim(), phone: phone.trim());
  }

  // ---------- Dönem hesapları ----------
  static bool _inRange(DateTime d, DateTime from, DateTime to) => !d.isBefore(from) && d.isBefore(to);

  double incomeBetween(DateTime from, DateTime to) {
    double sum = 0;
    for (final j in jobs) {
      for (final p in j.payments) {
        if (_inRange(p.date, from, to)) sum += p.amount;
      }
    }
    return sum;
  }

  List<Expense> expensesBetween(DateTime from, DateTime to) =>
      expenses.where((e) => _inRange(e.date, from, to)).toList();

  double expenseTotalBetween(DateTime from, DateTime to) =>
      expensesBetween(from, to).fold(0.0, (s, e) => s + e.amount);

  Map<String, double> expenseByCategory(DateTime from, DateTime to) {
    final m = <String, double>{};
    for (final e in expensesBetween(from, to)) {
      m[e.category] = (m[e.category] ?? 0) + e.amount;
    }
    return m;
  }

  /// Dönemde en çok ödeme yapan müşteriler.
  List<(Customer, double)> topCustomers(DateTime from, DateTime to, {int count = 5}) {
    final m = <String, double>{};
    for (final j in jobs) {
      if (j.customerId == null) continue;
      for (final p in j.payments) {
        if (_inRange(p.date, from, to)) m[j.customerId!] = (m[j.customerId!] ?? 0) + p.amount;
      }
    }
    final list = <(Customer, double)>[];
    m.forEach((id, v) {
      final c = customerById(id);
      if (c != null) list.add((c, v));
    });
    list.sort((a, b) => b.$2.compareTo(a.$2));
    return list.take(count).toList();
  }

  /// Bakım tarihi [days] gün içinde olan ya da geçmiş işler (en yakın önce).
  List<Job> maintenanceDueSoon({int days = 30}) {
    final limit = DateTime.now().add(Duration(days: days));
    return jobs.where((j) => j.maintenanceDue != null && j.maintenanceDue!.isBefore(limit)).toList()
      ..sort((a, b) => a.maintenanceDue!.compareTo(b.maintenanceDue!));
  }

  List<Job> get maintenanceAll => jobs.where((j) => j.maintenanceDue != null).toList()
    ..sort((a, b) => a.maintenanceDue!.compareTo(b.maintenanceDue!));

  void setMaintenance(Job job, DateTime? due, {int months = 0}) {
    job.maintenanceDue = due;
    job.maintenanceMonths = due == null ? 0 : months;
    _changed();
  }

  /// Bakım yapıldı: tekrarlıysa bir sonraki tarihe atar, değilse kaldırır.
  void completeMaintenance(Job job) {
    final due = job.maintenanceDue;
    if (due != null && job.maintenanceMonths > 0) {
      var next = DateTime(due.year, due.month + job.maintenanceMonths, due.day);
      final now = DateTime.now();
      while (next.isBefore(now)) {
        next = DateTime(next.year, next.month + job.maintenanceMonths, next.day);
      }
      job.maintenanceDue = next;
    } else {
      job.maintenanceDue = null;
      job.maintenanceMonths = 0;
    }
    _changed();
  }

  List<Job> jobsOnDay(DateTime day) => jobs
      .where((j) =>
          j.scheduledDate != null &&
          j.scheduledDate!.year == day.year &&
          j.scheduledDate!.month == day.month &&
          j.scheduledDate!.day == day.day)
      .toList()
    ..sort((a, b) => a.scheduledDate!.compareTo(b.scheduledDate!));

  // ---------- Müşteriler ----------
  Customer? customerById(String? id) {
    if (id == null) return null;
    for (final c in customers) {
      if (c.id == id) return c;
    }
    return null;
  }

  Customer addCustomer({required String name, String phone = '', String address = '', String note = ''}) {
    final c = Customer(id: newId(), name: name, phone: phone, address: address, note: note);
    customers.add(c);
    customers.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    _changed();
    return c;
  }

  void updateCustomer(Customer c) {
    customers.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    _changed();
  }

  /// Müşterinin işi varsa silmez, false döner.
  /// Müşteriyi siler. [withJobs] true ise işleri de silinir, değilse işler müşterisiz kalır.
  /// Geri alma için gereken bilgiyi döndürür.
  (int, List<Job>, List<String>) deleteCustomer(Customer c, {bool withJobs = false}) {
    final index = customers.indexWhere((x) => x.id == c.id);
    final related = jobsForCustomer(c.id);
    final removedJobs = <Job>[];
    final detached = <String>[];
    for (final j in related) {
      if (withJobs) {
        removedJobs.add(j);
      } else {
        j.customerId = null;
        detached.add(j.id);
      }
    }
    if (withJobs) jobs.removeWhere((j) => j.customerId == c.id);
    customers.removeWhere((x) => x.id == c.id);
    _changed();
    return (index, removedJobs, detached);
  }

  void restoreCustomer(Customer c, (int, List<Job>, List<String>) info) {
    final (index, removedJobs, detached) = info;
    if (!customers.any((x) => x.id == c.id)) customers.insert(index.clamp(0, customers.length), c);
    for (final j in removedJobs) {
      if (!jobs.any((x) => x.id == j.id)) jobs.add(j);
    }
    for (final j in jobs) {
      if (detached.contains(j.id)) j.customerId = c.id;
    }
    jobs.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    _changed();
  }

  void updatePayment(Job job, Payment p, {required double amount, required String note, required String method}) {
    p
      ..amount = amount
      ..note = note
      ..method = method;
    _changed();
  }

  List<Job> jobsForCustomer(String customerId) =>
      jobs.where((j) => j.customerId == customerId).toList();

  double balanceForCustomer(String customerId) =>
      jobsForCustomer(customerId).where((j) => j.hasDebt).fold(0.0, (s, j) => s + j.balance);

  // ---------- İşler ----------
  Job? jobById(String id) {
    for (final j in jobs) {
      if (j.id == id) return j;
    }
    return null;
  }

  int get jobsCreatedThisMonth {
    final now = DateTime.now();
    return jobs.where((j) => j.createdAt.year == now.year && j.createdAt.month == now.month).length;
  }

  bool get canCreateJob => isProActive || jobsCreatedThisMonth < freeMonthlyJobLimit;

  Job createJob({
    required String title,
    String? customerId,
    String description = '',
    String address = '',
    JobStatus status = JobStatus.quote,
    DateTime? scheduledDate,
    double laborCost = 0,
    List<MaterialItem>? materials,
    double discount = 0,
    double? vatRate,
    bool? vatIncluded,
  }) {
    final nextNo = jobs.isEmpty ? 1 : jobs.map((j) => j.no).reduce(max) + 1;
    final job = Job(
      id: newId(),
      no: nextNo,
      title: title,
      customerId: customerId,
      description: description,
      address: address,
      status: status,
      createdAt: DateTime.now(),
      scheduledDate: scheduledDate,
      laborCost: laborCost,
      materials: materials,
      discount: discount,
      vatRate: vatRate ?? settings.defaultVatRate,
      vatIncluded: vatIncluded ?? settings.defaultVatIncluded,
    );
    _stampDone(job);
    jobs.insert(0, job);
    _changed();
    return job;
  }

  /// "Tamamlandı" yapılınca tarih damgası; geri alınırsa silinir.
  void _stampDone(Job j) {
    if (j.status == JobStatus.done) {
      j.completedAt ??= DateTime.now();
    } else {
      j.completedAt = null;
    }
  }

  void updateJob(Job job) {
    _stampDone(job);
    _changed();
  }

  void setStatus(Job job, JobStatus status) {
    job.status = status;
    _stampDone(job);
    _changed();
  }

  /// İşi siler (fotoğraf dosyaları geri alma için hemen silinmez; açılışta temizlenir).
  /// Geri almak için [restoreJob] ile kullanılacak bilgiyi döndürür.
  (int, List<String>) deleteJob(Job job) {
    final index = jobs.indexWhere((j) => j.id == job.id);
    final linked = <String>[];
    for (final e in expenses) {
      if (e.jobId == job.id) {
        e.jobId = null;
        linked.add(e.id);
      }
    }
    jobs.removeWhere((j) => j.id == job.id);
    _changed();
    return (index, linked);
  }

  void restoreJob(Job job, (int, List<String>) info) {
    final (index, linked) = info;
    if (jobs.any((j) => j.id == job.id)) return;
    jobs.insert(index.clamp(0, jobs.length), job);
    for (final e in expenses) {
      if (linked.contains(e.id)) e.jobId = job.id;
    }
    _changed();
  }

  /// İşin bir kopyasını yeni teklif olarak açar (ödeme, fotoğraf, imza kopyalanmaz).
  Job duplicateJob(Job src) {
    final job = createJob(
      title: src.title,
      customerId: src.customerId,
      description: src.description,
      address: src.address,
      laborCost: src.laborCost,
      materials: src.materials.map((m) => m.copy()).toList(),
      discount: src.discount,
      vatRate: src.vatRate,
      vatIncluded: src.vatIncluded,
    );
    job.warrantyMonths = src.warrantyMonths;
    _changed();
    return job;
  }

  /// Her şeyi siler (ayarlar ve deneme süresi hariç).
  Future<void> resetAllData() async {
    customers.clear();
    jobs.clear();
    expenses.clear();
    catalog.clear();
    workers.clear();
    workerEntries.clear();
    try {
      final dir = Directory('${_dir.path}/photos');
      if (await dir.exists()) {
        await for (final f in dir.list()) {
          try {
            await f.delete();
          } catch (_) {}
        }
      }
    } catch (_) {}
    _changed();
  }

  /// Hiçbir işe/sohbete bağlı olmayan eski fotoğraf dosyalarını siler.
  Future<void> cleanupOrphanPhotos() async {
    if (!safeToWrite || skippedRecords > 0) return; // eksik okunan veride fotoğraf silinmez
    try {
      final used = <String>{
        for (final j in jobs) ...[...j.beforePhotos, ...j.afterPhotos, if (j.signature != null) j.signature!],
      };
      final dir = Directory('${_dir.path}/photos');
      if (!await dir.exists()) return;
      await for (final f in dir.list()) {
        final name = f.uri.pathSegments.last;
        if (name.startsWith('ai_')) continue; // asistan sohbet fotoğrafları
        if (!used.contains(name)) {
          final st = await f.stat();
          // Geri alma ihtimaline karşı sadece 1 günden eski dosyalar
          if (DateTime.now().difference(st.modified).inHours > 24) await f.delete();
        }
      }
    } catch (_) {}
  }

  // ---------- Ödemeler ----------
  void addPayment(Job job, double amount, {String note = '', DateTime? date, String method = 'cash'}) {
    job.payments.add(Payment(id: newId(), amount: amount, date: date ?? DateTime.now(), note: note, method: method));
    _changed();
  }

  void removePayment(Job job, Payment p) {
    job.payments.removeWhere((x) => x.id == p.id);
    _changed();
  }

  // ---------- Fotoğraflar ----------
  File photoFile(String name) => File('${_dir.path}/photos/$name');

  Future<void> addPhoto(Job job, String sourcePath, {required bool after}) async {
    final name = '${newId()}.jpg';
    await File(sourcePath).copy(photoFile(name).path);
    (after ? job.afterPhotos : job.beforePhotos).add(name);
    _changed();
  }

  Future<void> removePhoto(Job job, String name) async {
    job.beforePhotos.remove(name);
    job.afterPhotos.remove(name);
    try {
      final f = photoFile(name);
      if (await f.exists()) await f.delete();
    } catch (_) {}
    _changed();
  }

  // ---------- Özet ----------
  double get totalReceivable => jobs.where((j) => j.hasDebt).fold(0.0, (s, j) => s + j.balance);

  double get incomeThisMonth {
    final now = DateTime.now();
    double sum = 0;
    for (final j in jobs) {
      for (final p in j.payments) {
        if (p.date.year == now.year && p.date.month == now.month) sum += p.amount;
      }
    }
    return sum;
  }

  /// Bu ay alınan ödemeler (iş ile birlikte), yeniden eskiye.
  List<(Job, Payment)> paymentsThisMonth() {
    final now = DateTime.now();
    final list = <(Job, Payment)>[
      for (final j in jobs)
        for (final p in j.payments)
          if (p.date.year == now.year && p.date.month == now.month) (j, p),
    ];
    list.sort((a, b) => b.$2.date.compareTo(a.$2.date));
    return list;
  }

  double get expenseThisMonth {
    final now = DateTime.now();
    return expenseTotalBetween(DateTime(now.year, now.month), DateTime(now.year, now.month + 1));
  }

  int countByStatus(JobStatus s) => jobs.where((j) => j.status == s).length;

  // ---------- Ayarlar ----------
  void saveSettings() => _changed();
}


/// Dönem raporu. Tutarlar para birimi cinsinden.
class PeriodReport {
  double collected = 0; // tahsilat (iadeler düşülmüş)
  double expenses = 0; // giderler (KDV dahil, ödenen)
  double workerPaid = 0; // çalışanlara ödenen
  double vatCollected = 0; // tahsilatın içindeki KDV
  double vatPaid = 0; // giderlerin içindeki KDV
  double revenueNet = 0; // tamamlanan işlerin KDV hariç cirosu
  double profit = 0; // tahmini kâr (KDV hariç)
  int doneJobs = 0;

  double get outflow => expenses + workerPaid;
  double get cashFlow => collected - outflow;
  double get vatDue => vatCollected - vatPaid;
}
