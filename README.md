# dördünCü — Kampüs Sosyal Etkinlik Uygulaması

> Programlama Dilleri Dersi Grup Projesi

**dördünCü**, Sivas Cumhuriyet Üniversitesi öğrencilerinin kampüs içinde veya online ortamda sosyal, akademik, spor, kültür ve eğlence etkinlikleri oluşturmasını, keşfetmesini, katılmasını ve etkinlik katılımcılarıyla gerçek zamanlı sohbet etmesini sağlayan Flutter tabanlı mobil uygulamadır.

---

## Özellikler

- **Kampüs E-posta Doğrulamalı Kimlik Doğrulama:**
  - `@ogr.cumhuriyet.edu.tr` ve `@cumhuriyet.edu.tr` uzantılı e-posta adresleri ile kayıt olma, giriş yapma ve e-posta doğrulama akışı ([auth_service.dart](lib/services/auth_service.dart), [verify_email_screen.dart](lib/screens/auth/verify_email_screen.dart)).
- **Etkinlik Oluşturma ve Yönetme:**
  - Fiziksel veya online etkinlik oluşturma, kategori/etiket belirleme, kontenjan sınırı ve onaylı katılım seçeneği ([create_event_screen.dart](lib/screens/home/create_event_screen.dart)).
  - Harita üzerinden etkinlik konumu seçme ([map_picker_screen.dart](lib/screens/home/map_picker_screen.dart)), bekleyen katılım isteklerini onaylama/reddetme ([event_requests_screen.dart](lib/screens/home/event_requests_screen.dart)) ve katılımcıları yönetme ([manage_event_screen.dart](lib/screens/home/manage_event_screen.dart)).
- **Keşfet, Arama ve Kaydetme:**
  - Ana akış, kategori filtreleme (Eğlence, Spor, Eğitim, Oyun, Sohbet, Yemek, Kültür, Müzik) ve metin araması ([home_screen.dart](lib/screens/home/home_screen.dart), [search_screen.dart](lib/screens/home/search_screen.dart)).
  - Etkinlikleri favorilere/kaydedilenlere ekleme ([saved_events_screen.dart](lib/screens/home/saved_events_screen.dart)).
- **Harita Entegrasyonu ve Konum Gösterimi:**
  - Açık kaynaklı OpenStreetMap (`flutter_map`) üzerinde çevredeki etkinlikleri ve kullanıcı konumunu görüntüleme ([events_map_screen.dart](lib/screens/home/events_map_screen.dart)).
  - Etkinlik detayında adres satırına tıklayarak etkinliğin harita üzerindeki tam konumunu görüntüleme ve harici haritada yol tarifi açma ([event_location_map_screen.dart](lib/screens/home/event_location_map_screen.dart)).
- **Gerçek Zamanlı Etkinlik Grup Sohbeti:**
  - Etkinlik sahibi ve onaylı katılımcılar arasında yanıtla/sil destekli canlı grup mesajlaşması ([event_chat_screen.dart](lib/screens/home/event_chat_screen.dart)).
  - Etkinlik detayında hem katılımcılar hem de etkinlik sahibi için tek dokunuşla sohbet odasına geçiş ([event_detail_screen.dart](lib/screens/home/event_detail_screen.dart)).
- **Akıllı Bildirimler ve Derin Yönlendirme:**
  - Firebase Cloud Messaging (FCM), `flutter_local_notifications` ve Firestore bildirim dinleyicisi ile anlık bildirimler ([notification_service.dart](lib/services/notification_service.dart)).
  - Uygulama içi bildirim ekranından veya sistem bildirim panelinden bildirime tıklandığında ilgili sohbete, katılım isteklerine veya etkinlik detayına doğrudan yönlendirme ([notifications_screen.dart](lib/screens/home/notifications_screen.dart)).
  - Uygulama logosuna uyumlu şeffaf Android durum çubuğu bildirim ikonu (`@drawable/ic_notification`).
- **Profil ve Ayarlar:**
  - Bölüm, sınıf, ilgi alanları ve biyografi düzenleme ([profile_screen.dart](lib/screens/home/profile_screen.dart), [edit_profile_screen.dart](lib/screens/home/edit_profile_screen.dart)).
  - Aydınlık / Karanlık / Sistem tema desteği, bildirim ve gizlilik tercihleri ([settings_screen.dart](lib/screens/home/settings_screen.dart)).

---

## Kullanılan Teknolojiler

| Alan | Paket / Teknoloji |
| :--- | :--- |
| **Çatı & Dil** | Flutter, Dart SDK `^3.13.5` |
| **Kimlik Doğrulama & Veritabanı** | `firebase_core`, `firebase_auth`, `cloud_firestore`, `firebase_storage` |
| **Bildirimler** | `firebase_messaging`, `flutter_local_notifications` |
| **Harita & Konum** | `flutter_map`, `latlong2`, `geolocator` |
| **Diğer** | `google_fonts`, `intl`, `image_picker`, `url_launcher` |

---

## Proje Yapısı

```text
lib/
├── core/
│   └── validators.dart             # Form ve alan doğrulama kuralları
├── models/
│   ├── event_model.dart            # Etkinlik veri modeli
│   ├── notification_model.dart     # Bildirim veri modeli
│   ├── request_model.dart          # Katılım isteği veri modeli
│   └── user_model.dart             # Kullanıcı profili modeli
├── screens/
│   ├── splash_screen.dart          # Açılış ekranı
│   ├── auth/                       # Giriş, kayıt ve e-posta doğrulama ekranları
│   ├── home/                       # Ana sayfa, keşfet, harita, detay, sohbet, bildirim ve profil
│   └── messages/                   # Mesajlar listesi ekranı
├── services/
│   ├── auth_service.dart           # Firebase Auth ve kullanıcı profili işlemleri
│   ├── event_service.dart          # Etkinlik CRUD, katılım ve onay/red işlemleri
│   └── notification_service.dart   # Yerel/FCM bildirimleri ve tıklama yönlendirmesi
├── widgets/
│   └── custom_loading.dart         # Yükleme göstergesi bileşeni
├── firebase_options.dart           # FlutterFire yapılandırması
└── main.dart                       # Uygulama giriş noktası ve tema/navigasyon kökü
```

---

## Kurulum ve Çalıştırma

### Gereksinimler
- Flutter SDK (Dart SDK `^3.13.5` uyumlu)
- Android Studio / Xcode veya bağlı bir emülatör/cihaz
- Firebase proje yapılandırması (`android/app/google-services.json` ve `lib/firebase_options.dart`)

### Adımlar

1. **Depoyu klonlayın:**
   ```bash
   git clone <repo-url>
   cd sosyal-etkinlik-uygulamasi
   ```

2. **Bağımlılıkları yükleyin:**
   ```bash
   flutter pub get
   ```

3. **Uygulamayı çalıştırın:**
   ```bash
   flutter run
   ```

4. **Birim testlerini çalıştırın:**
   ```bash
   flutter test test/event_model_test.dart test/notification_model_test.dart
   ```
