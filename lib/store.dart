import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import 'models.dart';

/// Tüm veriyi telefonda tek bir JSON dosyasında tutar (sunucu yok).
class AppStore extends ChangeNotifier {
  static const int freeMonthlyJobLimit = 10;
  static const String _fileName = 'usta_data.json';

  final List<Customer> customers = [];
  final List<Job> jobs = [];
  AppSettings settings = AppSettings();

  late Directory _dir;
  Future<void> _saveQueue = Future.value();
  final Random _rnd = Random();

  Future<void> load() async {
    _dir = await getApplicationDocumentsDirectory();
    await Directory('${_dir.path}/photos').create(recursive: true);
    final f = File('${_dir.path}/$_fileName');
    if (await f.exists()) {
      try {
        final data = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
        customers
          ..clear()
          ..addAll(((data['customers'] as List?) ?? [])
              .map((e) => Customer.fromJson(Map<String, dynamic>.from(e as Map))));
        jobs
          ..clear()
          ..addAll(((data['jobs'] as List?) ?? [])
              .map((e) => Job.fromJson(Map<String, dynamic>.from(e as Map))));
        if (data['settings'] is Map) {
          settings = AppSettings.fromJson(Map<String, dynamic>.from(data['settings'] as Map));
        }
      } catch (e) {
        debugPrint('Veri okunamadı: $e');
      }
    }
    notifyListeners();
  }

  String newId() =>
      '${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}${_rnd.nextInt(1 << 20).toRadixString(36)}';

  void _changed() {
    notifyListeners();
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
    final data = jsonEncode({
      'version': 1,
      'customers': customers.map((c) => c.toJson()).toList(),
      'jobs': jobs.map((j) => j.toJson()).toList(),
      'settings': settings.toJson(),
    });
    await tmp.writeAsString(data, flush: true);
    await tmp.rename(f.path);
  }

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
  bool deleteCustomer(Customer c) {
    if (jobsForCustomer(c.id).isNotEmpty) return false;
    customers.removeWhere((x) => x.id == c.id);
    _changed();
    return true;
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

  bool get canCreateJob => settings.isPro || jobsCreatedThisMonth < freeMonthlyJobLimit;

  Job createJob({
    required String title,
    String? customerId,
    String description = '',
    String address = '',
    JobStatus status = JobStatus.quote,
    DateTime? scheduledDate,
    double laborCost = 0,
    List<MaterialItem>? materials,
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
    );
    jobs.insert(0, job);
    _changed();
    return job;
  }

  void updateJob(Job job) => _changed();

  void setStatus(Job job, JobStatus status) {
    job.status = status;
    _changed();
  }

  Future<void> deleteJob(Job job) async {
    for (final name in [...job.beforePhotos, ...job.afterPhotos]) {
      try {
        final f = photoFile(name);
        if (await f.exists()) await f.delete();
      } catch (_) {}
    }
    jobs.removeWhere((j) => j.id == job.id);
    _changed();
  }

  // ---------- Ödemeler ----------
  void addPayment(Job job, double amount, {String note = '', DateTime? date}) {
    job.payments.add(Payment(id: newId(), amount: amount, date: date ?? DateTime.now(), note: note));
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

  int countByStatus(JobStatus s) => jobs.where((j) => j.status == s).length;

  // ---------- Ayarlar ----------
  void saveSettings() => _changed();
}
