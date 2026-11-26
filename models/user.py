from dataclasses import dataclass


@dataclass
class User:
    id: int
    nama: str
    email: str
    password_hash: str
    role: str  # "merchant" atau "customer"