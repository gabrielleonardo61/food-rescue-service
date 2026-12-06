"""Pendaftaran akun merchant dan driver lewat form (Peran 3)."""

from services import auth_service, lokasi_service, pendaftaran_service
from services.db_utils import transaction


def ajukan(user_id: int, form: dict) -> dict:
    """Kirim form pendaftaran untuk akun yang sudah ada.

    Jika merchant diterima, alamat toko dan lokasinya diambil dari form.
    """
    hasil = pendaftaran_service.ajukan_pendaftaran(user_id, form)
    if hasil["status"] == "diterima":
        with transaction() as conn:
            role = conn.execute(
                "SELECT role FROM users WHERE id = ?", (user_id,)
            ).fetchone()["role"]
        if role == "merchant":
            # Juga awal hitungan 180 hari sebelum toko boleh pindah.
            lokasi_service.tetapkan_toko(
                user_id, form["lat"], form["lng"], form["alamat"]
            )
    return hasil


def daftar_mitra(nama: str, email: str, password: str, role: str, form: dict) -> dict:
    """Buat akun merchant/driver sekaligus mengajukan pendaftarannya.

    Periode dicek dulu, dan akun dihapus lagi jika pengajuan gagal, supaya tidak
    ada akun merchant/driver yang terbuat tanpa pengajuan.
    """
    if role not in ("merchant", "driver"):
        raise ValueError("Role harus merchant atau driver.")
    periode = pendaftaran_service.periode_pendaftaran()
    if not periode["buka"]:
        raise ValueError(
            "Pendaftaran merchant dan driver sedang ditutup. Pendaftaran "
            f"berikutnya dibuka {periode['buka_berikutnya'].isoformat()}."
        )

    user = auth_service.register(nama, email, password, role)
    try:
        hasil = ajukan(user.id, form)
    except Exception:
        with transaction() as conn:
            conn.execute("DELETE FROM pendaftaran WHERE user_id = ?", (user.id,))
            conn.execute("DELETE FROM lokasi_user WHERE user_id = ?", (user.id,))
            conn.execute(
                "DELETE FROM riwayat_lokasi_toko WHERE merchant_id = ?", (user.id,)
            )
            conn.execute("DELETE FROM users WHERE id = ?", (user.id,))
        raise
    return {"user_id": user.id, **hasil}
