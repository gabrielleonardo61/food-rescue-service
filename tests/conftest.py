import pytest

from services import ongkir_service, poin_service


@pytest.fixture(autouse=True)
def kosongkan_memori_proses():
    """Jarak palsu, hitungan lihat ongkir, dan hitungan tekan Online/Offline dari satu
    test tidak boleh terbaca test lain (id user yang sama dipakai di banyak test)."""
    ongkir_service._jarak_jalan.cache_clear()
    ongkir_service._lihat_ongkir.clear()
    poin_service._ganti_status.clear()
    poin_service._terkunci_sampai.clear()
