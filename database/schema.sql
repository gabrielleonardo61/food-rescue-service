-- database/schema.sql
PRAGMA foreign_keys = ON;

CREATE TABLE IF NOT EXISTS users (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    nama TEXT NOT NULL,
    email TEXT NOT NULL UNIQUE,
    password_hash TEXT NOT NULL,
    role TEXT NOT NULL CHECK (role IN ('merchant', 'customer'))
);

CREATE TABLE IF NOT EXISTS food_items (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    merchant_id INTEGER NOT NULL,
    nama_menu TEXT NOT NULL,
    kategori TEXT,
    harga_normal INTEGER,
    foto_url TEXT,
    aktif BOOLEAN NOT NULL DEFAULT 1,
    FOREIGN KEY (merchant_id) REFERENCES users(id)
);

CREATE TABLE IF NOT EXISTS daily_records (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    food_item_id INTEGER NOT NULL,
    tanggal DATE NOT NULL,
    jumlah_produksi INTEGER NOT NULL,
    jumlah_terjual INTEGER NOT NULL,
    FOREIGN KEY (food_item_id) REFERENCES food_items(id),
    UNIQUE (food_item_id, tanggal)  -- satu catatan per menu per hari
);

CREATE TABLE IF NOT EXISTS listings (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    food_item_id INTEGER NOT NULL,
    harga_khusus INTEGER NOT NULL,
    stok INTEGER NOT NULL,
    batas_waktu_pengambilan DATETIME NOT NULL,
    status TEXT NOT NULL DEFAULT 'aktif' CHECK (status IN ('aktif', 'habis', 'kedaluwarsa')),
    FOREIGN KEY (food_item_id) REFERENCES food_items(id)
);

CREATE TABLE IF NOT EXISTS orders (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    listing_id INTEGER NOT NULL,
    customer_id INTEGER NOT NULL,
    jumlah INTEGER NOT NULL,
    status TEXT NOT NULL DEFAULT 'pending'
        CHECK (status IN ('pending', 'dikonfirmasi', 'selesai', 'dibatalkan', 'kedaluwarsa')),
    sudah_diverifikasi BOOLEAN NOT NULL DEFAULT 0,
    pickup_code TEXT,                     -- NULL saat pending, diisi saat dikonfirmasi
    waktu_pesan DATETIME NOT NULL,
    waktu_konfirmasi DATETIME,            -- NULL sampai merchant konfirmasi
    waktu_selesai DATETIME,               -- NULL sampai pickup selesai
    FOREIGN KEY (listing_id) REFERENCES listings(id),
    FOREIGN KEY (customer_id) REFERENCES users(id)
);