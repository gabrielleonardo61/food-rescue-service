# services/recommendation_service.py
import math

from services.surplus_service import _get_daily_records_df

MINIMAL_HARI_DATA = 7
BUFFER = 0.10


def get_rekomendasi_produksi(food_item_id: int, conn=None) -> int | None:
    df = _get_daily_records_df(food_item_id, conn)
    if len(df) < MINIMAL_HARI_DATA:
        return None
    # Bulatkan .5 ke atas; round() bawaan Python membulatkan .5 ke angka genap.
    return math.floor(df["jumlah_terjual"].mean() * (1 + BUFFER) + 0.5)
