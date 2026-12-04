"""Token login (JWT). Tanpa FastAPI, jadi mudah diuji sendiri."""

from datetime import datetime, timedelta, timezone

import jwt

from api import config
from models.user import User


class TokenTidakValid(Exception):
    """Token rusak, salah tanda tangan, atau kedaluwarsa; pesannya aman ditampilkan."""


def buat_token(user: User) -> str:
    sekarang = datetime.now(timezone.utc)
    return jwt.encode(
        {
            "user_id": user.id,
            "role": user.role,
            "iat": sekarang,
            "exp": sekarang + timedelta(minutes=config.masa_berlaku_menit()),
        },
        config.jwt_secret(),
        algorithm=config.JWT_ALGORITMA,
    )


def baca_token(token: str) -> dict:
    try:
        isi = jwt.decode(
            token,
            config.jwt_secret(),
            algorithms=[config.JWT_ALGORITMA],  # tolak "alg: none"
            options={"require": ["exp", "user_id", "role"]},
        )
    except jwt.ExpiredSignatureError:
        raise TokenTidakValid("Sesi sudah berakhir, silakan login lagi.") from None
    except jwt.InvalidTokenError:
        raise TokenTidakValid("Token tidak valid.") from None
    if not isinstance(isi["user_id"], int) or isinstance(isi["user_id"], bool):
        raise TokenTidakValid("Token tidak valid.")
    return isi
