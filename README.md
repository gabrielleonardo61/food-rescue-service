# food-rescue-service
Sebuah aplikasi yang berupaya mengurangi pembuangan sisa makanan layak konsumsi dengan menyediakan layanan untuk pihak penyedia dan pembeli. Tugas Proyek Kelompok DDP1

Terdiri dari backend FastAPI (folder ini) dan aplikasi Android Flutter (`mobile/`, lihat `mobile/README.md`).

## Cara menjalankan backend

```bash
python -m venv venv
venv\Scripts\activate            # Windows (macOS/Linux: source venv/bin/activate)
pip install -r requirements.txt
python -m database.seed          # isi data demo (tambahkan --reset untuk menghapus & mengisi ulang)
uvicorn api.main:app --workers 1 # satu worker: penjadwal tawaran hidup di memori proses
```

Sebelum menjalankan, salin `.env.example` menjadi `.env`, lalu isi:

- `FOODRESCUE_JWT_SECRET`: acak, minimal 32 karakter.
- `GOOGLE_MAPS_API_KEY`: key server untuk Routes API (jarak, ongkir, rute, navigasi driver). Buat di Google Cloud (project dengan billing aktif) dan batasi ke Routes API saja. Tanpa key ini, ongkir tidak bisa dihitung dan order antar tidak bisa ditawarkan ke driver.
- `FIREBASE_KEY_PATH`: file kunci service account Firebase, simpan **di luar** folder proyek. Tanpa ini, notifikasi push dilewati dan hanya dicatat.

`.env` sudah ada di `.gitignore`, jangan di-commit. Peta di aplikasi Android memakai key Maps SDK for Android terpisah (lihat `mobile/README.md`).

Akun demo (password `password123`): `merchant@demo.com`, `customer1@demo.com`, `customer2@demo.com`, `driver1@demo.com`, `driver2@demo.com`, dan `driver3@demo.com` (pendaftarannya ditolak). Seed berisi 2 order antar yang menunggu driver; driver demo mulai offline, jadi tekan Online di aplikasi driver supaya bisa ditawari order.

Database SQLite dibuat otomatis di `data/foodrescue.db`. Jika `database/schema.sql` berubah, hapus file itu lalu jalankan seed lagi.

Dokumentasi interaktif semua endpoint: http://localhost:8000/docs. Menambah endpoint: pakai `Depends(get_current_merchant)` / `get_current_customer` / `get_current_driver` / `butuh_role(...)` dari `api/auth.py`; merchant dan driver yang pendaftarannya belum diterima otomatis mendapat 403. Ubah `ValueError` service menjadi 400 dengan `api.umum.jalankan(...)`.

## Test

```bash
python -m pytest
pip install ruff black           # sekali, alat format (tidak ada di requirements.txt)
ruff check . && black --check .
```
