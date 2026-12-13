import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n.dart';
import '../manage_actions.dart' show privacyPolicyUrl;
import '../store.dart';
import '../utils.dart' show openUrl;
import '../widgets.dart';

const supportEmail = 'farukmaltas@gmail.com';

class _Topic {
  final IconData icon;
  final String title;
  final List<String> lines;
  const _Topic(this.icon, this.title, this.lines);
}

const _tr = <_Topic>[
  _Topic(Icons.rocket_launch_outlined, 'Başlarken', [
    'Ayarlar → İşletmem → İşletme bilgileri bölümüne işletme adınızı, telefonunuzu ve IBAN\'ınızı girin. Bunlar tekliflerde ve iş raporlarında görünür.',
    'Ayarlar → İşletmem → Firma logosu ile logonuzu ekleyin; PDF tekliflerin üstüne basılır.',
    'Ana sayfa: üstte Usta Asistanı, ortada bu ayın tahsilat/alacak/gider kartları (dokununca ayrıntı açılır), altta bugünün işleri ve ödeme bekleyenler.',
    'Hesap makinesi (ana sayfada sağ üstte): normal hesap makinesinin yanında KDV, kâr/iskonto, oda ölçüsü, fayans, boya, beton, güç-akım, kablo gerilim düşümü, borudaki su ve birim çevirici.',
  ]),
  _Topic(Icons.people_outline, 'Müşteriler', [
    'Müşteriler sekmesinde + ile yeni müşteri ekleyin; rehberden de seçebilirsiniz.',
    'Müşteriye dokunun: tüm işleri, toplam borcu, arama ve WhatsApp düğmeleri.',
    'Müşteriye uzun basın: Düzenle, Ara, Yeni iş, Sil.',
  ]),
  _Topic(Icons.handyman_outlined, 'İş ve teklif oluşturma', [
    'İşler sekmesinde + Yeni iş: müşteri, başlık, adres, tarih/saat, işçilik ve malzemeler.',
    'Malzemelerde birim (adet, metre, kg…), satış ve alış fiyatı girilebilir. Girdiğiniz malzemeler kataloğa öğrenilir, sonraki işlerde otomatik önerilir.',
    'KDV oranı, KDV dahil/hariç ve indirim iş ekranından ayarlanır.',
    'Hızlı iş (ana sayfadaki turuncu düğme): müşteri adı, telefon ve tutarla saniyeler içinde iş açar.',
    'Sesli iş (ana sayfada mikrofon): "Ahmet Bey yarın saat 10 kombi bakımı 1500 lira" gibi söyleyin, alanlar otomatik dolar.',
    'Durumlar: Teklif → Devam ediyor → Tamamlandı. İşe uzun basarak durumu hızlıca değiştirebilirsiniz.',
    'Benzer bir işi tekrar yapacaksanız: işe uzun basın → İşi kopyala.',
  ]),
  _Topic(Icons.picture_as_pdf_outlined, 'Teklif, rapor ve imza', [
    'İş ekranından teklifi PDF olarak paylaşın ya da WhatsApp ile gönderin. IBAN\'ınız otomatik eklenir.',
    'İş bitince müşteriye ekranda imza attırın; garanti süresi ve fatura no iş raporuna yazılır.',
    'İş tamamlanınca müşteriden Google yorumu isteyebilirsiniz (yorum linkinizi İşletme bilgilerine girin).',
  ]),
  _Topic(Icons.payments_outlined, 'Ödemeler ve alacaklar', [
    'İş ekranında Ödeme ekle: tutar, yöntem (nakit, havale, kart) ve not. Ödemeye dokunarak düzeltebilirsiniz.',
    'Vade tarihi verirseniz gecikince iş kırmızı "gecikmiş" görünür.',
    'Ana sayfadaki "Ödeme bekleyenler" listesinden WhatsApp ile kibar bir hatırlatma gönderebilirsiniz.',
  ]),
  _Topic(Icons.photo_camera_outlined, 'Fotoğraflar', [
    'Her işe "önce" ve "sonra" fotoğrafları ekleyin.',
    'Fotoğrafa dokunun: tam ekran açılır; oradan silebilir ya da Usta Asistanı\'na sorabilirsiniz.',
  ]),
  _Topic(Icons.event_outlined, 'Ajanda, hatırlatma ve bakım', [
    'Ajanda sekmesi günlere göre işleri gösterir.',
    'Bildirimler açıksa işin önceki akşamı ve saatinden 1 saat önce hatırlatma gelir.',
    'Periyodik bakım (kombi, klima…): iş ekranında bakım tarihi ve tekrar aralığı verin; zamanı gelince ana sayfada görünür, müşteriye WhatsApp ile hatırlatırsınız.',
  ]),
  _Topic(Icons.receipt_long_outlined, 'Giderler, fiş ve katalog', [
    'Ana sayfadaki fiş düğmesiyle toptancı fişinin fotoğrafını çekin; ürünler ve alış fiyatları okunur, gider olarak kaydedilir.',
    'Giderleri bir işe bağlarsanız o işin gerçek kârı hesaplanır.',
    'Ayarlar → İşletmem → Malzeme kataloğu: fiyatları düzenleyin; "Toplu zam" ile hepsine yüzde zam yapın.',
  ]),
  _Topic(Icons.engineering_outlined, 'Çalışanlar', [
    'Ayarlar → İşletmem → Çalışanlar: kalfa/çırak ekleyin, günlük yevmiye ve ödemeleri yazın.',
    'Yevmiyeyi bir işe bağlarsanız işin maliyetine eklenir; çalışana kalan borç otomatik hesaplanır.',
  ]),
  _Topic(Icons.bar_chart_outlined, 'Raporlar ve akıllı özet', [
    'Ana sayfada sağ üstteki grafik düğmesi: aylık tahsilat, gider, kâr ve en iyi müşteriler.',
    'Akıllı özet: ayın durumu, geciken ödemeler ve öneriler.',
  ]),
  _Topic(Icons.smart_toy_outlined, 'Usta Asistanı (yapay zekâ)', [
    'Arıza, hata kodu, malzeme hesabı, montaj sorularınızı yazın ya da sesle sorun; fotoğraf da ekleyebilirsiniz.',
    'Bir işin içinden açarsanız asistan o işin bilgilerini bilerek cevap verir.',
    'Fotoğraf gönderip "röle nerede?", "hangi kablo?" gibi sorun: asistan yeri fotoğrafın üstünde numaralı kutuyla gösterir. Fotoğrafa dokunup yakınlaştırabilirsiniz. Aynı sohbette yeni fotoğraf göndermeden sorduğunuz sorular da son fotoğrafa göre cevaplanır.',
    'Fotoğraftan malzeme önerisi: iş ekranında fotoğrafı seçin, gereken malzemeleri listeler, tek dokunuşla işe ekler.',
    'Günlük 60 soru hakkı vardır. Müşteri adı, telefonu ve adresi yapay zekâya gönderilmez.',
    'Yapay zekâ yanılabilir; elektrik ve gaz işlerinde güvenlik kurallarına her zaman uyun.',
    'Uygunsuz, tehlikeli ya da yanlış bir cevap görürseniz altındaki bayrak simgesiyle bildirin; cevap gizlenir ve incelenmek üzere bize iletilir.',
  ]),
  _Topic(Icons.delete_outline, 'Silme ve geri alma', [
    'İşi veya müşteriyi listede sola kaydırın ya da uzun basın → Sil.',
    'Silmeden sonra 6 saniye boyunca "Geri al" düğmesi çıkar.',
    'Müşterinin işleri varsa "Sadece müşteri" (işler kalır) ya da "Müşteri + işleri" seçebilirsiniz.',
  ]),
  _Topic(Icons.cloud_outlined, 'Bulut, yedek ve yeni telefon', [
    'Ayarlar → Hesap ve uygulama → Google ile giriş yap: verileriniz diğer telefonlarınızla eşitlenir ve her gün kendi Google Drive\'ınıza yedeklenir.',
    'İnternet yokken çalışmaya devam edin; değişiklikler internet gelince gönderilir.',
    'Zip yedek: Ayarlar → Hesap ve uygulama → Telefona yedek ile fotoğraflar dahil tüm veriyi indirip paylaşabilirsiniz.',
    'Yeni telefon: uygulamayı kurun, aynı Google hesabıyla giriş yapın; kayıtlar gelir. Fotoğraflar için Drive\'dan geri yükleyin ve "Birleştir"i seçin.',
    'Ana sayfada "Drive yedeği alınamıyor" uyarısı görürseniz "Yedekle"ye dokunun.',
  ]),
  _Topic(Icons.lock_outline, 'Uygulama kilidi', [
    'Ayarlar → Hesap ve uygulama → Uygulama kilidi: 4-6 haneli PIN ve parmak izi.',
    'Kilitlenme süresi: uygulamadan çıktıktan kaç dakika sonra PIN sorulacağını seçin.',
    'PIN\'i unutursanız kilit ekranında "PIN\'imi unuttum" → bulutta giriş yaptığınız Google hesabını seçin.',
  ]),
  _Topic(Icons.workspace_premium_outlined, 'Ücretsiz ve Pro', [
    'İlk 14 gün tüm Pro özellikleri ücretsizdir.',
    'Sonrasında ücretsiz sürümde ayda 10 iş açılabilir; yapay zekâ özellikleri Pro\'ya özeldir.',
  ]),
];

const _en = <_Topic>[
  _Topic(Icons.rocket_launch_outlined, 'Getting started', [
    'Enter your business name, phone and IBAN in Settings → My business → Business details. They appear on quotes and job reports.',
    'Add your logo in Settings → My business → Logo; it is printed on PDF quotes.',
    'Home: the assistant on top, this month\'s income/receivable/expense cards in the middle (tap for details), today\'s jobs and pending payments below.',
  ]),
  _Topic(Icons.people_outline, 'Customers', [
    'Add customers with + on the Customers tab, or pick them from your contacts.',
    'Tap a customer for all jobs, total debt, call and WhatsApp buttons. Long-press for Edit, Call, New job, Delete.',
  ]),
  _Topic(Icons.handyman_outlined, 'Jobs and quotes', [
    'Jobs tab → + New job: customer, title, address, date/time, labor and materials.',
    'Materials have units, sale and cost prices; they are learned into the catalog and suggested next time.',
    'Set VAT rate, VAT included/excluded and discount on the job screen.',
    'Quick job (orange button on Home) and voice job (microphone on Home) create jobs in seconds.',
    'Statuses: Quote → In progress → Done. Long-press a job to change status or duplicate it.',
  ]),
  _Topic(Icons.picture_as_pdf_outlined, 'Quotes, reports and signatures', [
    'Share the quote as PDF or send it via WhatsApp; your IBAN is added automatically.',
    'Get the customer\'s signature on screen; warranty and invoice number go on the job report.',
  ]),
  _Topic(Icons.payments_outlined, 'Payments', [
    'Add payment on the job screen (amount, method, note); tap a payment to edit it.',
    'With a due date, late jobs are shown in red. Send polite WhatsApp reminders from Pending payments on Home.',
  ]),
  _Topic(Icons.event_outlined, 'Agenda, reminders and maintenance', [
    'The Agenda tab shows jobs by day. Notifications remind you the evening before and 1 hour before.',
    'Set a maintenance date and interval on a job; it shows on Home when due.',
  ]),
  _Topic(Icons.receipt_long_outlined, 'Expenses, receipts and catalog', [
    'Scan a supplier receipt from Home; items and cost prices are read and saved as an expense.',
    'Settings → My business → Material catalog: edit prices or raise all prices by a percentage.',
  ]),
  _Topic(Icons.engineering_outlined, 'Workers', [
    'Settings → My business → Workers: add helpers, record daily wages and payments; wages linked to a job count as job cost.',
  ]),
  _Topic(Icons.smart_toy_outlined, 'AI assistant', [
    'Ask about faults, error codes, material estimates or installation, by text, voice or photo.',
    'Opened from a job, it knows that job\'s details. 60 questions per day. Customer name, phone and address are never sent.',
    'Send a photo and ask "where is the relay?": the assistant marks the spot on the photo with numbered boxes; tap to zoom.',
    'AI can be wrong; always follow safety rules for electrical and gas work.',
    'See an inappropriate, dangerous or wrong answer? Tap the flag icon under it to report it; it is hidden and sent to us for review.',
  ]),
  _Topic(Icons.delete_outline, 'Deleting and undo', [
    'Swipe a job or customer left, or long-press → Delete. An "Undo" button appears for 6 seconds.',
  ]),
  _Topic(Icons.cloud_outlined, 'Cloud, backup and new phone', [
    'Settings → Account and app → Sign in with Google: data syncs between your phones and is backed up daily to your own Google Drive.',
    'Zip backup in Settings → Account and app includes photos.',
    'New phone: install, sign in with the same account; restore from Drive with "Merge" for photos.',
  ]),
  _Topic(Icons.lock_outline, 'App lock', [
    'Settings → Account and app → App lock: PIN and fingerprint; choose how long before it locks again.',
    'Forgot your PIN? Tap "Forgot PIN" on the lock screen and choose your cloud Google account.',
  ]),
  _Topic(Icons.workspace_premium_outlined, 'Free and Pro', [
    'All Pro features are free for the first 14 days; after that the free plan allows 10 jobs per month and AI features are Pro-only.',
  ]),
];

class HelpScreen extends StatelessWidget {
  const HelpScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final tr = context.watch<AppStore>().settings.languageCode != 'en';
    final topics = tr ? _tr : _en;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l.t('help'))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 32),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
            child: Text(l.t('helpIntro'), style: theme.textTheme.bodyMedium),
          ),
          for (final t in topics)
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              clipBehavior: Clip.antiAlias,
              child: ExpansionTile(
                leading: IconBadge(t.icon, AppColors.blue),
                title: Text(t.title, style: const TextStyle(fontWeight: FontWeight.w600)),
                childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                expandedCrossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final line in t.lines)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Padding(
                            padding: EdgeInsets.only(top: 7, right: 10),
                            child: Icon(Icons.circle, size: 6, color: AppColors.amber),
                          ),
                          Expanded(child: Text(line, style: theme.textTheme.bodyMedium)),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          const SizedBox(height: 12),
          Card(
            child: Column(children: [
              ListTile(
                leading: const IconBadge(Icons.mail_outline, AppColors.green),
                title: Text(l.t('helpContact')),
                subtitle: const Text(supportEmail),
                onTap: () => openUrl('mailto:$supportEmail?subject=${Uri.encodeComponent('Usta Defteri')}'),
              ),
              ListTile(
                leading: const IconBadge(Icons.privacy_tip_outlined, AppColors.blue),
                title: Text(l.t('privacyPolicy')),
                trailing: const Icon(Icons.open_in_new, size: 18),
                onTap: () => openUrl(privacyPolicyUrl),
              ),
            ]),
          ),
          const SizedBox(height: 16),
          const CyberCredit(),
        ],
      ),
    );
  }
}
