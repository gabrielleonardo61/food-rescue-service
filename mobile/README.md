# FoodRescue (aplikasi Android)

Aplikasi Flutter untuk customer, merchant, dan driver. Butuh backend FastAPI yang berjalan (lihat `README.md` di folder induk).

## Persiapan sekali

- `android/app/google-services.json` dari Firebase (notifikasi push). Tanpa file ini aplikasi tetap bisa dibangun, tetapi push tidak masuk.
- `MAPS_API_KEY=...` di `android/local.properties` (key Maps SDK for Android, dibatasi ke nama paket dan SHA-1 debug masing-masing).

Kedua file ini ada di `.gitignore`, jangan di-commit.

## Menjalankan di HP (debug)

Backend jalan di laptop, HP tersambung lewat USB atau wireless debugging:

```bash
adb reverse tcp:8000 tcp:8000
flutter run --dart-define=API_BASE_URL=http://localhost:8000 --dart-define=PETA=true -P kotlin.incremental=false
```

- `API_BASE_URL`: alamat backend. Bawaannya `http://10.0.2.2:8000` (emulator Android).
- `PETA=true`: memakai Google Maps asli; tanpa itu dipakai pilihan lokasi contoh.
- `-P kotlin.incremental=false`: mencegah build Kotlin gagal di sebagian laptop Windows.
- Jika muncul `more than one device/emulator`, pilih satu perangkat (`adb devices`, lalu `adb -s <id> reverse ...` dan `flutter run -d <id> ...`).

Driver yang menekan Online tetap online sampai menekan Offline. Selama online, posisi dikirim tiap 30 detik oleh layanan latar (notifikasi "FoodRescue: Anda Online"), juga setelah aplikasi diusap. Di HP Xiaomi, Oppo, Vivo, dan realme, nyalakan Autostart dan atur baterai FoodRescue ke "Tanpa pembatasan".

## Test

```bash
flutter analyze
flutter test
```
