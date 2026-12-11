# Usta Defteri (MVP v0.1)

Tesisatçı, elektrikçi, boyacı gibi ustalar için iş, malzeme, fotoğraf ve tahsilat takibi.
Veriler sadece telefonda saklanır, sunucu gerekmez.

## Özellikler
- **İşler:** müşteri, başlık, adres, tarih ve durum (Teklif / Devam ediyor / Tamamlandı)
- **Malzeme + işçilik:** toplam otomatik hesaplanır
- **Ödemeler:** kısmi ödeme girilebilir, kalan borç takip edilir
- **Önce/Sonra fotoğrafları:** kamera veya galeriden eklenir
- **WhatsApp teklif:** hazır mesaj müşterinin numarasıyla açılır
- **WhatsApp tahsilat hatırlatma:** kalan tutar ve IBAN ile gönderilir
- **PDF teklif (Pro):** Türkçe karakter destekli, paylaşılabilir
- **Özet ekranı:** bu ayki tahsilat, toplam alacak, borçlu müşteriler
- **Çok dil:** Türkçe ve İngilizce (`lib/l10n.dart` dosyasından yeni dil eklenebilir)
- **Ücretsiz plan:** ayda 10 iş. Pro şimdilik Ayarlar'daki "test modu" anahtarıyla açılıyor.

## APK nasıl alınır (bilgisayara Flutter kurmadan)
1. GitHub'da yeni bir repo açın (ör. `usta-defteri`).
2. Bu klasördeki her şeyi repoya yükleyin. `.github` klasörü de yüklenmeli.
3. Repoda **Actions** sekmesine gidin. "APK Derle" işi kendiliğinden başlar (yaklaşık 5–8 dakika sürer).
4. İş bitince sayfanın altındaki **Artifacts** bölümünden `usta-defteri-apk` dosyasını indirin.
5. Zip'ten çıkan `app-release.apk` dosyasını telefona atıp kurun. Telefon "bilinmeyen kaynak" izni isteyebilir.

Derleme hata verirse Actions'taki kırmızı adımın log'unu kopyalayıp Claude'a yapıştırın.

## Dosya yapısı
```
lib/
  main.dart            uygulama girişi, tema, dil
  models.dart          Müşteri, İş, Malzeme, Ödeme, Ayarlar
  store.dart           veri kaydetme/okuma (JSON), hesaplar, ücretsiz limit
  l10n.dart            tüm metinler (TR/EN)
  utils.dart           para/tarih biçimi, telefon → WhatsApp
  actions.dart         WhatsApp mesajları, PDF, Pro penceresi
  pdf_quote.dart       PDF teklif şablonu
  widgets.dart         ortak bileşenler
  screens/             ekranlar
assets/fonts/          DejaVu Sans (Türkçe karakter ve ₺ için)
.github/workflows/     GitHub'da otomatik APK derleme
```

## Sonraki adımlar (yol haritası)
- Google Play uygulama içi abonelik (`in_app_purchase`) ile gerçek Pro
- Google Drive'a yedekleme ve geri yükleme
- PDF'e logo ekleme ve önce/sonra fotoğraflı iş raporu
- Play Store için imzalama anahtarı (keystore) ve mağaza görselleri
- Almanca/Arapça gibi yeni diller
