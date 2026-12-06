# services/pendaftaran_service.py
# Pendaftaran merchant dan driver lewat form yang dinilai otomatis (Peran 2).
# Sistem hanya menilai kelengkapan dan aturan (tanggal berlaku, format, usia);
# keaslian dokumen tidak bisa diperiksa karena tidak ada akses ke data pemerintah.
import json
import re
import sqlite3
from datetime import date, datetime, timedelta

from database.connection import get_connection

_HARI_PERIODE = 14  # pendaftaran dibuka 14 hari pertama tiap kuartal
_USIA_MINIMAL = 17  # syarat SIM C
_USIA_MOTOR_MAKSIMAL = 15
_JENIS_USAHA = ("makanan", "minuman", "makanan dan minuman")

_NO_HP = re.compile(r"(\+62|0)8\d{8,11}")  # 10-13 digit dengan awalan 0
_NO_SIM = re.compile(r"\d{12,16}")
_PLAT = re.compile(r"[A-Z]{1,2} ?\d{1,4}( ?[A-Z]{1,3})?")  # B 1234 KJA
_NIB = re.compile(r"\d{13}")
_JAM = re.compile(r"([01]\d|2[0-3]):[0-5]\d")


def periode_pendaftaran(tanggal: date | None = None) -> dict:
    """Periode pendaftaran untuk tanggal ini (default hari ini).

    Hasil: buka (bool), kuartal ("2027-Q1"), tutup (tanggal terakhir periode kuartal
    ini), buka_berikutnya (awal periode kuartal berikutnya).
    """
    tanggal = tanggal or _sekarang().date()
    awal = _awal_kuartal(tanggal)
    tutup = awal + timedelta(days=_HARI_PERIODE - 1)
    return {
        "buka": tanggal <= tutup,
        "kuartal": _label_kuartal(tanggal),
        "tutup": tutup,
        "buka_berikutnya": _awal_kuartal(awal + timedelta(days=92)),
    }


def nilai_driver(form: dict, tanggal: date) -> list[str]:
    """Alasan penolakan calon driver pada tanggal pengajuan; kosong berarti lolos."""
    alasan = []
    lahir = _tanggal(form.get("tanggal_lahir"))
    if lahir is None:
        alasan.append("Tanggal lahir tidak valid")
    elif _usia(lahir, tanggal) < _USIA_MINIMAL:
        alasan.append(f"Usia minimal {_USIA_MINIMAL} tahun")
    if not _cocok(_NO_HP, _rapikan(form.get("no_hp"))):
        alasan.append("Nomor HP tidak valid")
    if not _cocok(_NO_SIM, _rapikan(form.get("no_sim"))):
        alasan.append("Nomor SIM C tidak valid")
    sim = _tanggal(form.get("sim_berlaku_sampai"))
    if sim is None or sim < tanggal:
        alasan.append("SIM C sudah tidak berlaku")
    plat = form.get("plat_nomor")
    if not isinstance(plat, str) or not _cocok(_PLAT, " ".join(plat.upper().split())):
        alasan.append("Plat nomor tidak valid")
    stnk = _tanggal(form.get("stnk_berlaku_sampai"))
    if stnk is None or stnk < tanggal:
        alasan.append("STNK sudah tidak berlaku")
    tahun_motor = form.get("tahun_motor")
    if not _bilangan_bulat(tahun_motor) or tahun_motor > tanggal.year:
        alasan.append("Tahun motor tidak valid")
    elif tanggal.year - tahun_motor > _USIA_MOTOR_MAKSIMAL:
        alasan.append(f"Usia motor lebih dari {_USIA_MOTOR_MAKSIMAL} tahun")
    if form.get("setuju_sk") is not True:
        alasan.append("Syarat dan ketentuan driver belum disetujui")
    return alasan


def nilai_merchant(form: dict) -> list[str]:
    """Alasan penolakan calon merchant; kosong berarti lolos."""
    alasan = []
    if not _terisi(form.get("nama_usaha")):
        alasan.append("Nama usaha wajib diisi")
    if form.get("jenis_usaha") not in _JENIS_USAHA:
        alasan.append("Jenis usaha harus makanan dan/atau minuman")
    if not _terisi(form.get("alamat")):
        alasan.append("Alamat toko wajib diisi")
    lat, lng = form.get("lat"), form.get("lng")
    if not (_angka(lat) and _angka(lng) and -90 <= lat <= 90 and -180 <= lng <= 180):
        alasan.append("Lokasi toko di peta wajib diisi")
    buka, tutup = form.get("jam_buka"), form.get("jam_tutup")
    if not (_cocok(_JAM, buka) and _cocok(_JAM, tutup) and buka != tutup):
        alasan.append("Jam operasional tidak valid")
    nib = form.get("nib")
    if nib not in (None, "") and not _cocok(_NIB, _rapikan(nib)):
        alasan.append("NIB harus 13 digit")
    if form.get("pernyataan_keamanan_pangan") is not True:
        alasan.append("Pernyataan keamanan pangan belum disetujui")
    if not _cocok(_NO_HP, _rapikan(form.get("no_hp"))):
        alasan.append("Nomor HP tidak valid")
    if form.get("setuju_sk") is not True:
        alasan.append("Syarat dan ketentuan merchant belum disetujui")
    return alasan


def ajukan_pendaftaran(user_id: int, form: dict, conn=None) -> dict:
    """Nilai dan simpan form pendaftaran merchant/driver sesuai role akunnya.

    Hasil: status ("diterima"/"ditolak"), alasan (list), kuartal. ValueError jika di
    luar periode, akun bukan merchant/driver, sudah diterima, atau sudah mengajukan
    di kuartal ini (yang ditolak baru bisa mengajukan lagi kuartal berikutnya).
    """
    sekarang = _sekarang()
    periode = periode_pendaftaran(sekarang.date())
    if not periode["buka"]:
        raise ValueError(
            "Pendaftaran merchant dan driver hanya dibuka 1-14 Januari, April, Juli, "
            f"dan Oktober. Pendaftaran berikutnya dibuka "
            f"{periode['buka_berikutnya'].isoformat()}."
        )

    own_conn = conn is None
    conn = conn or get_connection()
    try:
        with conn:
            user = conn.execute(
                "SELECT role FROM users WHERE id = ?", (user_id,)
            ).fetchone()
            if user is None or user[0] not in ("merchant", "driver"):
                raise ValueError(
                    "Hanya akun merchant atau driver yang perlu mendaftar."
                )
            if status_akun(user_id, conn) == "aktif":
                raise ValueError("Akun sudah diterima.")
            role = user[0]
            alasan = (
                nilai_driver(form, sekarang.date())
                if role == "driver"
                else nilai_merchant(form)
            )
            status = "ditolak" if alasan else "diterima"
            try:
                conn.execute(
                    "INSERT INTO pendaftaran (user_id, role_diajukan, kuartal, data, "
                    "status, alasan, waktu) VALUES (?, ?, ?, ?, ?, ?, ?)",
                    (
                        user_id,
                        role,
                        periode["kuartal"],
                        json.dumps(form),
                        status,
                        json.dumps(alasan),
                        sekarang.isoformat(timespec="seconds"),
                    ),
                )
            except sqlite3.IntegrityError:  # UNIQUE(user_id, kuartal)
                raise ValueError(
                    "Pendaftaran kuartal ini sudah diajukan. Pengajuan berikutnya "
                    f"dibuka {periode['buka_berikutnya'].isoformat()}."
                ) from None
    finally:
        if own_conn:
            conn.close()
    return {"status": status, "alasan": alasan, "kuartal": periode["kuartal"]}


def status_akun(user_id: int, conn=None) -> str:
    """'aktif', 'ditolak', atau 'belum_mendaftar'. Customer selalu aktif; merchant dan
    driver mengikuti pengajuan terakhir."""
    own_conn = conn is None
    conn = conn or get_connection()
    try:
        row = conn.execute(
            f"SELECT u.role, {status_terakhir_sql('u.id')} FROM users u WHERE u.id = ?",
            (user_id,),
        ).fetchone()
    finally:
        if own_conn:
            conn.close()
    if row is None:
        raise ValueError("Akun tidak ditemukan.")
    role, status = row[0], row[1]
    if role == "customer" or status == "diterima":
        return "aktif"
    return status or "belum_mendaftar"


def pengajuan_terakhir(user_id: int, conn=None) -> dict | None:
    """Pengajuan terakhir user: status, alasan (list), kuartal; None jika belum pernah
    mengajukan. Isi form tidak ikut karena berisi data pribadi."""
    own_conn = conn is None
    conn = conn or get_connection()
    try:
        row = conn.execute(
            "SELECT p.status, p.alasan, p.kuartal FROM pendaftaran p "
            f"WHERE p.user_id = ? {_URUT_TERAKHIR}",
            (user_id,),
        ).fetchone()
    finally:
        if own_conn:
            conn.close()
    if row is None:
        return None
    status, alasan, kuartal = row
    return {"status": status, "alasan": json.loads(alasan), "kuartal": kuartal}


# Pengajuan terakhir = id terbesar; dipakai status_terakhir_sql dan pengajuan_terakhir.
_URUT_TERAKHIR = "ORDER BY p.id DESC LIMIT 1"


def status_terakhir_sql(kolom_user: str) -> str:
    """Ekspresi SQL status pengajuan terakhir user (NULL jika belum mendaftar).

    Satu-satunya tempat aturan ini (bersama pengajuan_terakhir, lewat _URUT_TERAKHIR);
    dipakai juga poin_service (driver yang boleh ditawari) dan beranda_service
    (merchant yang listingnya tampil). kolom_user selalu nama kolom dari kode kita,
    bukan input pengguna.
    """
    return (
        f"(SELECT p.status FROM pendaftaran p WHERE p.user_id = {kolom_user} "
        f"{_URUT_TERAKHIR})"
    )


def _sekarang() -> datetime:
    return datetime.now()  # dipalsukan di test untuk menguji periode


def _awal_kuartal(tanggal: date) -> date:
    return date(tanggal.year, (tanggal.month - 1) // 3 * 3 + 1, 1)


def _label_kuartal(tanggal: date) -> str:
    return f"{tanggal.year}-Q{(tanggal.month - 1) // 3 + 1}"


def _usia(lahir: date, tanggal: date) -> int:
    return (
        tanggal.year
        - lahir.year
        - ((tanggal.month, tanggal.day) < (lahir.month, lahir.day))
    )


def _tanggal(nilai) -> date | None:
    try:
        return date.fromisoformat(nilai)
    except (TypeError, ValueError):
        return None


def _rapikan(nilai) -> str | None:
    """Buang spasi dan tanda hubung dari nomor (HP, SIM, NIB)."""
    return re.sub(r"[\s-]", "", nilai) if isinstance(nilai, str) else None


def _cocok(pola: re.Pattern, nilai) -> bool:
    return isinstance(nilai, str) and pola.fullmatch(nilai) is not None


def _terisi(nilai) -> bool:
    return isinstance(nilai, str) and nilai.strip() != ""


def _angka(nilai) -> bool:
    return isinstance(nilai, (int, float)) and not isinstance(nilai, bool)


def _bilangan_bulat(nilai) -> bool:
    return isinstance(nilai, int) and not isinstance(nilai, bool)
