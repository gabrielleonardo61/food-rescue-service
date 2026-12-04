"""Registrasi dan login (Peran 3)."""

import sqlite3

import bcrypt

from models.user import User
from services.db_utils import transaction

ROLES = ("merchant", "customer", "driver")


def hash_password(password: str) -> str:
    return bcrypt.hashpw(password.encode(), bcrypt.gensalt()).decode()


def register(nama: str, email: str, password: str, role: str) -> User:
    nama = nama.strip()
    email = email.strip().lower()
    if not nama:
        raise ValueError("Nama wajib diisi.")
    if "@" not in email:
        raise ValueError("Email tidak valid.")
    if len(password) < 8:
        raise ValueError("Password minimal 8 karakter.")
    if len(password.encode()) > 72:  # batas bcrypt
        raise ValueError("Password terlalu panjang.")
    if role not in ROLES:
        raise ValueError("Role tidak dikenal.")

    password_hash = hash_password(password)
    try:
        with transaction() as conn:
            cursor = conn.execute(
                """INSERT INTO users (nama, email, password_hash, role)
                   VALUES (?, ?, ?, ?)""",
                (nama, email, password_hash, role),
            )
    except sqlite3.IntegrityError:
        raise ValueError("Email sudah terdaftar.") from None
    return User(cursor.lastrowid, nama, email, password_hash, role)


def login(email: str, password: str) -> User | None:
    with transaction() as conn:
        row = conn.execute(
            "SELECT * FROM users WHERE email = ?", (email.strip().lower(),)
        ).fetchone()
    if row is None:
        return None
    try:
        valid = bcrypt.checkpw(password.encode(), row["password_hash"].encode())
    except ValueError:  # hash tidak valid atau password melebihi batas bcrypt
        return None
    return User(**dict(row)) if valid else None
