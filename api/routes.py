
"""Autentikasi dan dependency untuk API FoodRescue."""

import os

from fastapi import APIRouter, Depends, HTTPException
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from itsdangerous import BadSignature, SignatureExpired, URLSafeTimedSerializer
from pydantic import BaseModel

from services.auth_service import login
from models.user import User

router = APIRouter(tags=["Authentication"])
security = HTTPBearer()

SECRET_KEY = os.getenv("FOODRESCUE_SECRET_KEY", "dev-only-change-this-secret")
serializer = URLSafeTimedSerializer(SECRET_KEY, salt="foodrescue-auth")
TOKEN_MAX_AGE = 60 * 60 * 24 * 7


class LoginInput(BaseModel):
    email: str
    password: str


def create_token(user: User) -> str:
    return serializer.dumps({"user_id": user.id, "role": user.role})


def get_current_user(
    credentials: HTTPAuthorizationCredentials = Depends(security),
):
    token = credentials.credentials

    try:
        payload = serializer.loads(token, max_age=TOKEN_MAX_AGE)
    except SignatureExpired:
        raise HTTPException(status_code=401, detail="Token sudah kedaluwarsa.")
    except BadSignature:
        raise HTTPException(status_code=401, detail="Token tidak valid.")

    from database.connection import get_connection

    conn = get_connection()
    try:
        row = conn.execute(
            "SELECT * FROM users WHERE id = ?",
            (payload.get("user_id"),),
        ).fetchone()
    finally:
        conn.close()

    if row is None or row["role"] != payload.get("role"):
        raise HTTPException(status_code=401, detail="Akun tidak valid.")

    return User(**dict(row))


def get_current_merchant(user=Depends(get_current_user)):
    if user.role != "merchant":
        raise HTTPException(
            status_code=403,
            detail="Akses hanya untuk merchant.",
        )
    return user


@router.post("/auth/login")
def api_login(data: LoginInput):
    user = login(data.email, data.password)

    if user is None:
        raise HTTPException(
            status_code=401,
            detail="Email atau password salah.",
        )

    return {
        "access_token": create_token(user),
        "token_type": "bearer",
        "user": {
            "id": user.id,
            "nama": user.nama,
            "email": user.email,
            "role": user.role,
        },
    }
