# food-rescue-service
Sebuah aplikasi yang berupaya mengurangi pembuangan sisa makanan layak konsumsi dengan menyediakan layanan untuk pihak penyedia dan pembeli. Tugas Proyek Kelompok DDP1

## Cara menjalankan

```bash
python -m venv venv
venv\Scripts\activate            # Windows (macOS/Linux: source venv/bin/activate)
pip install -r requirements.txt
python -m database.seed          # isi data demo (tambahkan --reset untuk menghapus & mengisi ulang)
streamlit run app.py
```

Akun demo (password `password123`): `merchant@demo.com`, `customer1@demo.com`, `customer2@demo.com`, `driver1@demo.com`, `driver2@demo.com`. Seed juga berisi 2 order antar yang menunggu driver; driver baru dianggap online setelah aplikasi driver mengirim posisinya.

Database SQLite dibuat otomatis di `data/foodrescue.db`. Jika `database/schema.sql` berubah, hapus file itu lalu jalankan seed lagi.

## Google Maps (jarak, ongkir, notifikasi order driver)

Buat API key di Google Cloud (project dengan billing aktif), lalu simpan di `.streamlit/secrets.toml`. File ini sudah ada di `.gitignore`, jangan di-commit.

```toml
GOOGLE_MAPS_API_KEY = "..."       # server: aktifkan Routes API, batasi key ke API itu saja
```

Tanpa key ini, ongkir tidak bisa dihitung dan order antar tidak bisa ditawarkan ke driver. Peta di aplikasi Android memakai key Maps SDK for Android terpisah (lihat dokumen arahan Peran 1).

Test: `python -m pytest`

## Backend API (FastAPI)

Salin `.env.example` menjadi `.env`, lalu isi `FOODRESCUE_JWT_SECRET` (acak, minimal 32 karakter), `FIREBASE_KEY_PATH` (file kunci service account Firebase, simpan **di luar** folder proyek), dan `GOOGLE_MAPS_API_KEY`. Tanpa `FIREBASE_KEY_PATH`, notifikasi push dilewati dan hanya dicatat.

```bash
uvicorn api.main:app --workers 1     # satu worker: penjadwal tawaran hidup di memori proses
```

Dokumentasi interaktif: http://localhost:8000/docs. Menambah endpoint: pakai `Depends(get_current_merchant)` / `get_current_customer` / `get_current_driver` / `butuh_role(...)` dari `api/auth.py`; merchant dan driver yang pendaftarannya belum diterima otomatis mendapat 403. Ubah `ValueError` service menjadi 400 dengan `api.umum.jalankan(...)`.
