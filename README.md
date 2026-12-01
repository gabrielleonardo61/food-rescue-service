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

Akun demo (password `password123`): `merchant@demo.com`, `customer1@demo.com`, `customer2@demo.com`, `driver1@demo.com`, `driver2@demo.com`. Seed juga berisi 2 order antar yang menunggu driver; driver baru dianggap online setelah membuka halaman Driver.

Database SQLite dibuat otomatis di `data/foodrescue.db`. Jika `database/schema.sql` berubah, hapus file itu lalu jalankan seed lagi.

## Google Maps (peta, jarak, notifikasi order driver)

Buat dua API key di Google Cloud (project dengan billing aktif), lalu simpan di `.streamlit/secrets.toml`. File ini sudah ada di `.gitignore`, jangan di-commit.

```toml
GOOGLE_MAPS_API_KEY = "..."       # server: aktifkan Routes API, batasi key ke API itu saja
GOOGLE_MAPS_BROWSER_KEY = "..."   # browser: aktifkan Maps JavaScript API, batasi dengan HTTP referrer, mis. http://localhost:8501/*
```

Key browser terlihat oleh siapa pun yang membuka aplikasi, jadi jangan pakai key server untuknya. Tanpa kedua key, peta menampilkan pesan pengaturan dan order antar tidak bisa ditawarkan ke driver. Lokasi GPS hanya bisa dibaca browser lewat `localhost` atau HTTPS.

Test: `python -m pytest`
