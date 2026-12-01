# services/surplus_service.py
import pandas as pd

from database.connection import get_connection


def _get_daily_records_df(food_item_id: int, conn=None) -> pd.DataFrame:
    own_conn = conn is None
    conn = conn or get_connection()
    try:
        df = pd.read_sql_query(
            "SELECT tanggal, jumlah_produksi, jumlah_terjual FROM daily_records WHERE food_item_id = ?",
            conn,
            params=(food_item_id,),
        )
    finally:
        if own_conn:
            conn.close()
    df["surplus"] = (df["jumlah_produksi"] - df["jumlah_terjual"]).clip(lower=0)
    return df


def hitung_surplus(produksi: int, terjual: int) -> int:
    return max(0, produksi - terjual)


def get_surplus_summary(food_item_id: int, conn=None) -> dict | None:
    df = _get_daily_records_df(food_item_id, conn)
    if df.empty:
        return None
    return {
        "total_surplus": int(df["surplus"].sum()),
        "rata_rata_surplus": round(df["surplus"].mean(), 1),
        "jumlah_hari_tercatat": len(df),
    }


def get_pola_surplus(food_item_id: int, conn=None) -> pd.DataFrame | None:
    df = _get_daily_records_df(food_item_id, conn)
    if df.empty:
        return None
    return df.sort_values("tanggal")[["tanggal", "surplus"]]


def get_top_surplus_menus(merchant_id: int | None = None, conn=None) -> pd.DataFrame:
    """Ranking menu berdasarkan total surplus, menurun. Filter per merchant kalau diberi.

    Menu nonaktif tetap dihitung (surplusnya tetap terjadi). Tanpa data: DataFrame kosong.
    """
    own_conn = conn is None
    conn = conn or get_connection()
    query = """
        SELECT fi.id AS food_item_id, fi.nama_menu,
               SUM(MAX(dr.jumlah_produksi - dr.jumlah_terjual, 0)) AS total_surplus
        FROM food_items fi
        JOIN daily_records dr ON dr.food_item_id = fi.id
        {where}
        GROUP BY fi.id, fi.nama_menu
        ORDER BY total_surplus DESC
    """.format(where="WHERE fi.merchant_id = ?" if merchant_id else "")
    params = (merchant_id,) if merchant_id else ()
    try:
        return pd.read_sql_query(query, conn, params=params)
    finally:
        if own_conn:
            conn.close()
