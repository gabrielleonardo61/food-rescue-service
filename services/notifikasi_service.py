"""Pengiriman notifikasi push lewat Firebase Cloud Messaging (Peran 3).

Kunci service account ada di luar folder proyek; path-nya dari FIREBASE_KEY_PATH.
Tanpa kunci (misalnya saat pengembangan), push dilewati dan hanya dicatat.
Isi push hanya judul, isi, jenis, dan order_id: tidak pernah memuat poin.
"""

import logging

from services import perangkat_service

_log = logging.getLogger(__name__)
_app = None  # aplikasi Firebase, dibuat saat pertama dipakai


def _inisialisasi():
    """Aplikasi Firebase, atau None jika kunci belum diatur."""
    global _app
    if _app is not None:
        return _app
    from api import config  # impor lokal: services tidak bergantung pada api saat uji

    path = config.firebase_key_path()
    if not path:
        return None
    import firebase_admin
    from firebase_admin import credentials

    _app = firebase_admin.initialize_app(credentials.Certificate(path))
    return _app


def _kirim_satu(token: str, judul: str, isi: str, data: dict[str, str]) -> bool:
    """Kirim ke satu HP. Kembalikan False jika token ditolak FCM (harus dihapus).

    token berisi Firebase Installation ID (FID) dari register()/onRegistered di
    aplikasi; nama kolom dan field API tetap "token".
    """
    from firebase_admin import messaging

    pesan = messaging.Message(
        fid=token,
        notification=messaging.Notification(title=judul, body=isi),
        data=data,
    )
    try:
        messaging.send(pesan, app=_inisialisasi())
    except (messaging.UnregisteredError, messaging.SenderIdMismatchError):
        return False
    return True


def kirim_fcm(kejadian: list[dict]) -> None:
    """Kirim setiap kejadian ke semua HP penerimanya, lalu hapus token yang ditolak.

    Bentuk kejadian dari poin_service/order_service: user_id, jenis, order_id,
    judul, isi. Gagal ke satu HP tidak menghentikan yang lain.
    """
    if _inisialisasi() is None:
        _log.warning("FIREBASE_KEY_PATH belum diatur; %d push dilewati", len(kejadian))
        return
    ditolak = []
    for item in kejadian:
        data = {"jenis": str(item["jenis"]), "order_id": str(item["order_id"])}
        for token in perangkat_service.get_tokens(item["user_id"]):
            try:
                if not _kirim_satu(token, item["judul"], item["isi"], data):
                    ditolak.append(token)
            except Exception:  # noqa: BLE001
                _log.exception("Push ke satu perangkat gagal")
    perangkat_service.hapus_token_ditolak(ditolak)
