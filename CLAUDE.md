# FoodRescue — Konteks Proyek

Aplikasi yang menghubungkan merchant (pemilik tempat makan), customer, dan driver untuk menyelamatkan makanan surplus. Customer memesan lewat reservasi, lalu memilih ambil sendiri (dengan pickup code) atau diantar driver. Dikerjakan oleh 3 orang, dibagi per modul.

## Pembagian peran

- **Peran 1 (Rizal) — Dashboard & Data Management**: dashboard merchant (Streamlit), CRUD menu, form produksi/penjualan harian, grafik ringkasan (Matplotlib). Pembaruan driver: halaman Driver (`pages/6_Driver.py`) dan kolom berat per porsi di form menu.
- **Peran 2 (saya) — Surplus Analysis & Recommendation**: ERD/schema database (dikerjakan duluan, dipakai semua orang), model `FoodItem`/`DailyRecord`, perhitungan surplus, Surplus Pattern Analyzer, Production Recommendation, unit test. Pembaruan driver: Poin Pengantaran dan algoritma notifikasi order (`poin_service`), lokasi dan rute Google Maps (`lokasi_service`).
- **Peran 3 — Rescue Listing & Order Management**: model `Listing`/`Order`, listing surplus, reservasi, pickup code, auth & role access, Food Impact Tracker, integration test. Pembaruan driver: alur pesanan antar di `order_service`, role driver di auth, lokasi toko dan lokasi antar di halaman 4 & 5.

## Struktur folder

```
foodrescue/
├── app.py
├── ui_auth.py             # require_login()
├── database/
│   ├── connection.py     # get_connection(), init_db(), SCHEMA_VERSION
│   ├── schema.sql
│   └── seed.py           # data demo
├── models/                # FoodItem, DailyRecord, Listing, Order, User (dataclass)
├── services/               # logika bisnis
├── pages/                 # halaman Streamlit per modul (tanpa __init__.py)
├── tests/
├── .streamlit/secrets.toml  # API key Google Maps, tidak di-commit
└── requirements.txt
```

## Skema database (v4, disepakati tim 1 Desember 2026; v4: status `menunggu_customer`, 2 Desember)

10 tabel, 3 role user (`merchant`, `customer`, `driver`). Pesanan bisa `ambil` (self-pickup) atau `antar` (diantar driver):

- `users` (id, nama, email, password_hash, role, alamat) — alamat = alamat toko merchant (teks)
- `food_items` (id, merchant_id→users, nama_menu, kategori, harga_normal, foto_url, aktif, berat_gram)
- `daily_records` (id, food_item_id→food_items, tanggal, jumlah_produksi, jumlah_terjual)
- `listings` (id, food_item_id→food_items, harga_khusus, stok, batas_waktu_pengambilan, status: aktif/habis/kedaluwarsa)
- `orders` (id, listing_id→listings, customer_id→users, jumlah, status: pending/dikonfirmasi/menunggu_customer/ditugaskan/diantar/selesai/dibatalkan/kedaluwarsa/gagal_terkirim, sudah_diverifikasi, pickup_code, waktu_pesan, waktu_konfirmasi, waktu_selesai, metode: ambil/antar, alamat_antar, lat_antar, lng_antar, ongkir, driver_id→users, waktu_ditugaskan, waktu_diantar)
- `riwayat_poin` (id, user_id→users, order_id→orders, perubahan, alasan, waktu) — satu-satunya sumber Poin Pengantaran
- `lokasi_user` (user_id→users sebagai primary key, lat, lng, waktu) — lokasi toko merchant dan posisi GPS terakhir driver
- `tawaran` (id, order_id→orders, driver_id→users, status: aktif/diterima/dilewati/kedaluwarsa/terlalu_jauh, waktu, jarak_meter, durasi_detik, rute JSON) — notifikasi order untuk driver; `terlalu_jauh` = rute > 20 km, tidak pernah tampil ke driver
- `perangkat` (token FCM sebagai primary key, user_id→users, diperbarui) — tujuan notifikasi push; satu user boleh punya beberapa HP
- `pendaftaran` (id, user_id→users, role_diajukan: merchant/driver, kuartal `YYYY-Qn`, data JSON isi form, status: diterima/ditolak, alasan JSON array, waktu) — status akun merchant/driver = pengajuan terakhir

**Constraint di database:** `harga_normal NOT NULL DEFAULT 0`, semua harga/jumlah/stok/ongkir ≥ 0, `berat_gram > 0` (boleh NULL), `jumlah_terjual BETWEEN 0 AND jumlah_produksi`, `orders.jumlah ≥ 1`, `UNIQUE(food_item_id, tanggal)`, `pickup_code UNIQUE` (NULL boleh banyak), lat/lng dalam rentang valid. Pesanan `ambil` tidak boleh punya alamat/lokasi antar, ongkir, atau driver; pesanan `antar` wajib punya alamat dan lat/lng. `driver_id` wajib saat `ditugaskan`/`diantar`/`gagal_terkirim` dan NULL saat `pending`/`dikonfirmasi`/`menunggu_customer`; `menunggu_customer` hanya untuk pesanan antar. `tawaran`: `UNIQUE(order_id, driver_id)`, dan paling banyak satu tawaran `aktif` per order dan per driver (partial unique index). `pendaftaran`: `UNIQUE(user_id, kuartal)` (ditolak → baru bisa mengajukan lagi kuartal berikutnya), `data` harus objek JSON, ditolak wajib punya alasan dan diterima tidak. `perangkat.token` tidak boleh kosong.

**Indeks:** `users(role)`, `listings(status)`, `orders(status)`, `orders(driver_id)`, `orders(customer_id)`, `riwayat_poin(user_id)`, `riwayat_poin(order_id)`, `tawaran(status)`, supaya putaran pembagian tawaran (tiap 5 detik), statistik driver, dan beranda tidak membaca seluruh tabel yang terus bertambah. Dijaga oleh `test_query_rutin_memakai_indeks` (gagal jika salah satu indeks hilang atau tidak lagi dipakai).

**Versi schema:** `PRAGMA user_version = 4` di `schema.sql` harus sama dengan `SCHEMA_VERSION` di `connection.py`; `get_connection()` menolak DB versi lain dengan pesan yang jelas. Schema berubah → naikkan keduanya, hapus `data/foodrescue.db`, lalu seed ulang (`CREATE TABLE IF NOT EXISTS` tidak mengubah tabel lama). Pengecualian: indeks baru (`CREATE INDEX IF NOT EXISTS`) tidak perlu menaikkan versi, karena `init_db()` (dipanggil `app.py` dan seed) menambahkannya ke DB yang sudah ada tanpa menyentuh data.

**Keputusan penting:**
- `pickup_code` NULL saat status `pending`, baru dibuat oleh `order_service.generate_pickup_code()` (6 karakter, tanpa 0/O/1/I) saat merchant konfirmasi → status `dikonfirmasi`. Merchant tidak melihat kode. Pesanan ambil: customer yang menunjukkan kode (tampil di `pages/5_Reservasi.py` hanya saat `dikonfirmasi`; `get_pickup_display()` tidak jadi dibuat). Pesanan antar: driver yang menunjukkan kode setelah menerima order; verifikasi merchant mengubah status ke `diantar`, lalu driver menandai `selesai`.
- **Poin Pengantaran adalah logika tertutup:** tidak pernah terlihat oleh customer maupun driver (tidak ada angka poin, tier, riwayat, atau sanksi di halaman). Poin tidak disimpan di `users`, jadi tidak ikut ke objek `User`. Poin = 100 + SUM(`riwayat_poin.perubahan`), selalu 0–100. Jangan menambah fungsi publik yang mengembalikan poin.
- Tombol Diantar tersedia untuk semua customer. Order dengan poin customer tertinggi ditawarkan lebih dulu; jika sama, yang lebih dulu dikonfirmasi merchant. Tidak ada batas poin rendah.
- **Notifikasi order, bukan daftar tugas:** order antar `dikonfirmasi` ditawarkan ke satu driver selama 30 detik. Lewati atau tidak direspons → pindah ke driver berikutnya; driver itu langsung bisa ditawari order lain, tapi order yang sama tidak ditawarkan ulang kepadanya. Driver yang membawa order (`ditugaskan`/`diantar`) tidak ditawari. Hanya driver yang pendaftaran terakhirnya diterima yang ditawari. Driver berpoin tertinggi didahulukan; jika sama, yang paling lama menganggur. Driver dengan rute total driver → merchant → customer lebih dari 20 km tidak ditawari (dicatat `terlalu_jauh`). Order yang 5 menit sejak dikonfirmasi belum diterima driver mana pun menjadi `kedaluwarsa` (pesan customer: "Sedang tidak ada driver, coba lagi beberapa saat kemudian"), stok kembali, tanpa sanksi.
- **Driver batal sebelum mengambil makanan** (`ditugaskan`): driver tetap −10, pesanan menjadi `menunggu_customer` (driver dilepas, pickup code baru, `waktu_konfirmasi` = sekarang) dan customer mendapat halaman serta notifikasi push pilihan lanjut mencari driver atau batal. Selama menunggu jawaban, pesanan tidak ditawarkan ke driver mana pun. Lanjut → `dikonfirmasi` dengan `waktu_konfirmasi` = sekarang (5 menit pencarian baru; driver yang batal tidak ditawari lagi). Batal, atau tidak dijawab 5 menit → batal tanpa sanksi untuk customer, stok kembali (yang tidak dijawab menjadi `kedaluwarsa` lewat penjadwal). Driver batal sesudah mengambil makanan (`diantar`) tetap `dibatalkan` tanpa pilihan.
- Driver dianggap online jika `lokasi_user.waktu` diperbarui dalam 2 menit terakhir; aplikasi driver mengirim posisinya lewat `lokasi_service.simpan_lokasi()`. Order dari merchant tanpa lokasi toko tidak bisa ditawarkan.
- Jarak dan waktu di notifikasi = rute motor (Google Routes API, `TWO_WHEELER`) driver → merchant → customer. Rute dihitung sekali saat order ditawarkan dan dipakai lagi untuk peta navigasi dan batas waktu ke merchant.
- Ongkir (`ongkir_service`): Rp8.000 untuk 4 km pertama + Rp2.500 per km berikutnya (km dibulatkan ke atas), dari jarak jalan merchant → customer saat customer memesan. Driver menerima 90% (dibulatkan ke Rp100 terdekat); notifikasi tawaran menampilkan bagian driver (`pendapatan`), bukan ongkir penuh. Jika Google gagal, pesanan antar ditolak dengan pesan "coba lagi"; ambil sendiri tetap bisa.
- Pengantaran: driver menandai terkirim; posisinya harus dalam 100 m dari titik antar (`lokasi_service.di_titik_antar`). Di luar itu status `gagal_terkirim`, ongkir tidak masuk ke driver. Batas waktu menuju merchant: 3 menit per km rute ke merchant, minimal 10 menit, sejak driver menerima order sampai merchant memverifikasi kode; telat → −5 sekali, pengantaran tetap lanjut.
- Sanksi dan bonus (`_ATURAN_POIN` di `poin_service`): batal sebelum driver ditugaskan atau batal otomatis tanpa sanksi; customer batal saat `ditugaskan` atau `diantar` −5, kecuali dalam 5 menit sejak driver ditugaskan (jeda salah pencet); driver batal sebelum mengambil makanan −10, sesudahnya −15; driver telat ke merchant −5; gagal terkirim −10 untuk driver (tanpa bonus); pesanan antar selesai +10 untuk customer (ambil sendiri tanpa bonus), pengantaran selesai di titik antar +10 untuk driver (tetap walau telat).

## Yang sudah selesai

**Peran 2 (saya):**
- `database/schema.sql` (v4); `database/connection.py` — `get_connection()` otomatis membuat tabel jika file DB belum ada dan menolak DB dengan versi schema lain, `init_db()`
- `database/seed.py` — data demo (1 merchant beralamat dan berlokasi, 2 customer, 2 driver, 2 menu dengan berat, 10 hari daily_records, 1 listing, 2 order ambil, 2 order antar yang menunggu driver, pendaftaran kuartal ini: merchant dan kedua driver diterima, calon driver Joko `driver3@demo.com` ditolak dan tidak punya lokasi). Poin lewat `catat_poin` asli: driver2 85, Nadia (customer2) 85 sehingga order-nya ditawarkan setelah order Dimas. Ongkir order antar Rp8.000 (tarif dasar). Posisi driver dicatat kemarin, jadi Google tidak dipanggil sampai posisi driver diperbarui. Berjalan dalam satu transaksi (gagal di tengah tidak meninggalkan data). Menolak jalan jika DB sudah berisi data; `python -m database.seed --reset` untuk hapus & isi ulang (`clear_data()` ikut mengosongkan tabel baru)
- `models/food_item.py`, `models/daily_record.py` (dataclass, `tanggal` berupa string `YYYY-MM-DD`; belum dipakai service — service mengembalikan `sqlite3.Row`/DataFrame). Field `alamat` di `models/user.py` juga ditambah Peran 2 supaya `login()` (`User(**dict(row))`) tetap jalan.
- `services/surplus_service.py`:
  - `get_surplus_summary(food_item_id, conn=None)` — total & rata-rata surplus, None jika kosong
  - `get_pola_surplus(food_item_id, conn=None)` — surplus per tanggal, diurutkan
  - `get_top_surplus_menus(merchant_id=None, conn=None)` — ranking menurun, termasuk menu nonaktif, DataFrame kosong jika tidak ada data
- `services/recommendation_service.py`:
  - `get_rekomendasi_produksi(food_item_id, conn=None)` — rata-rata penjualan × 1.1 dibulatkan .5 ke atas, **None jika data < 7 hari**
- `pages/3_Analisis_Surplus.py` — khusus merchant (login): ranking surplus, ringkasan & grafik pola per menu, rekomendasi produksi
- `tests/test_surplus_service.py` — fixture SQLite in-memory dari `schema.sql` asli, termasuk test constraint schema v4
- `services/poin_service.py` (Poin Pengantaran dan notifikasi order):
  - `catat_poin(conn, user_id, kejadian, order_id)` — terapkan aturan dan catat di `riwayat_poin`; tidak commit, tidak mengembalikan nilai
  - `get_tawaran(driver_id, conn=None)` — notifikasi aktif driver ini (alamat customer, menu, kategori, jumlah, berat total, merchant, jarak/waktu per ruas, `pendapatan` bagian driver, sisa detik; tanpa poin) atau `None`. Hanya membaca: pembagian, batal otomatis order tanpa driver, dan sanksi driver telat dijalankan penjadwal lewat `bagikan_tawaran()`, sehingga polling driver di endpoint `GET /driver/tawaran` (C7) tidak mengulang putaran
  - `lewati_tawaran(driver_id, tawaran_id, conn=None)` — `ValueError` jika tawaran sudah tidak berlaku; order langsung dibagikan ke driver berikutnya
  - `bagikan_tawaran(conn=None)` → daftar kejadian push: `{user_id, jenis: tawaran_baru|tanpa_driver|tanpa_jawaban, order_id, judul, isi}` (tanpa poin). Satu putaran sekaligus per proses (`threading.Lock`; putaran kedua langsung `[]`), sehingga rute Google tidak dihitung dua kali
  - `atur_pengirim_push(fungsi)` — daftarkan pengirim Firebase; setiap kejadian dari jalur mana pun (penjadwal, `lewati_tawaran`) dikirim lewat fungsi ini, error-nya hanya dicatat
  - `tandai_diterima(conn, driver_id, tawaran_id)` — kembalikan `order_id`; dipanggil `order_service.terima_tawaran` di transaksi yang sama
  - `get_rute_tugas(driver_id, conn=None)` — rute order yang sedang dibawa untuk peta navigasi, atau `None`
- `services/lokasi_service.py` — `simpan_lokasi(user_id, lat, lng, conn=None)` (upsert), `get_lokasi(user_id, conn=None)`, `hitung_rute(titik)` (Routes API; `RuntimeError` tanpa key, `ValueError` jika Google menolak), `di_titik_antar(order_id, lat, lng, conn=None)` (toleransi 100 m), `jarak_garis_lurus(a, b)` (haversine, meter)
- `services/beranda_service.py` — `get_beranda(customer_id=None, lat=None, lng=None, conn=None)` → empat daftar (maks. 10): `diskon_terbesar` (tanpa listing 0%), `segera_berakhir`, `terdekat` (garis lurus, tanpa Google; kosong tanpa lokasi), `untukmu` (kategori yang paling sering dipesan, pesanan batal/kedaluwarsa tidak dihitung). Hanya listing tersedia dari merchant yang diterima; diskon dibulatkan ke bawah
- `services/statistik_service.py` — `get_statistik_driver(driver_id, conn=None)` → pendapatan hari ini/minggu ini (sejak Senin)/bulan ini (90% ongkir pesanan `selesai` menurut `waktu_selesai`), jumlah pengantaran, total km, dampak kg, 20 riwayat terakhir; tanpa poin
- `services/pendaftaran_service.py` — `periode_pendaftaran(tanggal=None)` (buka, kuartal, tutup, buka_berikutnya), `nilai_driver(form, tanggal)` dan `nilai_merchant(form)` (daftar alasan penolakan, kosong = lolos; semua alasan sekaligus), `ajukan_pendaftaran(user_id, form, conn=None)` (role diambil dari akun; `ValueError` di luar periode, sudah diterima, atau sudah mengajukan kuartal ini), `status_akun(user_id, conn=None)` → `aktif`/`ditolak`/`belum_mendaftar`, `status_terakhir_sql(kolom_user)` (satu-satunya tempat aturan "pengajuan terakhir"; dipakai juga `poin_service` dan `beranda_service`). Bentuk form resmi = kunci di `database/seed.py` (`seed_pendaftaran`). Sistem hanya menilai kelengkapan dan aturan, bukan keaslian dokumen
- `services/ongkir_service.py` — `hitung_ongkir(jarak_meter)`, `pendapatan_driver(ongkir)`, `perkiraan_ongkir(listing_id, lat, lng, conn=None)` → `{jarak_meter, ongkir}` (`ValueError` berpesan untuk customer jika toko tanpa lokasi atau Google gagal). Jarak jalan untuk titik yang sama disimpan di memori proses, jadi melihat ongkir lalu memesan hanya memanggil Google sekali; `tests/conftest.py` mengosongkannya sebelum setiap test
- `tests/test_poin_service.py` (algoritma tawaran dan poin, rute Google dipalsukan), `tests/test_lokasi_service.py` (request Routes API dipalsukan, titik antar), `tests/test_ongkir_service.py` (tarif, pembulatan, perkiraan ongkir), `tests/test_pendaftaran_service.py` (tanggal batas periode, setiap parameter penilaian, alur ditolak → kuartal berikutnya), `tests/test_beranda_service.py`, `tests/test_statistik_service.py` (batas hari/minggu/bulan dengan waktu dipalsukan), `tests/test_seed.py` (isi seed, pendaftaran, poin, prioritas, reset berulang)
- README: bagian pengaturan Google Maps

Semua fungsi service Peran 2 menerima `conn` opsional (untuk testing in-memory) — pemanggil biasa cukup panggil tanpa parameter itu. Pengecualian: `catat_poin` dan `tandai_diterima` wajib diberi `conn`, karena harus berjalan di transaksi `order_service`.

**Peran 1 (Rizal):** `services/food_item_service.py` (CRUD menu, nonaktifkan tanpa hapus), `services/daily_record_service.py` (catat harian, riwayat, ringkasan dashboard), `pages/1_Dashboard.py`, `pages/2_Catat_Produksi.py`, `tests/test_role1_services.py`.

**Peran 3:** `services/auth_service.py` (bcrypt, register/login), `ui_auth.py` (`require_login()`), `services/db_utils.py` (`transaction()`, `expire_outdated()`), `services/listing_service.py`, `services/order_service.py` (stok dikurangi saat pesan, dikembalikan saat batal), `pages/4_Rescue_Listing.py`, `pages/5_Reservasi.py`, `app.py`, `tests/test_order_service.py`.

## Kontrak fungsi antar modul

- Peran 2 → dipakai `pages/3_Analisis_Surplus.py`: `get_surplus_summary()`, `get_pola_surplus()`, `get_top_surplus_menus()`, `get_rekomendasi_produksi()`. Dashboard Peran 1 menghitung ringkasannya sendiri lewat SQL di `daily_record_service` (rumus surplus sama: `MAX(produksi - terjual, 0)` — jika rumus berubah, ubah di semua tempat).
- Peran 3 bisa memanggil `get_rekomendasi_produksi()` untuk sugesti stok listing (belum dipakai).
- Semua halaman yang butuh user memanggil `require_login()` dari `ui_auth.py`. Direncanakan `require_login(*roles)` untuk membatasi role (tugas Peran 3).
- Peran 2 → aplikasi driver (Flutter, lewat endpoint): `poin_service.get_tawaran()`, `lewati_tawaran()`, `get_rute_tugas()`; posisi driver lewat `lokasi_service.simpan_lokasi()`. Garis rute digambar dari polyline terenkode di `legs[].polyline`.
- Peran 2 → Peran 3: `poin_service.catat_poin(conn, …)` dengan `kejadian` salah satu dari `pesanan_selesai` (boleh dipanggil untuk pesanan ambil; tidak mencatat apa pun), `antar_selesai`, `antar_gagal_terkirim`, `customer_batal_ditugaskan`, `customer_batal_diantar` (jeda 5 menit diterapkan otomatis), `driver_batal_ditugaskan`, `driver_batal_diantar`, di `transaction()` yang sama dengan perubahan status; `poin_service.tandai_diterima(conn, …)`; `lokasi_service.simpan_lokasi()` untuk lokasi toko; `ongkir_service.perkiraan_ongkir()` saat membuat pesanan antar (simpan hasilnya di `orders.ongkir`); `lokasi_service.di_titik_antar()` saat driver menandai terkirim (`selesai` + `antar_selesai`, atau `gagal_terkirim` + `antar_gagal_terkirim`); `pendaftaran_service.ajukan_pendaftaran()` untuk endpoint/form daftar merchant dan driver, `status_akun()` untuk memblokir merchant/driver yang belum diterima. Saat menandai pesanan antar `selesai`/`gagal_terkirim`, isi `waktu_selesai` (dipakai statistik pendapatan driver). `listing_service.get_available_listings()` dan `create_order` hanya memakai listing merchant yang diterima (sama seperti `beranda_service`).
- Peran 2 → Peran 3 (backend FastAPI): saat startup panggil `poin_service.atur_pengirim_push(kirim_fcm)`, lalu jalankan penjadwal di `lifespan`, satu worker saja (`uvicorn api.main:app --workers 1`):
  ```python
  async def penjadwal():
      while True:
          try:
              await asyncio.to_thread(poin_service.bagikan_tawaran)
          except Exception:
              logging.exception("Penjadwal tawaran gagal")
          await asyncio.sleep(5)
  ```
  Panggil juga `poin_service.bagikan_tawaran()` setelah merchant mengonfirmasi pesanan antar dan setelah customer melanjutkan pencarian driver, sesudah transaksinya commit. Setelah driver membatalkan dari `ditugaskan`, kirim push ke customer: `{user_id: customer, jenis: "driver_batal", order_id, judul: "Driver membatalkan pesanan", isi: "Lanjutkan mencari driver lain? Tanpa jawaban dalam 5 menit, pesanan dibatalkan."}` (tanpa poin atau sanksi). `kirim_fcm(kejadian)` mencari token di tabel `perangkat` per `user_id`.
- Peran 3 → halaman Driver (direncanakan): `order_service.terima_tawaran()`, `get_tugas_aktif()`, `batalkan_tugas()`, `selesaikan_antar()`; untuk customer `lanjutkan_pencarian()`. Semua perubahan status pesanan tetap hanya di `order_service.py`, dengan satu pengecualian: batal otomatis order tanpa driver atau tanpa jawaban customer (`poin_service._batalkan_tanpa_driver`), karena itu hasil pembagian tawaran.

## Tooling & konvensi

- Python 3.10+, venv, `requirements.txt`: streamlit, pandas, matplotlib, bcrypt, requests, pytest
- Format kode: Black/Ruff via `pyproject.toml` (line-length 88)
- `.gitignore` sudah mencakup venv/, __pycache__/, *.db, .env, `.streamlit/secrets.toml`
- Google Maps: `GOOGLE_MAPS_API_KEY` (server, Routes API) di `.streamlit/secrets.toml`; secret di root otomatis jadi environment variable. Test tidak pernah memanggil Google: monkeypatch `lokasi_service.hitung_rute` atau `requests.post`.
- Satu branch per modul → PR ke `main`, Peran 3 pegang integrasi
- Database SQLite lokal (`data/foodrescue.db`), dibuat otomatis oleh `get_connection()`, tidak di-commit
- Perintah `!` di Claude Code berjalan di Git Bash: pakai `venv/Scripts/python` dan `rm`, bukan sintaks PowerShell
- Cara menjalankan aplikasi & akun demo: lihat `README.md`

## Yang belum dikerjakan / langkah selanjutnya

Rincian tugas pembaruan driver ada di dokumen tugas (Claude Docs): Peran 1 https://claude.ai/artifact/CGW8ib4i2efKu13vX2r9Qe, Peran 3 https://claude.ai/artifact/StwK9nCFsDMuUHJVavMrNS.

**Peran 2 (saya):**
- **Migrasi ke aplikasi native (Flutter + FastAPI):** checklist lengkap, aturan order antar dan poin yang baru, serta API berbayar ada di dokumen https://claude.ai/artifact/A24Q4pDoHdeJX7REec9687. Bagian A (schema v3, kini v4, dan seed), I (aturan poin, tawaran, ongkir, titik antar), B (penilaian pendaftaran), D (tawaran berbasis kejadian, kejadian push, penjadwal), dan E (beranda customer, statistik driver) selesai di branch `peran-2-native`.
- Batasan yang ditandai `shortcut:` di kode: rute tidak dihitung ulang selama perjalanan; jeda 60 detik untuk rute yang gagal disimpan di memori proses (hilang saat restart); cache jarak ongkir tanpa kedaluwarsa (perubahan jalan baru terbaca setelah restart).
- Rute Google dihitung di luar transaksi. Rute yang gagal (tanpa key, ditolak Google, jaringan) hanya melewati order itu dan dicatat lewat `logging`, sehingga pembagian tawaran tetap berjalan.

**Peran 1:** halaman Driver (`pages/6_Driver.py`), kolom berat per porsi di form menu, B1, B6.

**Peran 3:** alur antar di `order_service` (`create_order` dengan lokasi, `terima_tawaran`, `batalkan_tugas` (ke `menunggu_customer` + push `driver_batal`), `lanjutkan_pencarian`, batal customer dari `menunggu_customer` tanpa sanksi, `selesaikan_antar`, aturan batal, `verify_pickup` dua jalur, `get_tugas_aktif`), role `driver` + `require_login(*roles)`, lokasi toko dan form antar di halaman 4 & 5, `expire_outdated()` untuk status `ditugaskan` dan `menunggu_customer`, label status baru di halaman 5, test integrasi, B7.

**Kesepakatan tim** (angka poin, ongkir, batas jarak, batal otomatis, verifikasi titik antar, telat ke merchant) sudah diputuskan; lihat dokumen rencana di atas.

Temuan review di luar Peran 2 (perlu koordinasi dengan pemiliknya):
- **B1 (Peran 1):** `add_daily_record` tidak menangkap `sqlite3.IntegrityError` untuk tanggal duplikat → halaman crash. Ubah jadi `ValueError`.
- **B6 (Peran 1):** halaman 1 & 2 belum memakai `require_login()` — masih dropdown "pilih merchant", customer dan driver bisa mengedit menu merchant. Juga: navigasi sidebar palsu (markdown), `get_merchants()` duplikat, `st.success` + `st.rerun()` membuat pesan sukses hilang, `use_container_width` deprecated.
- **B7 (Peran 3):** tampilkan `get_rekomendasi_produksi()` di form listing; pengecekan `harga_normal is not None` di `listing_service` sudah tidak perlu.
- **Peran 3:** Food Impact Tracker belum ada sama sekali.
- `requirements.txt` tersimpan UTF-16 (hasil `pip freeze` di PowerShell) dan berisi 52 paket hasil freeze penuh.

## Peran 3 — alur antar dan backend API (4 Desember 2026)

- `services/order_service.py`: `create_order` (ambil/antar, ongkir lewat `ongkir_service`), `confirm_order` (antar -> `bagikan_tawaran()` setelah commit), `terima_tawaran`, `verify_pickup` (ambil -> selesai, antar -> diantar; kode antar tanpa driver ditolak), `selesaikan_antar`, `cancel_order`, `reject_order` (hanya pending/dikonfirmasi), `batalkan_tugas` (ke `menunggu_customer`, push `driver_batal`), `lanjutkan_pencarian`, `get_tugas_aktif`. `expire_outdated()` ikut menutup `ditugaskan` dan `menunggu_customer`; `diantar` tidak pernah kedaluwarsa.
- Pickup code pesanan antar hanya dilihat driver (saat `ditugaskan`); customer hanya melihat kode pesanan ambil; merchant tidak pernah melihat kode (`api/serialisasi.py`). Tidak ada poin di respons mana pun.
- `api/`: `main.py` (lifespan: `init_db`, `atur_pengirim_push` di `poin_service` dan `order_service`, penjadwal 5 detik), `auth.py` (JWT, `butuh_role`, blokir merchant/driver yang belum diterima), `pengguna.py`, `listing.py`, `pesanan.py`, `skema.py`, `serialisasi.py`, `config.py` (secret dari `.env`). `api/routes.py` hanya menyisakan nama lama.
- `services/akun_service.py` (daftar mitra + pengajuan, akun dibatalkan jika pengajuan gagal), `perangkat_service.py` (token FCM), `notifikasi_service.py` (`kirim_fcm`).
