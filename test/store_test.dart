import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:usta_defteri/models.dart';
import 'package:usta_defteri/store.dart';

Map<String, dynamic> _backup(List<Map<String, dynamic>> jobs, {Map<String, dynamic>? settings}) => {
      'app': 'usta_defteri',
      'data': {
        'customers': [],
        'jobs': jobs,
        'settings': settings ?? {'businessName': 'Yedek Tesisat', 'pinHash': 'ESKI', 'lockEnabled': true},
      },
      'photos': {},
    };

void main() {
  late Directory dir;
  late AppStore store;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('usta_test');
    await Directory('${dir.path}/photos').create();
    store = AppStore()..attachDirectory(dir);
  });

  tearDown(() async {
    // Arka planda süren kaydetme bitsin; geçici klasör silinemezse testi bozmasın
    await Future<void>.delayed(const Duration(milliseconds: 300));
    try {
      await dir.delete(recursive: true);
    } catch (_) {}
  });

  Future<String> writeBackup(Map<String, dynamic> m) async {
    final f = File('${dir.path}/yedek.json');
    await f.writeAsString(jsonEncode(m));
    return f.path;
  }

  test('birleştirme mevcut kayıtları korur, yedektekileri ekler', () async {
    final mine = store.createJob(title: 'Benim işim');
    final path = await writeBackup(_backup([
      {'id': 'b1', 'no': 7, 'title': 'Yedekteki iş', 'createdAt': '2026-01-01T10:00:00.000'},
    ]));
    await store.restoreBackup(path, merge: true);
    expect(store.jobs.map((j) => j.title), containsAll(['Benim işim', 'Yedekteki iş']));
    expect(store.jobById(mine.id), isNotNull);
    expect(store.settings.businessName, 'Yedek Tesisat'); // boş alan yedekten tamamlandı
  });

  test('tamamen değiştirme telefon kilidini ve PIN\'i korur', () async {
    store.settings
      ..lockEnabled = true
      ..pinHash = 'YENI';
    store.createJob(title: 'Silinecek');
    final path = await writeBackup(_backup([
      {'id': 'b1', 'no': 1, 'title': 'Yedekteki iş', 'createdAt': '2026-01-01T10:00:00.000'},
    ]));
    await store.restoreBackup(path);
    expect(store.jobs.map((j) => j.title).toList(), ['Yedekteki iş']);
    expect(store.settings.pinHash, 'YENI');
  });

  test('bozuk kayıt diğerlerini götürmez', () async {
    final path = await writeBackup(_backup([
      {'no': 1, 'title': 'id yok — bozuk'},
      {'id': 'ok', 'no': 2, 'title': 'Sağlam iş', 'createdAt': '2026-01-01T10:00:00.000'},
    ]));
    await store.restoreBackup(path);
    expect(store.jobs.map((j) => j.title).toList(), ['Sağlam iş']);
    expect(store.skippedRecords, 1);
  });

  test('başarısız yapay zekâ isteği hakkı iade eder', () {
    expect(store.useAiQuota(1), isTrue);
    expect(store.useAiQuota(1), isFalse);
    store.refundAiQuota();
    expect(store.useAiQuota(1), isTrue);
  });

  test('iki telefonda eklenen ödemeler birleşir', () {
    final remote = {
      'id': 'j1',
      'title': 'Kombi',
      'payments': [
        {'id': 'pA', 'amount': 500, 'date': '2026-12-10T10:00:00.000'},
      ],
      'beforePhotos': ['a.jpg'],
    };
    final local = {
      'id': 'j1',
      'title': 'Kombi (eski)',
      'payments': [
        {'id': 'pB', 'amount': 300, 'date': '2026-12-11T10:00:00.000'},
      ],
      'beforePhotos': ['b.jpg'],
    };
    final m = AppStore.mergeJobJson(remote, local);
    expect((m['payments'] as List).map((p) => (p as Map)['id']), ['pA', 'pB']);
    expect(m['title'], 'Kombi');
    expect(m['beforePhotos'], ['a.jpg', 'b.jpg']);
  });

  test('finans: KDV kârdan ayrılır, personel ödemesi nakitten düşer, alış fiyatı maliyete girer', () {
    final now = DateTime.now();
    final from = DateTime(now.year, now.month);
    final to = DateTime(now.year, now.month + 1);
    // 10.000 + %20 KDV = 12.000, tamamı tahsil edildi, iş tamamlandı
    final j = store.createJob(title: 'Banyo', laborCost: 10000, vatRate: 20, vatIncluded: false);
    store.setStatus(j, JobStatus.done);
    store.addPayment(j, 12000);
    // İşe bağlı malzeme fişi 4.000 (içinde %20 KDV)
    store.saveExpense(Expense(id: 'e1', date: now, amount: 4000, category: 'materials', jobId: j.id, vatRate: 20));
    // Çalışana 7.500 ödeme
    store.workerEntries.add(WorkerEntry(id: 'w1', workerId: 'x', date: now, amount: 7500, isPayment: true));
    final r = store.reportBetween(from, to);
    expect(r.collected, 12000);
    expect(r.outflow, 11500);
    expect(r.cashFlow, 500);
    expect(r.vatCollected, closeTo(2000, 0.01));
    expect(r.vatPaid, closeTo(666.67, 0.01));
    expect(r.profit, closeTo(10000 - 3333.33, 0.01));
    expect(j.completedAt, isNotNull);
  });

  test('finans: malzemeye alış fiyatı girildiyse işe bağlı malzeme fişi iki kez sayılmaz', () {
    final j = store.createJob(
        title: 'Kombi', materials: [MaterialItem(name: 'Vana', qty: 2, unitPrice: 500, costPrice: 300)], vatRate: 0);
    store.saveExpense(Expense(id: 'e2', date: DateTime.now(), amount: 600, category: 'materials', jobId: j.id));
    expect(store.jobCost(j), 600);
    expect(store.jobProfit(j), 400);
  });

  test('iade ve fazla ödeme', () {
    final j = store.createJob(title: 'Klima', laborCost: 1000, vatRate: 0);
    store.setStatus(j, JobStatus.done);
    store.addPayment(j, 1200);
    expect(j.overpaid, isTrue);
    store.addPayment(j, -200);
    expect(j.overpaid, isFalse);
    expect(j.balance, 0);
    store.setStatus(j, JobStatus.cancelled);
    expect(j.hasDebt, isFalse);
    expect(j.completedAt, isNull);
  });
}
