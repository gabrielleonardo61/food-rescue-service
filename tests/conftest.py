import pytest

from services import ongkir_service, order_service, poin_service


@pytest.fixture(autouse=True)
def kosongkan_memori_proses():
    """Jarak palsu, hitungan lihat ongkir, hitungan tekan Online/Offline, dan order yang
    kedatangan driver-nya sudah dikabarkan dari satu test tidak boleh terbaca test
    lain (id user dan order yang sama dipakai di banyak test)."""
    ongkir_service._jarak_jalan.cache_clear()
    ongkir_service._lihat_ongkir.clear()
    poin_service._ganti_status.clear()
    poin_service._terkunci_sampai.clear()
    order_service._tiba_dikabarkan.clear()
