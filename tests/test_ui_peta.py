import shutil
import subprocess
from pathlib import Path
from types import SimpleNamespace

import pytest
from streamlit.testing.v1 import AppTest

import ui_peta
from services import lokasi_service

LOKASI = {"lat": -6.2, "lng": 106.8}
TAWARAN = {
    "id": 1,
    "order_id": 1,
    "sisa_detik": 25,
    "batas_detik": 30,
    "nama_menu": "Nasi Padang",
    "kategori": "makanan berat",
    "jumlah": 2,
    "berat_total_gram": 800,
    "nama_merchant": "Warung",
    "alamat_merchant": "Jl. A",
    "alamat_antar": "Jl. B",
    "pendapatan": 4500,
    "jarak_meter": 4600,
    "durasi_detik": 1020,
    "legs": [],
    "titik": {"driver": LOKASI, "merchant": LOKASI, "customer": LOKASI},
}


@pytest.fixture
def komponen_palsu(monkeypatch):
    """Ganti komponen Streamlit; daftar ini mencatat argumen setiap pemanggilan."""
    panggilan = []
    hasil = SimpleNamespace(lokasi=LOKASI, posisi=None, aksi="terima")
    monkeypatch.setattr(
        ui_peta, "_komponen", lambda **kw: panggilan.append(kw) or hasil
    )
    return panggilan


def test_ketiga_komponen_tampil_tanpa_error_di_streamlit(monkeypatch):
    monkeypatch.delenv("GOOGLE_MAPS_BROWSER_KEY", raising=False)
    skrip = f"""
import streamlit as st
import ui_peta
st.text(f"lokasi={{ui_peta.pilih_lokasi(key='pilih', lokasi_awal={LOKASI!r})}}")
ui_peta.peta_driver(99, None, key="driver")
st.text(f"aksi={{ui_peta.kartu_tawaran({TAWARAN!r}, key='tawaran_1')}}")
"""
    at = AppTest.from_string(skrip, default_timeout=30).run()
    assert not at.exception
    assert [t.value for t in at.text] == [f"lokasi={LOKASI}", "aksi=None"]


def test_kunci_server_tidak_pernah_dikirim_ke_browser(monkeypatch, komponen_palsu):
    monkeypatch.setenv("GOOGLE_MAPS_API_KEY", "kunci-server")
    monkeypatch.delenv("GOOGLE_MAPS_BROWSER_KEY", raising=False)
    ui_peta.pilih_lokasi(key="pilih")
    assert komponen_palsu[0]["data"]["kunci"] is None

    monkeypatch.setenv("GOOGLE_MAPS_BROWSER_KEY", "kunci-browser")
    ui_peta.pilih_lokasi(key="pilih")
    assert komponen_palsu[1]["data"]["kunci"] == "kunci-browser"


def test_data_dan_hasil_setiap_komponen(monkeypatch, komponen_palsu):
    monkeypatch.setenv("GOOGLE_MAPS_BROWSER_KEY", "kunci-browser")

    assert ui_peta.pilih_lokasi(key="pilih", lokasi_awal=LOKASI) == LOKASI
    assert ui_peta.kartu_tawaran(TAWARAN, key="tawaran_1") == "terima"
    assert ui_peta.peta_driver(7, None, key="peta") is None

    pilih, tawaran, driver = komponen_palsu
    assert pilih["data"] == {
        "mode": "pilih",
        "kunci": "kunci-browser",
        "lokasi": LOKASI,
    }
    assert pilih["default"] == {"lokasi": LOKASI}
    assert tawaran["data"]["mode"] == "tawaran" and tawaran["key"] == "tawaran_1"
    assert driver["data"] == {"mode": "driver", "kunci": "kunci-browser", "rute": None}


def test_posisi_gps_driver_disimpan_lewat_callback(monkeypatch, komponen_palsu):
    disimpan = []
    monkeypatch.setattr(
        lokasi_service, "simpan_lokasi", lambda *args: disimpan.append(args)
    )
    ui_peta.peta_driver(7, None, key="peta")
    callback = komponen_palsu[0]["on_posisi_change"]

    state = {"peta": SimpleNamespace(posisi={"lat": -6.19, "lng": 106.82, "t": 1})}
    monkeypatch.setattr(ui_peta.st, "session_state", state)
    callback()
    state["peta"].posisi = None  # GPS belum dapat posisi: tidak ada yang disimpan
    callback()

    assert disimpan == [(7, -6.19, 106.82)]


@pytest.mark.skipif(shutil.which("node") is None, reason="Node.js tidak terpasang")
def test_sintaks_peta_js_valid(tmp_path):
    salinan = tmp_path / "peta.mjs"  # .mjs: dicek sebagai ES module
    salinan.write_text(
        (Path(ui_peta.__file__).parent / "ui_peta_frontend" / "peta.js").read_text(
            encoding="utf-8"
        ),
        encoding="utf-8",
    )
    hasil = subprocess.run(
        ["node", "--check", str(salinan)], capture_output=True, text=True, check=False
    )
    assert hasil.returncode == 0, hasil.stderr
