"""Login, pengguna saat ini, dan pengecekan role.

Cara memakai di endpoint baru:

    from api.auth import get_current_customer, get_current_driver, \\
        get_current_merchant, get_current_user, butuh_role

    @router.get("/contoh")
    def contoh(user=Depends(get_current_merchant)): ...

- get_current_user: token valid (401 jika tidak). Tidak mengecek status akun;
  dipakai endpoint status pendaftaran dan perangkat.
- butuh_role("merchant", ...): token valid, role cocok (403 jika tidak), dan untuk
  merchant/driver status akunnya harus `aktif` (403 jika belum diterima).
"""

from fastapi import APIRouter, Depends, HTTPException
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer

from api import serialisasi
from api.skema import LoginIn
from api.token import TokenTidakValid, baca_token, buat_token
from database.connection import get_connection
from models.user import User
from services import auth_service, pendaftaran_service

router = APIRouter(tags=["Login"])
_bearer = HTTPBearer(auto_error=False)


def get_current_user(
    kredensial: HTTPAuthorizationCredentials | None = Depends(_bearer),
) -> User:
    if kredensial is None:
        raise HTTPException(status_code=401, detail="Silakan login dulu.")
    try:
        isi = baca_token(kredensial.credentials)
    except TokenTidakValid as error:
        raise HTTPException(status_code=401, detail=str(error)) from error

    conn = get_connection()
    try:
        row = conn.execute(
            "SELECT * FROM users WHERE id = ?", (isi["user_id"],)
        ).fetchone()
    finally:
        conn.close()
    if row is None or row["role"] != isi["role"]:
        raise HTTPException(status_code=401, detail="Akun tidak valid.")
    return User(**dict(row))


def butuh_role(*roles: str):
    """Dependency: user harus ber-role salah satu `roles` dan akunnya aktif."""

    def dependency(user: User = Depends(get_current_user)) -> User:
        if user.role not in roles:
            raise HTTPException(status_code=403, detail="Akses tidak diizinkan.")
        if pendaftaran_service.status_akun(user.id) != "aktif":
            raise HTTPException(
                status_code=403,
                detail="Akun belum diterima. Lihat status pendaftaran Anda.",
            )
        return user

    return dependency


get_current_customer = butuh_role("customer")
get_current_merchant = butuh_role("merchant")
get_current_driver = butuh_role("driver")


@router.post("/auth/login")
def login(data: LoginIn):
    user = auth_service.login(data.email, data.password)
    if user is None:
        raise HTTPException(status_code=401, detail="Email atau password salah.")
    return {
        "access_token": buat_token(user),
        "token_type": "bearer",
        "user": serialisasi.akun(user, pendaftaran_service.status_akun(user.id)),
    }
