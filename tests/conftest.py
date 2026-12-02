import pytest

from services import ongkir_service


@pytest.fixture(autouse=True)
def kosongkan_cache_ongkir():
    """Jarak palsu dari satu test tidak boleh terbaca test lain dengan titik sama."""
    ongkir_service._jarak_jalan.cache_clear()
