-- database/schema.sql
PRAGMA foreign_keys = ON;
PRAGMA user_version = 6;  -- naikkan setiap schema berubah; get_connection() menolak DB versi lain

CREATE TABLE IF NOT EXISTS users (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    nama TEXT NOT NULL,
    email TEXT NOT NULL UNIQUE,
    password_hash TEXT NOT NULL,
    role TEXT NOT NULL CHECK (role IN ('merchant', 'customer', 'driver')),
    alamat TEXT                           -- lokasi merchant (tempat ambil/jemput)
);

-- calon driver dicari per role di setiap putaran pembagian tawaran
CREATE INDEX IF NOT EXISTS users_per_role ON users (role);

CREATE TABLE IF NOT EXISTS food_items (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    merchant_id INTEGER NOT NULL,
    nama_menu TEXT NOT NULL,
    kategori TEXT,
    harga_normal INTEGER NOT NULL DEFAULT 0 CHECK (harga_normal >= 0),
    foto_url TEXT,
    aktif BOOLEAN NOT NULL DEFAULT 1,
    berat_gram INTEGER CHECK (berat_gram > 0),  -- berat per porsi, ditampilkan ke driver
    FOREIGN KEY (merchant_id) REFERENCES users(id)
);

CREATE TABLE IF NOT EXISTS daily_records (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    food_item_id INTEGER NOT NULL,
    tanggal DATE NOT NULL,
    jumlah_produksi INTEGER NOT NULL CHECK (jumlah_produksi >= 0),
    jumlah_terjual INTEGER NOT NULL CHECK (jumlah_terjual BETWEEN 0 AND jumlah_produksi),
    FOREIGN KEY (food_item_id) REFERENCES food_items(id),
    UNIQUE (food_item_id, tanggal)  -- satu catatan per menu per hari
);

CREATE TABLE IF NOT EXISTS listings (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    food_item_id INTEGER NOT NULL,
    harga_khusus INTEGER NOT NULL CHECK (harga_khusus >= 0),
    stok INTEGER NOT NULL CHECK (stok >= 0),
    batas_waktu_pengambilan DATETIME NOT NULL,
    status TEXT NOT NULL DEFAULT 'aktif' CHECK (status IN ('aktif', 'habis', 'kedaluwarsa')),
    FOREIGN KEY (food_item_id) REFERENCES food_items(id)
);

-- beranda dan daftar listing hanya membaca listing aktif
CREATE INDEX IF NOT EXISTS listings_per_status ON listings (status);

CREATE TABLE IF NOT EXISTS orders (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    listing_id INTEGER NOT NULL,
    customer_id INTEGER NOT NULL,
    jumlah INTEGER NOT NULL CHECK (jumlah >= 1),
    status TEXT NOT NULL DEFAULT 'pending'
        CHECK (status IN ('pending', 'dikonfirmasi', 'menunggu_customer', 'ditugaskan',
                          'diantar', 'selesai', 'dibatalkan', 'kedaluwarsa',
                          'gagal_terkirim')),
    sudah_diverifikasi BOOLEAN NOT NULL DEFAULT 0,
    pickup_code TEXT UNIQUE,              -- NULL saat pending, diisi saat dikonfirmasi
    waktu_pesan DATETIME NOT NULL,
    waktu_konfirmasi DATETIME,            -- NULL sampai merchant konfirmasi; diisi ulang
                                          -- saat driver batal dan saat pencarian dilanjutkan
    waktu_selesai DATETIME,               -- NULL sampai pickup selesai
    metode TEXT NOT NULL DEFAULT 'ambil' CHECK (metode IN ('ambil', 'antar')),
    alamat_antar TEXT,                    -- wajib jika antar
    lat_antar REAL CHECK (lat_antar BETWEEN -90 AND 90),      -- lokasi customer saat memesan
    lng_antar REAL CHECK (lng_antar BETWEEN -180 AND 180),
    ongkir INTEGER NOT NULL DEFAULT 0 CHECK (ongkir >= 0),
    driver_id INTEGER,                    -- NULL sampai driver mengambil tugas
    waktu_ditugaskan DATETIME,            -- NULL sampai driver mengambil tugas
    waktu_diantar DATETIME,               -- NULL sampai merchant menyerahkan ke driver
    FOREIGN KEY (listing_id) REFERENCES listings(id),
    FOREIGN KEY (customer_id) REFERENCES users(id),
    FOREIGN KEY (driver_id) REFERENCES users(id),
    -- ambil sendiri: tanpa alamat antar, lokasi, ongkir, dan driver
    CHECK (metode = 'antar' OR (alamat_antar IS NULL AND lat_antar IS NULL
                                AND lng_antar IS NULL AND ongkir = 0 AND driver_id IS NULL)),
    CHECK (metode = 'ambil' OR (alamat_antar IS NOT NULL AND trim(alamat_antar) != ''
                                AND lat_antar IS NOT NULL AND lng_antar IS NOT NULL)),
    -- driver tercatat sejak mengambil tugas, jadi status ini hanya ada di pesanan antar;
    -- gagal_terkirim: driver menandai terkirim di luar toleransi titik antar
    CHECK (status NOT IN ('ditugaskan', 'diantar', 'gagal_terkirim') OR driver_id IS NOT NULL),
    CHECK (status NOT IN ('pending', 'dikonfirmasi', 'menunggu_customer')
           OR driver_id IS NULL),
    -- menunggu_customer: driver batal sebelum mengambil makanan, customer memilih
    -- melanjutkan pencarian atau batal
    CHECK (status != 'menunggu_customer' OR metode = 'antar')
);

-- dibaca di setiap putaran pembagian tawaran (tiap 5 detik), statistik driver, dan beranda
CREATE INDEX IF NOT EXISTS orders_per_status ON orders (status);
CREATE INDEX IF NOT EXISTS orders_per_driver ON orders (driver_id);
CREATE INDEX IF NOT EXISTS orders_per_customer ON orders (customer_id);

-- Satu-satunya sumber Poin Pengantaran: poin = 100 + SUM(perubahan) per user.
-- Sengaja tidak disimpan di users, supaya tidak ikut ke objek User di halaman;
-- hanya services/poin_service.py yang membacanya.
CREATE TABLE IF NOT EXISTS riwayat_poin (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    user_id INTEGER NOT NULL,
    order_id INTEGER NOT NULL,
    perubahan INTEGER NOT NULL,           -- yang benar-benar diterapkan (poin tetap 0..100)
    alasan TEXT NOT NULL,                 -- kunci _ATURAN_POIN di services/poin_service.py
    waktu DATETIME NOT NULL,
    FOREIGN KEY (user_id) REFERENCES users(id),
    FOREIGN KEY (order_id) REFERENCES orders(id)
);

-- poin dihitung per user dan sanksi telat dicek per order di setiap putaran
CREATE INDEX IF NOT EXISTS riwayat_poin_per_user ON riwayat_poin (user_id);
CREATE INDEX IF NOT EXISTS riwayat_poin_per_order ON riwayat_poin (order_id);

-- Lokasi toko merchant dan posisi terakhir driver. Driver dianggap online selama
-- posisinya diperbarui dalam 2 menit terakhir (lihat services/poin_service.py).
CREATE TABLE IF NOT EXISTS lokasi_user (
    user_id INTEGER PRIMARY KEY,
    lat REAL NOT NULL CHECK (lat BETWEEN -90 AND 90),
    lng REAL NOT NULL CHECK (lng BETWEEN -180 AND 180),
    waktu DATETIME NOT NULL,
    FOREIGN KEY (user_id) REFERENCES users(id)
);

-- Setiap penetapan titik toko: saat pendaftaran merchant diterima, lalu setiap pindah.
-- Baris terakhir = awal hitungan 180 hari sebelum toko boleh pindah lagi
-- (lokasi_user.waktu tidak bisa dipakai karena ikut berubah setiap titik disimpan).
CREATE TABLE IF NOT EXISTS riwayat_lokasi_toko (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    merchant_id INTEGER NOT NULL,
    lat REAL NOT NULL CHECK (lat BETWEEN -90 AND 90),
    lng REAL NOT NULL CHECK (lng BETWEEN -180 AND 180),
    alamat TEXT NOT NULL CHECK (trim(alamat) <> ''),
    waktu DATETIME NOT NULL,
    FOREIGN KEY (merchant_id) REFERENCES users(id)
);

-- Alamat tersimpan customer untuk pesanan antar, paling banyak 5 per customer
-- (dijaga services/alamat_service.py). Pesanan tetap menyalin alamatnya sendiri.
CREATE TABLE IF NOT EXISTS alamat_customer (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    customer_id INTEGER NOT NULL,
    nama TEXT NOT NULL CHECK (trim(nama) <> ''),  -- Rumah, Kos, Kantor, ...
    alamat TEXT NOT NULL CHECK (trim(alamat) <> ''),
    lat REAL NOT NULL CHECK (lat BETWEEN -90 AND 90),
    lng REAL NOT NULL CHECK (lng BETWEEN -180 AND 180),
    waktu DATETIME NOT NULL,
    FOREIGN KEY (customer_id) REFERENCES users(id)
);
CREATE INDEX IF NOT EXISTS alamat_per_customer ON alamat_customer (customer_id);

-- Notifikasi order: satu order ditawarkan ke satu driver selama 30 detik.
-- Order yang dilewati atau tidak direspons tidak ditawarkan lagi ke driver yang sama.
-- terlalu_jauh: rute driver -> merchant -> customer lebih dari 20 km, tidak pernah tampil
-- ke driver; dicatat supaya rutenya tidak dihitung ulang ke Google.
CREATE TABLE IF NOT EXISTS tawaran (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    order_id INTEGER NOT NULL,
    driver_id INTEGER NOT NULL,
    status TEXT NOT NULL DEFAULT 'aktif'
        CHECK (status IN ('aktif', 'diterima', 'dilewati', 'kedaluwarsa', 'terlalu_jauh')),
    waktu DATETIME NOT NULL,              -- saat ditawarkan
    jarak_meter INTEGER NOT NULL CHECK (jarak_meter >= 0),   -- driver -> merchant -> customer
    durasi_detik INTEGER NOT NULL CHECK (durasi_detik >= 0),
    rute TEXT NOT NULL,                   -- JSON per ruas: jarak, durasi, polyline
    FOREIGN KEY (order_id) REFERENCES orders(id),
    FOREIGN KEY (driver_id) REFERENCES users(id),
    UNIQUE (order_id, driver_id)
);

-- satu tawaran aktif per order dan per driver, juga saat dua halaman driver membagikan bersamaan
CREATE UNIQUE INDEX IF NOT EXISTS tawaran_aktif_per_order ON tawaran (order_id)
    WHERE status = 'aktif';
CREATE UNIQUE INDEX IF NOT EXISTS tawaran_aktif_per_driver ON tawaran (driver_id)
    WHERE status = 'aktif';
-- tawaran aktif dicari di setiap putaran pembagian
CREATE INDEX IF NOT EXISTS tawaran_per_status ON tawaran (status);

-- Token Firebase Cloud Messaging per HP untuk notifikasi push. Satu user boleh punya
-- beberapa HP; HP yang dipakai login akun lain cukup memindahkan user_id-nya.
CREATE TABLE IF NOT EXISTS perangkat (
    token TEXT NOT NULL PRIMARY KEY CHECK (trim(token) != ''),
    user_id INTEGER NOT NULL,
    diperbarui DATETIME NOT NULL,
    FOREIGN KEY (user_id) REFERENCES users(id)
);

-- Pendaftaran merchant/driver lewat form yang dinilai otomatis (services/pendaftaran_service.py).
-- Hanya dibuka 14 hari pertama tiap kuartal; satu pengajuan per user per kuartal, jadi yang
-- ditolak baru bisa mengajukan lagi di kuartal berikutnya. Status akun = pengajuan terakhir.
CREATE TABLE IF NOT EXISTS pendaftaran (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    user_id INTEGER NOT NULL,
    role_diajukan TEXT NOT NULL CHECK (role_diajukan IN ('merchant', 'driver')),
    kuartal TEXT NOT NULL CHECK (kuartal GLOB '[0-9][0-9][0-9][0-9]-Q[1-4]'),  -- 2027-Q1
    data TEXT NOT NULL CHECK (json_valid(data) AND json_type(data) = 'object'),  -- isi form
    status TEXT NOT NULL CHECK (status IN ('diterima', 'ditolak')),
    alasan TEXT NOT NULL DEFAULT '[]'     -- JSON array alasan penolakan
        CHECK (json_valid(alasan) AND json_type(alasan) = 'array'),
    waktu DATETIME NOT NULL,
    FOREIGN KEY (user_id) REFERENCES users(id),
    UNIQUE (user_id, kuartal),
    -- ditolak selalu punya alasan, diterima tidak
    CHECK ((status = 'diterima') = (json_array_length(alasan) = 0))
);
