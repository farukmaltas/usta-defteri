enum JobStatus { quote, inProgress, done }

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

  MaterialItem({required this.name, this.qty = 1, this.unitPrice = 0, this.unit = 'pcs'});

  double get total => qty * unitPrice;

  MaterialItem copy() => MaterialItem(name: name, qty: qty, unitPrice: unitPrice, unit: unit);

  Map<String, dynamic> toJson() => {'name': name, 'qty': qty, 'unitPrice': unitPrice, 'unit': unit};

  factory MaterialItem.fromJson(Map<String, dynamic> j) => MaterialItem(
        name: j['name'] as String? ?? '',
        qty: _toDouble(j['qty']),
        unitPrice: _toDouble(j['unitPrice']),
        unit: j['unit'] as String? ?? 'pcs',
      );
}

class Payment {
  final String id;
  double amount;
  DateTime date;
  String note;

  Payment({required this.id, required this.amount, required this.date, this.note = ''});

  Map<String, dynamic> toJson() => {
        'id': id,
        'amount': amount,
        'date': date.toIso8601String(),
        'note': note,
      };

  factory Payment.fromJson(Map<String, dynamic> j) => Payment(
        id: j['id'] as String,
        amount: _toDouble(j['amount']),
        date: DateTime.tryParse(j['date'] as String? ?? '') ?? DateTime.now(),
        note: j['note'] as String? ?? '',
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
  bool get hasDebt => status != JobStatus.quote && balance > 0.009;

  Map<String, dynamic> toJson() => {
        'id': id,
        'no': no,
        'customerId': customerId,
        'title': title,
        'description': description,
        'address': address,
        'status': status.name,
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
      };

  factory Job.fromJson(Map<String, dynamic> j) => Job(
        id: j['id'] as String,
        no: (j['no'] as num?)?.toInt() ?? 0,
        customerId: j['customerId'] as String?,
        title: j['title'] as String? ?? '',
        description: j['description'] as String? ?? '',
        address: j['address'] as String? ?? '',
        status: jobStatusFromName(j['status'] as String?),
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
      );
}

/// Sık kullanılan malzeme ve son fiyatı.
class CatalogItem {
  final String id;
  String name;
  double unitPrice;

  String unit;

  CatalogItem({required this.id, required this.name, this.unitPrice = 0, this.unit = 'pcs'});

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'unitPrice': unitPrice, 'unit': unit};

  factory CatalogItem.fromJson(Map<String, dynamic> j) => CatalogItem(
        id: j['id'] as String,
        name: j['name'] as String? ?? '',
        unitPrice: _toDouble(j['unitPrice']),
        unit: j['unit'] as String? ?? 'pcs',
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

  Expense({
    required this.id,
    required this.date,
    required this.amount,
    this.category = 'other',
    this.note = '',
    this.jobId,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'date': date.toIso8601String(),
        'category': category,
        'amount': amount,
        'note': note,
        'jobId': jobId,
      };

  factory Expense.fromJson(Map<String, dynamic> j) => Expense(
        id: j['id'] as String,
        date: DateTime.tryParse(j['date'] as String? ?? '') ?? DateTime.now(),
        category: j['category'] as String? ?? 'other',
        amount: _toDouble(j['amount']),
        note: j['note'] as String? ?? '',
        jobId: j['jobId'] as String?,
      );
}
