"""Konfigurasi API dari environment variable atau file .env (tidak di-commit)."""

import os

from dotenv import load_dotenv

load_dotenv()  # tidak menimpa environment variable yang sudah ada

JWT_ALGORITMA = "HS256"
_PANJANG_MINIMAL_SECRET = 32


def jwt_secret() -> str:
    """Secret penanda token login. Wajib diisi sendiri: acak dan panjang."""
    secret = os.getenv("FOODRESCUE_JWT_SECRET", "")
    if len(secret) < _PANJANG_MINIMAL_SECRET:
        raise RuntimeError(
            "FOODRESCUE_JWT_SECRET belum diatur atau kurang dari "
            f"{_PANJANG_MINIMAL_SECRET} karakter. Buat dengan: "
            'python -c "import secrets; print(secrets.token_urlsafe(48))"'
        )
    return secret


def masa_berlaku_menit() -> int:
    return int(os.getenv("FOODRESCUE_JWT_MENIT", str(60 * 24 * 7)))


def firebase_key_path() -> str | None:
    """Path file kunci service account Firebase; file ada di luar folder proyek."""
    return os.getenv("FIREBASE_KEY_PATH") or None
