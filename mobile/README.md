# FoodRescue (Aplikasi Android)

Aplikasi Flutter untuk **customer**, **merchant**, dan **driver**. Membutuhkan backend FastAPI yang berjalan (lihat [../README.md](../README.md)).

## Persiapan Sekali

- `android/app/google-services.json` dari Firebase Console (untuk notifikasi push FCM/FID). Tanpa file ini aplikasi tetap bisa dibangun, tetapi notifikasi push tidak aktif.
- `MAPS_API_KEY=...` di `android/local.properties` (key **Maps SDK for Android**, dibatasi ke nama paket `id.foodrescue.foodrescue` dan SHA-1 penandatanganan).

Kedua file ini ada di `.gitignore` — **jangan di-commit**.

## Menjalankan di HP (Debug)

Pastikan backend berjalan di laptop dan HP tersambung lewat USB atau *wireless debugging*:

```bash
adb reverse tcp:8000 tcp:8000
flutter run --dart-define=API_BASE_URL=http://localhost:8000 --dart-define=PETA=true -P kotlin.incremental=false
```

- `API_BASE_URL`: alamat backend. Bawaannya `http://10.0.2.2:8000` (emulator Android).
- `PETA=true`: memakai Google Maps asli; tanpa itu dipakai pilihan lokasi contoh.
- `-P kotlin.incremental=false`: mencegah build Kotlin gagal di sebagian laptop Windows.
- Jika muncul `more than one device/emulator`, pilih satu perangkat (`adb devices`, lalu `adb -s <id> reverse ...` dan `flutter run -d <id> ...`).

## Build APK Rilis

Ganti `<URL_BACKEND>` dengan alamat server publik/SSH Anda (misalnya `https://api.domainanda.com` atau `http://IP_SERVER:8000`):

```bash
flutter clean
flutter pub get
flutter build apk --release --dart-define=API_BASE_URL=<URL_BACKEND> --dart-define=PETA=true -P kotlin.incremental=false
```

Hasil APK berada di:

```text
build/app/outputs/flutter-apk/app-release.apk
```

Memasang langsung ke HP yang terhubung via USB:

```bash
adb install -r build/app/outputs/flutter-apk/app-release.apk
```

Catatan signing:
- Saat ini `buildTypes.release` di `android/app/build.gradle.kts` memakai *debug signing* agar praktis untuk demo/tugas kuliah dan langsung cocok dengan SHA-1 debug di Google Cloud/Firebase.
- Untuk rilis ke Google Play Store, buat *keystore* rilis sendiri (`key.properties`), lalu daftarkan SHA-1 barunya di Google Cloud Console (Maps SDK) dan Firebase Console.

## Catatan Layanan Latar & Notifikasi

Driver yang menekan **Online** tetap online sampai menekan **Offline**. Selama online, posisi dikirim tiap 30 detik oleh layanan latar (notifikasi `"FoodRescue: Anda Online"`), termasuk setelah aplikasi diusap. Di HP Xiaomi, Oppo, Vivo, dan realme, nyalakan **Autostart** dan atur baterai FoodRescue ke **"Tanpa pembatasan"**.

## Analisis & Test

```bash
flutter analyze
flutter test
```
