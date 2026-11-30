
"""Dashboard utama FoodRescue - Role 1."""

import streamlit as st
import pandas as pd

from database.connection import get_connection
from services.daily_record_service import (
    get_dashboard_summary,
    get_daily_chart_data,
)

# --------------------------------------------------
# KONFIGURASI HALAMAN
# --------------------------------------------------

st.set_page_config(
    page_title="Dashboard | FoodRescue",
    page_icon="🍃",
    layout="wide",
    initial_sidebar_state="expanded",
)

# --------------------------------------------------
# STYLE
# --------------------------------------------------

st.markdown("""
<style>
    .stApp {
        background-color: #F6F8FC;
    }

    [data-testid="stSidebar"] {
        background-color: #142D27;
    }

    [data-testid="stSidebar"] * {
        color: #FFFFFF;
    }

    .main-title {
        font-size: 34px;
        font-weight: 800;
        color: #173B32;
        margin-bottom: 4px;
    }

    .subtitle {
        color: #718078;
        font-size: 15px;
        margin-bottom: 28px;
    }

    .metric-card {
        background: #FFFFFF;
        padding: 22px;
        border-radius: 16px;
        border: 1px solid #E8EEE9;
        box-shadow: 0 3px 12px rgba(20, 45, 39, 0.04);
    }

    .metric-label {
        color: #718078;
        font-size: 13px;
        font-weight: 600;
    }

    .metric-value {
        color: #173B32;
        font-size: 29px;
        font-weight: 800;
        margin-top: 8px;
    }

    .section-title {
        color: #173B32;
        font-size: 21px;
        font-weight: 750;
        margin-top: 24px;
        margin-bottom: 12px;
    }

    div[data-testid="stMetric"] {
        background: #FFFFFF;
        padding: 18px;
        border-radius: 15px;
        border: 1px solid #E8EEE9;
        box-shadow: 0 3px 12px rgba(20, 45, 39, 0.04);
    }

    div[data-testid="stMetricLabel"] {
        color: #718078;
    }

    div[data-testid="stMetricValue"] {
        color: #173B32;
        font-weight: 800;
    }
</style>
""", unsafe_allow_html=True)


# --------------------------------------------------
# DATA MERCHANT
# --------------------------------------------------

def get_merchants():
    """Mengambil daftar merchant untuk mode pengembangan."""
    conn = get_connection()
    try:
        return conn.execute(
            """
            SELECT id, nama
            FROM users
            WHERE role = 'merchant'
            ORDER BY nama
            """
        ).fetchall()
    finally:
        conn.close()


# --------------------------------------------------
# SIDEBAR
# --------------------------------------------------

with st.sidebar:
    st.markdown("## 🍃 FoodRescue")
    st.caption("Merchant Management System")
    st.divider()

    st.markdown("### Navigasi")
    st.markdown("📊 Dashboard")
    st.markdown("📝 Catat Produksi")

    st.divider()
    st.caption("DEVELOPMENT MODE")
    st.caption("Login belum terintegrasi.")


# --------------------------------------------------
# PILIH MERCHANT SEMENTARA
# --------------------------------------------------

merchants = get_merchants()

st.markdown(
    '<div class="main-title">Dashboard Overview</div>',
    unsafe_allow_html=True,
)
st.markdown(
    '<div class="subtitle">'
    'Pantau performa produksi, penjualan, dan surplus makanan '
    'bisnismu dalam satu tempat.'
    '</div>',
    unsafe_allow_html=True,
)

if not merchants:
    st.warning(
        "Belum ada data merchant. Database perlu memiliki "
        "minimal satu akun merchant terlebih dahulu."
    )
    st.stop()

merchant_options = {
    merchant["nama"]: merchant["id"]
    for merchant in merchants
}

selected_name = st.selectbox(
    "Pilih merchant (sementara selama login belum tersedia)",
    options=list(merchant_options.keys()),
)

merchant_id = merchant_options[selected_name]

# --------------------------------------------------
# AMBIL DATA DASHBOARD
# --------------------------------------------------

summary = get_dashboard_summary(merchant_id)
chart_data = get_daily_chart_data(merchant_id)

total_produksi = summary["total_produksi"]
total_terjual = summary["total_terjual"]
total_surplus = summary["total_surplus"]
menu_aktif = summary["menu_aktif"]

# --------------------------------------------------
# METRIK UTAMA
# --------------------------------------------------

st.markdown("### Ringkasan Performa")

col1, col2, col3, col4 = st.columns(4)

with col1:
    st.metric(
        label="🍱 Menu Aktif",
        value=f"{menu_aktif:,}",
        help="Jumlah menu yang masih aktif."
    )

with col2:
    st.metric(
        label="🏭 Total Produksi",
        value=f"{total_produksi:,}",
        help="Akumulasi seluruh makanan yang diproduksi."
    )

with col3:
    st.metric(
        label="🛒 Total Terjual",
        value=f"{total_terjual:,}",
        help="Akumulasi makanan yang berhasil terjual."
    )

with col4:
    st.metric(
        label="♻️ Total Surplus",
        value=f"{total_surplus:,}",
        help="Makanan yang diproduksi tetapi belum terjual."
    )

# --------------------------------------------------
# GRAFIK
# --------------------------------------------------

st.markdown(
    '<div class="section-title">Analisis Produksi & Penjualan</div>',
    unsafe_allow_html=True,
)

if chart_data:
    df = pd.DataFrame([dict(row) for row in chart_data])

    df = df.rename(columns={
        "produksi": "Produksi",
        "terjual": "Terjual",
    })

    df = df.set_index("tanggal")

    st.line_chart(
        df[["Produksi", "Terjual"]],
        color=["#239B75", "#E6A23C"],
        height=350,
    )
else:
    st.info(
        "Belum ada catatan produksi. "
        "Tambahkan data melalui halaman Catat Produksi "
        "untuk melihat grafik performa."
    )

# --------------------------------------------------
# INSIGHT SINGKAT
# --------------------------------------------------

st.markdown(
    '<div class="section-title">Insight Operasional</div>',
    unsafe_allow_html=True,
)

if total_produksi > 0:
    tingkat_penjualan = (total_terjual / total_produksi) * 100
    tingkat_surplus = (total_surplus / total_produksi) * 100

    insight1, insight2 = st.columns(2)

    with insight1:
        st.info(
            f"**Tingkat penjualan: {tingkat_penjualan:.1f}%**\n\n"
            "Persentase produksi yang berhasil terjual."
        )

    with insight2:
        st.warning(
            f"**Tingkat surplus: {tingkat_surplus:.1f}%**\n\n"
            "Persentase produksi yang belum terjual."
        )
else:
    st.info(
        "Insight akan tersedia setelah merchant "
        "mulai mencatat aktivitas produksi."
    )

st.divider()
st.caption("FoodRescue • Merchant Dashboard")
