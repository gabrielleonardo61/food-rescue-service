"""Token notifikasi push (FCM) per HP (Peran 3). Satu user boleh punya banyak HP."""

from services.db_utils import now_text, transaction


def simpan_token(user_id: int, token: str) -> None:
    """Simpan token, atau pindahkan ke user yang sedang login di HP ini."""
    token = (token or "").strip()
    if not token:
        raise ValueError("Token perangkat tidak boleh kosong.")
    with transaction() as conn:
        conn.execute(
            """INSERT INTO perangkat (token, user_id, diperbarui) VALUES (?, ?, ?)
               ON CONFLICT (token) DO UPDATE
               SET user_id = excluded.user_id, diperbarui = excluded.diperbarui""",
            (token, user_id, now_text()),
        )


def hapus_token(user_id: int, token: str) -> bool:
    """Hapus token saat logout. Hanya token milik user itu sendiri."""
    with transaction() as conn:
        cursor = conn.execute(
            "DELETE FROM perangkat WHERE token = ? AND user_id = ?",
            ((token or "").strip(), user_id),
        )
    return cursor.rowcount == 1


def get_tokens(user_id: int) -> list[str]:
    with transaction() as conn:
        rows = conn.execute(
            "SELECT token FROM perangkat WHERE user_id = ?", (user_id,)
        ).fetchall()
    return [row["token"] for row in rows]


def hapus_token_ditolak(tokens: list[str]) -> None:
    """Hapus token yang ditolak FCM (aplikasi dihapus atau token kedaluwarsa)."""
    if not tokens:
        return
    with transaction() as conn:
        conn.executemany(
            "DELETE FROM perangkat WHERE token = ?", [(t,) for t in tokens]
        )
