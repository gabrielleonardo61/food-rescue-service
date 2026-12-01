from dataclasses import dataclass


@dataclass
class User:
    id: int
    nama: str
    email: str
    password_hash: str
    role: str  # "merchant", "customer", atau "driver"
    alamat: str | None = None
