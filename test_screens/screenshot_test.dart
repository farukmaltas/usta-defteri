// Örnek verilerle uygulama ekranlarının PNG görüntülerini üretir.
// Çalıştırma: flutter test --update-goldens test_screens/
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:usta_defteri/main.dart';
import 'package:usta_defteri/models.dart';
import 'package:usta_defteri/store.dart';
import 'package:usta_defteri/screens/lock_screen.dart';
import 'package:usta_defteri/widgets.dart';
import 'package:usta_defteri/screens/receipt_screen.dart';
import 'package:usta_defteri/screens/assistant_screen.dart';

Future<void> _loadFonts() async {
  final text = FontLoader('Roboto')
    ..addFont(rootBundle.load('assets/fonts/DejaVuSans.ttf'))
    ..addFont(rootBundle.load('assets/fonts/DejaVuSans-Bold.ttf'));
  await text.load();
  final root = Platform.environment['FLUTTER_ROOT'] ?? '';
  final iconFile = File('$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
  if (iconFile.existsSync()) {
    final bytes = iconFile.readAsBytesSync();
    final icons = FontLoader('MaterialIcons')..addFont(Future.value(ByteData.view(bytes.buffer)));
    await icons.load();
  }
}

AppStore _seed({bool dark = false, bool locked = false}) {
  final store = AppStore()..attachDirectory(Directory.systemTemp.createTempSync('usta'));
  final now = DateTime.now();
  DateTime day(int d, [int h = 0, int m = 0]) => DateTime(now.year, now.month, now.day + d, h, m);

  store.settings
    ..businessName = 'Maltaş Tesisat'
    ..ownerName = 'Faruk Maltaş'
    ..phone = '0532 000 00 00'
    ..iban = 'TR12 0006 2000 0000 0012 3456 78'
    ..trialStart = day(-3)
    ..themeMode = dark ? 'dark' : 'light'
    ..lockEnabled = locked
    ..pinHash = locked ? hashPin('1234') : '';

  store.customers.addAll([
    Customer(id: 'c1', name: 'Ahmet Yılmaz', phone: '0532 111 22 33', address: 'Kadıköy, İstanbul'),
    Customer(id: 'c2', name: 'Zeynep Kaya', phone: '0544 222 33 44', address: 'Ataşehir, İstanbul'),
    Customer(id: 'c3', name: 'Mehmet Demir', phone: '0555 333 44 55', address: 'Üsküdar, İstanbul'),
    Customer(id: 'c4', name: 'Ayşe Çelik', phone: '0533 444 55 66', address: 'Maltepe, İstanbul'),
  ]);

  store.jobs.addAll([
    Job(
      id: 'j6', no: 6, title: 'Musluk tamiri', customerId: 'c4', createdAt: day(-1),
      scheduledDate: day(0, 9, 30), status: JobStatus.inProgress, laborCost: 600, address: 'Maltepe, İstanbul',
    ),
    Job(
      id: 'j5', no: 5, title: 'Petek temizliği', customerId: 'c2', createdAt: day(-1),
      scheduledDate: day(2, 11), status: JobStatus.quote, laborCost: 1200,
      materials: [MaterialItem(name: 'Petek temizleme kimyasalı', qty: 2, unitPrice: 350)],
    ),
    Job(
      id: 'j3', no: 3, title: 'Mutfak lavabo değişimi', customerId: 'c3', createdAt: day(-2),
      scheduledDate: day(1, 9), status: JobStatus.quote, laborCost: 900, address: 'Üsküdar, İstanbul',
      materials: [MaterialItem(name: 'Granit lavabo', qty: 1, unitPrice: 3200), MaterialItem(name: 'Sifon', qty: 1, unitPrice: 180)],
    ),
    Job(
      id: 'j2', no: 2, title: 'Kombi bağlantısı', customerId: 'c2', createdAt: day(-3),
      scheduledDate: day(0, 14, 30), status: JobStatus.inProgress, laborCost: 1800, address: 'Ataşehir, İstanbul',
      materials: [MaterialItem(name: 'Kombi vanası', qty: 4, unitPrice: 220), MaterialItem(name: 'Esnek hortum', qty: 2, unitPrice: 160, unit: 'm')],
      payments: [Payment(id: 'p2', amount: 1000, date: day(-1), note: 'Kapora', method: 'transfer')],
      dueDate: day(-1),
    ),
    Job(
      id: 'j1', no: 1, title: 'Banyo tesisatı yenileme', customerId: 'c1', createdAt: day(-6),
      scheduledDate: day(-2, 10), status: JobStatus.done, laborCost: 4500, address: 'Kadıköy, İstanbul',
      description: 'Eski boruların sökülmesi, yeni PPR hat ve ankastre batarya montajı.',
      materials: [
        MaterialItem(name: 'PPR boru 20 mm', qty: 12, unitPrice: 85, unit: 'm', costPrice: 55),
        MaterialItem(name: 'Ankastre batarya', qty: 1, unitPrice: 2400),
        MaterialItem(name: 'Sifon', qty: 2, unitPrice: 180),
      ],
      discount: 280,
      vatRate: 20,
      vatIncluded: true,
      maintenanceDue: day(10, 10),
      maintenanceMonths: 12,
      warrantyMonths: 24,
      invoiced: true,
      invoiceNo: 'A-2026-0012',
      payments: [Payment(id: 'p1', amount: 2500, date: day(-2), note: 'Nakit')],
    ),
    Job(
      id: 'j4', no: 4, title: 'Su kaçağı tespiti', customerId: 'c4', createdAt: day(-5),
      scheduledDate: day(-4, 16), status: JobStatus.done, laborCost: 1500,
      payments: [Payment(id: 'p4', amount: 1500, date: day(-4))],
    ),
    Job(
      id: 'j0', no: 0, title: 'Klozet montajı', customerId: 'c3', createdAt: day(-45),
      scheduledDate: day(-45, 10), status: JobStatus.done, laborCost: 2800,
      maintenanceDue: day(-3, 10), maintenanceMonths: 6,
      payments: [Payment(id: 'p0', amount: 2800, date: day(-44)), Payment(id: 'p00', amount: 5200, date: day(-75))],
    ),
  ]);

  store.workers.add(Worker(id: 'w1', name: 'Emre Kalfa', phone: '0535 777 88 99', dailyWage: 1200));
  store.workerEntries.addAll([
    WorkerEntry(id: 'we1', workerId: 'w1', date: day(-2), amount: 2400, days: 2, jobId: 'j1'),
    WorkerEntry(id: 'we2', workerId: 'w1', date: day(-1), amount: 1500, isPayment: true),
  ]);
  store.expenses.addAll([
    Expense(id: 'e1', date: day(-1), category: 'fuel', amount: 650),
    Expense(id: 'e2', date: day(-6), category: 'materials', amount: 2900, jobId: 'j1', note: 'Toptancı'),
    Expense(id: 'e3', date: day(-3), category: 'tools', amount: 1450, note: 'Kaynak makinesi ucu'),
    Expense(id: 'e4', date: day(-2), category: 'food', amount: 300),
    Expense(id: 'e5', date: day(-40), category: 'fuel', amount: 900),
  ]);
  return store;
}

Future<void> _pump(WidgetTester tester, AppStore store) async {
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 3.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ChangeNotifierProvider<AppStore>.value(value: store, child: const UstaApp()));
  await tester.pumpAndSettle();
}

Future<void> _shot(String name) =>
    expectLater(find.byType(UstaApp), matchesGoldenFile('screenshots/$name.png'));

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.tap(f.last);
  await tester.pumpAndSettle();
}

/// Görünmüyorsa önce ilk kaydırılabilir alanda aşağı kaydırıp sonra dokunur.
Future<void> _scrollTap(WidgetTester tester, Finder f) async {
  await tester.scrollUntilVisible(f.first, 300, scrollable: find.byType(Scrollable).first);
  await tester.pumpAndSettle();
  await tester.tap(f.first);
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting();
    await _loadFonts();
  });

  testWidgets('01 özet', (tester) async {
    await _pump(tester, _seed());
    await _shot('01_ozet');
  });

  testWidgets('02 iş detayı', (tester) async {
    await _pump(tester, _seed());
    await _scrollTap(tester, find.text('Banyo tesisatı yenileme'));
    await _shot('02_is_detayi');
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -900));
    await tester.pumpAndSettle();
    await _shot('12_is_detayi_alt');
  });

  testWidgets('03 ajanda', (tester) async {
    await _pump(tester, _seed());
    await _tap(tester, find.text('İşler'));
    await _tap(tester, find.text('Ajanda'));
    await _shot('03_ajanda');
  });

  testWidgets('04 işler', (tester) async {
    await _pump(tester, _seed());
    await _tap(tester, find.text('İşler'));
    await _shot('04_isler');
  });

  testWidgets('05 yeni iş', (tester) async {
    await _pump(tester, _seed());
    await _tap(tester, find.text('İşler'));
    await _tap(tester, find.text('Yeni iş'));
    await _shot('05_yeni_is');
  });

  testWidgets('06 raporlar', (tester) async {
    await _pump(tester, _seed());
    await _tap(tester, find.text('Araçlar'));
    await _tap(tester, find.text('Raporlar'));
    await _shot('06_raporlar');
  });

  testWidgets('07 koyu tema', (tester) async {
    await _pump(tester, _seed(dark: true));
    await _shot('07_koyu_tema');
  });

  testWidgets('08 ayarlar', (tester) async {
    await _pump(tester, _seed());
    await _tap(tester, find.byTooltip('Ayarlar'));
    await _shot('08_ayarlar');
  });

  testWidgets('20 genel ayarlar', (tester) async {
    await _pump(tester, _seed());
    await _tap(tester, find.byTooltip('Ayarlar'));
    await _tap(tester, find.text('Hesap ve uygulama'));
    await _shot('20_genel_ayarlar');
  });

  testWidgets('24 hesap makinesi', (tester) async {
    await _pump(tester, _seed());
    await _tap(tester, find.text('Araçlar'));
    await _tap(tester, find.text('Hesap makinesi'));
    for (final k in ['1', '2', '5', '0', '+', '2', '0', '%']) {
      await tester.tap(find.text(k).last);
      await tester.pump();
    }
    await tester.pumpAndSettle();
    await _shot('24_hesap_makinesi');
  });

  testWidgets('25 usta hesapları', (tester) async {
    await _pump(tester, _seed());
    await _tap(tester, find.text('Araçlar'));
    await _tap(tester, find.text('Hesap makinesi'));
    await tester.tap(find.text('Usta hesapları'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Fayans / seramik'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Alan (m²)'), '24');
    await tester.pumpAndSettle();
    await _shot('25_usta_hesaplari');
  });

  testWidgets('26 müşteri seçici', (tester) async {
    await _pump(tester, _seed());
    await _tap(tester, find.text('İşler'));
    await _tap(tester, find.text('Yeni iş'));
    await _tap(tester, find.text('Ara veya seç'));
    await tester.enterText(find.byType(TextField).last, 'mehmet');
    await tester.pumpAndSettle();
    await _shot('26_musteri_secici');
  });

  testWidgets('27 araçlar', (tester) async {
    await _pump(tester, _seed());
    await _tap(tester, find.text('Araçlar'));
    await _shot('27_araclar');
  });

  testWidgets('29 para sekmesi', (tester) async {
    await _pump(tester, _seed());
    await _tap(tester, find.text('Para'));
    await _shot('29_para');
  });

  testWidgets('30 ekle menüsü', (tester) async {
    await _pump(tester, _seed());
    await _tap(tester, find.text('Ekle'));
    await _shot('30_ekle');
  });

  testWidgets('28 ilk kurulum', (tester) async {
    final store = AppStore()..attachDirectory(Directory.systemTemp.createTempSync('usta'));
    store.settings.trialStart = DateTime.now();
    await _pump(tester, store);
    await tester.tap(find.text('Tesisatçı'));
    await tester.pumpAndSettle();
    await _shot('28_ilk_kurulum');
  });

  testWidgets('23 işletmem', (tester) async {
    await _pump(tester, _seed());
    await _tap(tester, find.byTooltip('Ayarlar'));
    await _tap(tester, find.text('İşletmem'));
    await _shot('23_isletmem');
  });

  testWidgets('21 iş hızlı işlemler', (tester) async {
    await _pump(tester, _seed());
    await _tap(tester, find.text('İşler'));
    await tester.longPress(find.descendant(of: find.byType(Dismissible).first, matching: find.byType(ListTile)));
    await tester.pumpAndSettle();
    await _shot('21_is_islemleri');
  });

  testWidgets('22 yardım', (tester) async {
    await _pump(tester, _seed());
    await _tap(tester, find.byTooltip('Ayarlar'));
    await _tap(tester, find.text('Yardım ve destek'));
    await _tap(tester, find.text('Yardım'));
    await tester.tap(find.text('İş ve teklif oluşturma'));
    await tester.pumpAndSettle();
    await _shot('22_yardim');
  });

  testWidgets('09 işletme bilgileri', (tester) async {
    await _pump(tester, _seed());
    await _tap(tester, find.byTooltip('Ayarlar'));
    await _tap(tester, find.text('İşletmem'));
    await _tap(tester, find.text('İşletme bilgileri'));
    await _shot('09_isletme_bilgileri');
  });

  testWidgets('10 koyu iş detayı', (tester) async {
    await _pump(tester, _seed(dark: true));
    await _scrollTap(tester, find.text('Banyo tesisatı yenileme'));
    await _shot('10_koyu_is_detayi');
  });

  testWidgets('11 koyu ayarlar', (tester) async {
    await _pump(tester, _seed(dark: true));
    await _tap(tester, find.byTooltip('Ayarlar'));
    await _shot('11_koyu_ayarlar');
  });

  testWidgets('13 hızlı iş', (tester) async {
    await _pump(tester, _seed());
    await _tap(tester, find.text('Ekle'));
    await _tap(tester, find.text('Hızlı iş'));
    await _shot('13_hizli_is');
  });

  testWidgets('14 çalışanlar', (tester) async {
    await _pump(tester, _seed());
    await _tap(tester, find.byTooltip('Ayarlar'));
    await _tap(tester, find.text('İşletmem'));
    await _tap(tester, find.text('Çalışanlar'));
    await _shot('14_calisanlar');
  });

  testWidgets('15 koyu iş detayı alt', (tester) async {
    await _pump(tester, _seed(dark: true));
    await _scrollTap(tester, find.text('Banyo tesisatı yenileme'));
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -700));
    await tester.pumpAndSettle();
    await _shot('15_koyu_is_detayi_alt');
  });

  testWidgets('16 akıllı özet', (tester) async {
    await _pump(tester, _seed());
    await _scrollTap(tester, find.text('Akıllı özet'));
    await _shot('16_akilli_ozet');
  });

  testWidgets('17 kilit ekranı', (tester) async {
    await _pump(tester, _seed(locked: true));
    await _shot('17_kilit');
  });

  testWidgets('18 fiş tara', (tester) async {
    final store = _seed();
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ChangeNotifierProvider<AppStore>.value(
      value: store,
      child: const UstaApp(),
    ));
    await tester.pumpAndSettle();
    final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
    nav.push(MaterialPageRoute(builder: (_) => const ReceiptScreen()));
    await tester.pumpAndSettle();
    await _shot('18_fis_tara');
  });

  testWidgets('19 usta asistanı', (tester) async {
    final store = _seed();
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ChangeNotifierProvider<AppStore>.value(value: store, child: const UstaApp()));
    await tester.pumpAndSettle();
    final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
    nav.push(MaterialPageRoute(builder: (_) => const AssistantScreen()));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    await _shot('19_usta_asistani');
  });
}
