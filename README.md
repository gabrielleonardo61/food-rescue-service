# FoodRescue (`food-rescue-service`)

Aplikasi yang menghubungkan **merchant** (pemilik tempat makan), **customer**, dan **driver** untuk menyelamatkan makanan surplus layak konsumsi. Customer memesan lewat reservasi lalu memilih **ambil sendiri** (dengan pickup code) atau **diantar driver**. Proyek Kelompok DDP1.

Terdiri dari backend **FastAPI** (folder ini) dan aplikasi Android **Flutter** ([mobile/README.md](mobile/README.md)).

## Fitur Utama

- **Customer:** beranda surplus (Diskon Terbesar, Segera Berakhir, Terdekat, Untukmu), reservasi ambil sendiri atau diantar dengan hitung ongkir otomatis, alamat antar tersimpan (maks. 5), pelacakan status pesanan, dan *Food Impact Tracker* (porsi & kg terselamatkan).
- **Merchant:** pendaftaran mitra otomatis per kuartal (1–14 Jan/Apr/Jul/Okt), dashboard ringkasan, CRUD menu & berat porsi, pencatatan produksi/penjualan harian, analisis pola surplus & rekomendasi produksi, terbit listing surplus, konfirmasi & verifikasi kode pesanan, serta pengaturan lokasi toko.
- **Driver:** pendaftaran mitra otomatis per kuartal, status Online/Offline dengan pelacakan posisi latar belakang, notifikasi tawaran order berbatas waktu (30 detik) beserta rute motor Google Maps, navigasi pengantaran, dan statistik pendapatan serta dampak penyelamatan makanan.

## Cara Menjalankan Backend (Lokal)

```bash
python -m venv venv
venv\Scripts\activate            # Windows (macOS/Linux: source venv/bin/activate)
pip install -r requirements.txt
python -m database.seed          # isi data demo (tambahkan --reset untuk hapus & isi ulang)
uvicorn api.main:app --workers 1 # wajib 1 worker: penjadwal tawaran hidup di memori proses
```

Sebelum menjalankan, salin `.env.example` menjadi `.env`, lalu isi:

- `FOODRESCUE_JWT_SECRET`: acak, minimal 32 karakter (`python -c "import secrets; print(secrets.token_urlsafe(48))"`).
- `GOOGLE_MAPS_API_KEY`: key server untuk **Routes API** (jarak, ongkir, rute, navigasi driver). Buat di Google Cloud (project dengan billing aktif) dan batasi ke Routes API saja. Tanpa key ini, ongkir tidak bisa dihitung dan order antar tidak bisa ditawarkan ke driver.
- `FIREBASE_KEY_PATH`: path file kunci *service account* Firebase, simpan **di luar** folder proyek. Tanpa ini, notifikasi push dilewati dan hanya dicatat.

`.env` dan kunci Firebase ada di `.gitignore` — **jangan pernah di-commit**. Peta di aplikasi Android memakai key Maps SDK for Android terpisah (lihat [mobile/README.md](mobile/README.md)).

## Menjalankan Backend di Server (SSH / Rilis)

```bash
python3 -m venv venv
source venv/bin/activate
pip install -r requirements.txt
cp .env.example .env             # isi JWT secret, GOOGLE_MAPS_API_KEY, FIREBASE_KEY_PATH
python -m database.seed          # jika mulai dari database baru
uvicorn api.main:app --host 0.0.0.0 --port 8000 --workers 1
```

- Jalankan di latar belakang memakai `systemd` atau `tmux`/`screen` agar tetap aktif setelah SSH ditutup.
- Disarankan memasang *reverse proxy* HTTPS (Nginx/Caddy) ke `127.0.0.1:8000`.
- Pastikan `GET /` membalas `{"message": "FoodRescue API berjalan."}`.

## Akun Demo

Password semua akun demo: `password123`

- **Merchant:** `merchant@demo.com`
- **Customer:** `customer1@demo.com`, `customer2@demo.com`
- **Driver:** `driver1@demo.com`, `driver2@demo.com`, `driver3@demo.com` (pendaftaran ditolak)

Seed berisi 2 order antar yang menunggu driver; driver demo mulai dalam keadaan offline, tekan **Online** di aplikasi driver supaya mulai menerima tawaran.

Database SQLite dibuat otomatis di `data/foodrescue.db`. Jika `database/schema.sql` berubah, hapus file itu lalu jalankan seed lagi.

Dokumentasi interaktif endpoint: `http://localhost:8000/docs`.

## Test & Format Kode

```bash
python -m pytest
pip install ruff black           # sekali, alat format (tidak ada di requirements.txt)
ruff check . && black --check .
```
