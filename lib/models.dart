/// İş durumları. Yeni durumlar sona değil araya eklendi; kayıtlarda adla tutulduğu için eski veriler bozulmaz.
enum JobStatus { quote, inProgress, waiting, postponed, done, cancelled }

JobStatus jobStatusFromName(String? name) => JobStatus.values.firstWhere(
      (e) => e.name == name,
      orElse: () => JobStatus.quote,
    );

double _toDouble(dynamic v) => v is num ? v.toDouble() : 0.0;

class Customer {
  final String id;
  String name;
  String phone;
  String address;
  String note;

  Customer({
    required this.id,
    required this.name,
    this.phone = '',
    this.address = '',
    this.note = '',
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'phone': phone,
        'address': address,
        'note': note,
      };

  factory Customer.fromJson(Map<String, dynamic> j) => Customer(
        id: j['id'] as String,
        name: j['name'] as String? ?? '',
        phone: j['phone'] as String? ?? '',
        address: j['address'] as String? ?? '',
        note: j['note'] as String? ?? '',
      );
}

/// Malzeme birimleri (kod). Ekranda l10n 'unit_<kod>' ile gösterilir.
const materialUnits = ['pcs', 'm', 'm2', 'm3', 'kg', 'lt', 'pack', 'bag', 'roll', 'set', 'hour'];

class MaterialItem {
  String name;
  double qty;
  double unitPrice;
  String unit;
  double costPrice; // alış fiyatı (0 = girilmedi)

  MaterialItem({required this.name, this.qty = 1, this.unitPrice = 0, this.unit = 'pcs', this.costPrice = 0});

  double get total => qty * unitPrice;
  double get costTotal => qty * costPrice;

  MaterialItem copy() => MaterialItem(name: name, qty: qty, unitPrice: unitPrice, unit: unit, costPrice: costPrice);

  Map<String, dynamic> toJson() => {'name': name, 'qty': qty, 'unitPrice': unitPrice, 'unit': unit, 'costPrice': costPrice};

  factory MaterialItem.fromJson(Map<String, dynamic> j) => MaterialItem(
        name: j['name'] as String? ?? '',
        qty: _toDouble(j['qty']),
        unitPrice: _toDouble(j['unitPrice']),
        unit: j['unit'] as String? ?? 'pcs',
        costPrice: _toDouble(j['costPrice']),
      );
}

const paymentMethods = ['cash', 'transfer', 'card', 'other'];

class Payment {
  final String id;
  double amount;
  DateTime date;
  String note;
  String method;

  Payment({required this.id, required this.amount, required this.date, this.note = '', this.method = 'cash'});

  Map<String, dynamic> toJson() => {
        'id': id,
        'amount': amount,
        'date': date.toIso8601String(),
        'note': note,
        'method': method,
      };

  factory Payment.fromJson(Map<String, dynamic> j) => Payment(
        id: j['id'] as String,
        amount: _toDouble(j['amount']),
        date: DateTime.tryParse(j['date'] as String? ?? '') ?? DateTime.now(),
        note: j['note'] as String? ?? '',
        method: j['method'] as String? ?? 'cash',
      );
}

class Job {
  final String id;
  final int no;
  String? customerId;
  String title;
  String description;
  String address;
  JobStatus status;
  final DateTime createdAt;
  DateTime? scheduledDate;
  double laborCost;
  List<MaterialItem> materials;
  List<Payment> payments;
  List<String> beforePhotos; // dosya adları (photos/ klasöründe)
  List<String> afterPhotos;
  double discount; // tutar olarak iskonto
  double vatRate; // 0, 1, 10, 20 (%)
  bool vatIncluded; // fiyatlar KDV dahil mi
  DateTime? maintenanceDue; // periyodik bakım tarihi
  int maintenanceMonths; // tekrar aralığı (ay), 0 = tek seferlik
  DateTime? dueDate; // ödeme vadesi
  int warrantyMonths; // 0 = garanti yok
  String? signature; // müşteri imzası (photos/ içinde png)
  bool invoiced;
  String invoiceNo;
  DateTime? completedAt; // "Tamamlandı" yapıldığı an (kâr raporu bu tarihe göre)

  Job({
    required this.id,
    required this.no,
    required this.title,
    required this.createdAt,
    this.customerId,
    this.description = '',
    this.address = '',
    this.status = JobStatus.quote,
    this.scheduledDate,
    this.laborCost = 0,
    List<MaterialItem>? materials,
    List<Payment>? payments,
    List<String>? beforePhotos,
    List<String>? afterPhotos,
    this.discount = 0,
    this.vatRate = 0,
    this.vatIncluded = true,
    this.maintenanceDue,
    this.maintenanceMonths = 0,
    this.dueDate,
    this.warrantyMonths = 0,
    this.signature,
    this.invoiced = false,
    this.invoiceNo = '',
    this.completedAt,
  })  : materials = materials ?? [],
        payments = payments ?? [],
        beforePhotos = beforePhotos ?? [],
        afterPhotos = afterPhotos ?? [];

  double get materialsTotal => materials.fold(0.0, (s, m) => s + m.total);
  /// Malzeme + işçilik (iskonto ve KDV öncesi).
  double get subtotal => materialsTotal + laborCost;
  double get afterDiscount => (subtotal - discount).clamp(0, double.infinity).toDouble();

  /// KDV tutarı (dahilse toplamın içindeki pay, hariçse eklenen).
  double get vatAmount {
    if (vatRate <= 0) return 0;
    final r = vatRate / 100;
    return vatIncluded ? afterDiscount - afterDiscount / (1 + r) : afterDiscount * r;
  }

  /// Müşterinin ödeyeceği genel toplam.
  double get total => vatIncluded || vatRate <= 0 ? afterDiscount : afterDiscount + vatAmount;
  double get paid => payments.fold(0.0, (s, p) => s + p.amount);
  double get balance => total - paid;
  bool get hasDebt => status != JobStatus.quote && status != JobStatus.cancelled && balance > 0.009;
  /// Müşteri fazla ödemiş (iptal edilen işte alınan kapora hariç).
  bool get overpaid => status != JobStatus.cancelled && balance < -0.009;
  bool get isOpen => status != JobStatus.done && status != JobStatus.cancelled;
  /// Kâr raporunda işin sayıldığı tarih.
  DateTime get doneAt => completedAt ?? scheduledDate ?? createdAt;
  /// KDV hariç iş tutarı (ciro).
  double get revenueNet => total - vatAmount;
  bool get isOverdue => hasDebt && dueDate != null && dueDate!.isBefore(DateTime.now());
  double get materialCostTotal => materials.fold(0.0, (s, m) => s + m.costTotal);
  bool get hasCostPrices => materials.any((m) => m.costPrice > 0);
  DateTime? get warrantyEnd {
    if (warrantyMonths <= 0) return null;
    final b = scheduledDate ?? createdAt;
    return DateTime(b.year, b.month + warrantyMonths, b.day);
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'no': no,
        'customerId': customerId,
        'title': title,
        'description': description,
        'address': address,
        'status': status.name,
        if (completedAt != null) 'completedAt': completedAt!.toIso8601String(),
        'createdAt': createdAt.toIso8601String(),
        'scheduledDate': scheduledDate?.toIso8601String(),
        'laborCost': laborCost,
        'materials': materials.map((m) => m.toJson()).toList(),
        'payments': payments.map((p) => p.toJson()).toList(),
        'beforePhotos': beforePhotos,
        'afterPhotos': afterPhotos,
        'discount': discount,
        'vatRate': vatRate,
        'vatIncluded': vatIncluded,
        'maintenanceDue': maintenanceDue?.toIso8601String(),
        'maintenanceMonths': maintenanceMonths,
        'dueDate': dueDate?.toIso8601String(),
        'warrantyMonths': warrantyMonths,
        'signature': signature,
        'invoiced': invoiced,
        'invoiceNo': invoiceNo,
      };

  factory Job.fromJson(Map<String, dynamic> j) => Job(
        id: j['id'] as String,
        no: (j['no'] as num?)?.toInt() ?? 0,
        customerId: j['customerId'] as String?,
        title: j['title'] as String? ?? '',
        description: j['description'] as String? ?? '',
        address: j['address'] as String? ?? '',
        status: jobStatusFromName(j['status'] as String?),
        completedAt: DateTime.tryParse(j['completedAt'] as String? ?? ''),
        createdAt: DateTime.tryParse(j['createdAt'] as String? ?? '') ?? DateTime.now(),
        scheduledDate: j['scheduledDate'] == null ? null : DateTime.tryParse(j['scheduledDate'] as String),
        laborCost: _toDouble(j['laborCost']),
        materials: ((j['materials'] as List?) ?? [])
            .map((e) => MaterialItem.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
        payments: ((j['payments'] as List?) ?? [])
            .map((e) => Payment.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
        beforePhotos: ((j['beforePhotos'] as List?) ?? []).map((e) => e.toString()).toList(),
        afterPhotos: ((j['afterPhotos'] as List?) ?? []).map((e) => e.toString()).toList(),
        discount: _toDouble(j['discount']),
        vatRate: _toDouble(j['vatRate']),
        vatIncluded: j['vatIncluded'] as bool? ?? true,
        maintenanceDue: j['maintenanceDue'] == null ? null : DateTime.tryParse(j['maintenanceDue'] as String),
        maintenanceMonths: (j['maintenanceMonths'] as num?)?.toInt() ?? 0,
        dueDate: j['dueDate'] == null ? null : DateTime.tryParse(j['dueDate'] as String),
        warrantyMonths: (j['warrantyMonths'] as num?)?.toInt() ?? 0,
        signature: j['signature'] as String?,
        invoiced: j['invoiced'] as bool? ?? false,
        invoiceNo: j['invoiceNo'] as String? ?? '',
      );
}

class AppSettings {
  String businessName;
  String ownerName;
  String phone;
  String iban;
  String currencySymbol;
  String languageCode;
  int quoteValidityDays;
  bool isPro;
  String themeMode; // system | light | dark
  bool notificationsEnabled;
  bool hasLogo;
  DateTime? trialStart; // tanıtım dönemi ücretsiz Pro başlangıcı
  double defaultVatRate;
  bool defaultVatIncluded;
  String reviewLink; // Google işletme yorum bağlantısı
  bool lockEnabled; // uygulama kilidi açık mı
  String pinHash; // SHA-256(tuz + PIN)
  bool lockBiometric; // parmak izi / yüz ile açma
  int lockTimeoutMin; // arka planda kaç dakika sonra kilitlensin (0 = hemen)
  String aiQuotaDay; // yyyy-mm-dd
  int aiQuotaCount;
  bool aiConsent; // yapay zekâya veri gönderimi bilgilendirmesi onaylandı
  String trade; // meslek (ilk kurulumda seçilir): electric, plumbing, boiler, hvac, paint, tile, carpentry, welding, auto, appliance, construction, other
  bool onboarded; // ilk kurulum tamamlandı
  bool crashReports; // çökme raporlarını gönder
  bool driveEnabled; // günlük otomatik Drive yedeği
  String driveLastBackup; // ISO tarih
  int driveLastSize;

  AppSettings({
    this.businessName = '',
    this.ownerName = '',
    this.phone = '',
    this.iban = '',
    this.currencySymbol = '₺',
    this.languageCode = 'tr',
    this.quoteValidityDays = 15,
    this.isPro = false,
    this.themeMode = 'system',
    this.notificationsEnabled = true,
    this.hasLogo = false,
    this.trialStart,
    this.defaultVatRate = 0,
    this.defaultVatIncluded = true,
    this.reviewLink = '',
    this.lockEnabled = false,
    this.pinHash = '',
    this.lockBiometric = true,
    this.lockTimeoutMin = 5,
    this.aiQuotaDay = '',
    this.aiQuotaCount = 0,
    this.aiConsent = false,
    this.trade = '',
    this.onboarded = false,
    this.crashReports = true,
    this.driveEnabled = false,
    this.driveLastBackup = '',
    this.driveLastSize = 0,
  });

  Map<String, dynamic> toJson() => {
        'businessName': businessName,
        'ownerName': ownerName,
        'phone': phone,
        'iban': iban,
        'currencySymbol': currencySymbol,
        'languageCode': languageCode,
        'quoteValidityDays': quoteValidityDays,
        'isPro': isPro,
        'themeMode': themeMode,
        'notificationsEnabled': notificationsEnabled,
        'hasLogo': hasLogo,
        'trialStart': trialStart?.toIso8601String(),
        'defaultVatRate': defaultVatRate,
        'defaultVatIncluded': defaultVatIncluded,
        'reviewLink': reviewLink,
        'lockEnabled': lockEnabled,
        'pinHash': pinHash,
        'lockBiometric': lockBiometric,
        'lockTimeoutMin': lockTimeoutMin,
        'aiQuotaDay': aiQuotaDay,
        'aiQuotaCount': aiQuotaCount,
        'aiConsent': aiConsent,
        'trade': trade,
        'onboarded': onboarded,
        'crashReports': crashReports,
        'driveEnabled': driveEnabled,
        'driveLastBackup': driveLastBackup,
        'driveLastSize': driveLastSize,
      };

  factory AppSettings.fromJson(Map<String, dynamic> j) => AppSettings(
        businessName: j['businessName'] as String? ?? '',
        ownerName: j['ownerName'] as String? ?? '',
        phone: j['phone'] as String? ?? '',
        iban: j['iban'] as String? ?? '',
        currencySymbol: j['currencySymbol'] as String? ?? '₺',
        languageCode: j['languageCode'] as String? ?? 'tr',
        quoteValidityDays: (j['quoteValidityDays'] as num?)?.toInt() ?? 15,
        isPro: j['isPro'] as bool? ?? false,
        themeMode: j['themeMode'] as String? ?? 'system',
        notificationsEnabled: j['notificationsEnabled'] as bool? ?? true,
        hasLogo: j['hasLogo'] as bool? ?? false,
        trialStart: j['trialStart'] == null ? null : DateTime.tryParse(j['trialStart'] as String),
        defaultVatRate: _toDouble(j['defaultVatRate']),
        defaultVatIncluded: j['defaultVatIncluded'] as bool? ?? true,
        reviewLink: j['reviewLink'] as String? ?? '',
        lockEnabled: j['lockEnabled'] as bool? ?? false,
        pinHash: j['pinHash'] as String? ?? '',
        lockBiometric: j['lockBiometric'] as bool? ?? true,
        lockTimeoutMin: (j['lockTimeoutMin'] as num?)?.toInt() ?? 5,
        aiQuotaDay: j['aiQuotaDay'] as String? ?? '',
        aiQuotaCount: (j['aiQuotaCount'] as num?)?.toInt() ?? 0,
        aiConsent: j['aiConsent'] as bool? ?? false,
        trade: j['trade'] as String? ?? '',
        onboarded: j['onboarded'] as bool? ?? false,
        crashReports: j['crashReports'] as bool? ?? true,
        driveEnabled: j['driveEnabled'] as bool? ?? false,
        driveLastBackup: j['driveLastBackup'] as String? ?? '',
        driveLastSize: (j['driveLastSize'] as num?)?.toInt() ?? 0,
      );
}

/// Sık kullanılan malzeme ve son fiyatı.
class CatalogItem {
  final String id;
  String name;
  double unitPrice;

  String unit;
  double costPrice;

  CatalogItem({required this.id, required this.name, this.unitPrice = 0, this.unit = 'pcs', this.costPrice = 0});

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'unitPrice': unitPrice, 'unit': unit, 'costPrice': costPrice};

  factory CatalogItem.fromJson(Map<String, dynamic> j) => CatalogItem(
        id: j['id'] as String,
        name: j['name'] as String? ?? '',
        unitPrice: _toDouble(j['unitPrice']),
        unit: j['unit'] as String? ?? 'pcs',
        costPrice: _toDouble(j['costPrice']),
      );
}

const expenseCategories = ['fuel', 'materials', 'tools', 'food', 'other'];

class Expense {
  final String id;
  DateTime date;
  String category;
  double amount;
  String note;
  String? jobId;
  double vatRate; // tutarın içindeki KDV oranı (%); eski kayıtlarda 0 = bilinmiyor

  Expense({
    required this.id,
    required this.date,
    required this.amount,
    this.category = 'other',
    this.note = '',
    this.jobId,
    this.vatRate = 0,
  });

  /// KDV hariç tutar.
  double get net => vatRate <= 0 ? amount : amount / (1 + vatRate / 100);
  double get vat => amount - net;

  Map<String, dynamic> toJson() => {
        'id': id,
        'date': date.toIso8601String(),
        'category': category,
        'amount': amount,
        'note': note,
        'jobId': jobId,
        if (vatRate > 0) 'vatRate': vatRate,
      };

  factory Expense.fromJson(Map<String, dynamic> j) => Expense(
        id: j['id'] as String,
        date: DateTime.tryParse(j['date'] as String? ?? '') ?? DateTime.now(),
        category: j['category'] as String? ?? 'other',
        amount: _toDouble(j['amount']),
        note: j['note'] as String? ?? '',
        jobId: j['jobId'] as String?,
        vatRate: _toDouble(j['vatRate']),
      );
}

/// Çırak, kalfa ya da usta yardımcısı.
class Worker {
  final String id;
  String name;
  String phone;
  double dailyWage;

  Worker({required this.id, required this.name, this.phone = '', this.dailyWage = 0});

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'phone': phone, 'dailyWage': dailyWage};

  factory Worker.fromJson(Map<String, dynamic> j) => Worker(
        id: j['id'] as String,
        name: j['name'] as String? ?? '',
        phone: j['phone'] as String? ?? '',
        dailyWage: _toDouble(j['dailyWage']),
      );
}

/// Çalışana yazılan iş günü (borç) ya da ona yapılan ödeme.
class WorkerEntry {
  final String id;
  final String workerId;
  DateTime date;
  bool isPayment; // false = çalıştığı gün (yevmiye), true = ona ödeme
  double days;
  double amount;
  String? jobId;
  String note;

  WorkerEntry({
    required this.id,
    required this.workerId,
    required this.date,
    required this.amount,
    this.isPayment = false,
    this.days = 1,
    this.jobId,
    this.note = '',
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'workerId': workerId,
        'date': date.toIso8601String(),
        'isPayment': isPayment,
        'days': days,
        'amount': amount,
        'jobId': jobId,
        'note': note,
      };

  factory WorkerEntry.fromJson(Map<String, dynamic> j) => WorkerEntry(
        id: j['id'] as String,
        workerId: j['workerId'] as String,
        date: DateTime.tryParse(j['date'] as String? ?? '') ?? DateTime.now(),
        isPayment: j['isPayment'] as bool? ?? false,
        days: _toDouble(j['days']),
        amount: _toDouble(j['amount']),
        jobId: j['jobId'] as String?,
        note: j['note'] as String? ?? '',
      );
}
