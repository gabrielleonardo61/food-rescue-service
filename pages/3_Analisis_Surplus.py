"""Analisis Surplus & Rekomendasi Produksi - Peran 2."""

from contextlib import closing

import streamlit as st

from database.connection import get_connection
from services.recommendation_service import MINIMAL_HARI_DATA, get_rekomendasi_produksi
from services.surplus_service import (
    get_pola_surplus,
    get_surplus_summary,
    get_top_surplus_menus,
)
from ui_auth import require_login

st.set_page_config(page_title="Analisis Surplus | FoodRescue", page_icon="🍃")
st.title("Analisis Surplus")
user = require_login()

if user.role != "merchant":
    st.warning("Halaman ini khusus merchant.")
    st.stop()

st.subheader("Menu dengan surplus terbanyak")
ranking = get_top_surplus_menus(user.id)
if ranking.empty:
    st.info("Belum ada catatan produksi. Isi dulu di halaman Catat Produksi.")
    st.stop()
st.bar_chart(
    ranking, x="nama_menu", y="total_surplus", x_label="", y_label="Total surplus"
)

# Pilihan diambil dari ranking: hanya menu yang punya catatan, urut surplus terbesar.
items = dict(zip(ranking["food_item_id"], ranking["nama_menu"]))

st.subheader("Detail per menu")
food_item_id = int(st.selectbox("Menu", list(items), format_func=items.get))
with closing(get_connection()) as conn:  # satu koneksi untuk ketiga bacaan detail
    summary = get_surplus_summary(food_item_id, conn)
    pola = get_pola_surplus(food_item_id, conn)
    rekomendasi = get_rekomendasi_produksi(food_item_id, conn)

col1, col2, col3 = st.columns(3)
col1.metric("Total surplus", summary["total_surplus"])
col2.metric("Rata-rata surplus / hari", summary["rata_rata_surplus"])
col3.metric("Hari tercatat", summary["jumlah_hari_tercatat"])

st.line_chart(pola, x="tanggal", y="surplus", x_label="")

if rekomendasi is None:
    st.info(
        f"Rekomendasi produksi muncul setelah minimal {MINIMAL_HARI_DATA} hari "
        f"tercatat (saat ini {summary['jumlah_hari_tercatat']} hari)."
    )
else:
    st.success(
        f"Rekomendasi produksi: **{rekomendasi} porsi/hari** "
        "(rata-rata penjualan + 10%)."
    )
