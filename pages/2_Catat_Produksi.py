
"""Catat Produksi dan Kelola Menu - FoodRescue Role 1."""

from datetime import date

import pandas as pd
import streamlit as st

from database.connection import get_connection
from services.food_item_service import (
    add_food_item,
    get_food_items,
    update_food_item,
    deactivate_food_item,
)
from services.daily_record_service import (
    add_daily_record,
    get_daily_records,
    get_dashboard_summary,
)


# ==================================================
# PAGE CONFIG
# ==================================================

st.set_page_config(
    page_title="Catat Produksi | FoodRescue",
    page_icon="🍃",
    layout="wide",
    initial_sidebar_state="expanded",
)


# ==================================================
# CUSTOM DESIGN
# ==================================================

st.markdown("""
<style>
    .stApp {
        background: #F6F8FC;
    }

    [data-testid="stSidebar"] {
        background: #142D27;
    }

    [data-testid="stSidebar"] * {
        color: white;
    }

    .page-title {
        color: #173B32;
        font-size: 33px;
        font-weight: 800;
        margin-bottom: 3px;
    }

    .page-subtitle {
        color: #718078;
        font-size: 15px;
        margin-bottom: 25px;
    }

    .section-heading {
        color: #173B32;
        font-size: 21px;
        font-weight: 750;
        margin: 12px 0;
    }

    div[data-testid="stMetric"] {
        background: white;
        padding: 18px;
        border-radius: 15px;
        border: 1px solid #E8EEE9;
        box-shadow: 0 3px 12px rgba(20,45,39,0.04);
    }

    div[data-testid="stForm"] {
        background: white;
        border: 1px solid #E8EEE9;
        border-radius: 15px;
        padding: 20px;
    }

    div[data-testid="stTabs"] button {
        font-weight: 650;
    }

    .help-text {
        color: #718078;
        font-size: 13px;
    }

    div.stButton > button[kind="primary"],
    div.stFormSubmitButton > button[kind="primary"] {
        background: #18845F;
        border: none;
        border-radius: 9px;
        font-weight: 650;
    }

    div.stButton > button[kind="primary"]:hover,
    div.stFormSubmitButton > button[kind="primary"]:hover {
        background: #116B4C;
        border: none;
    }
</style>
""", unsafe_allow_html=True)


# ==================================================
# DATA MERCHANT
# ==================================================

def get_merchants():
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


# ==================================================
# SIDEBAR
# ==================================================

with st.sidebar:
    st.markdown("## 🍃 FoodRescue")
    st.caption("Merchant Management System")
    st.divider()

    st.markdown("### Navigasi")
    st.markdown("📊 Dashboard")
    st.markdown("📝 Catat Produksi")

    st.divider()
    st.caption("ROLE 1 • RIZAL")
    st.caption("Development Mode")


# ==================================================
# HEADER
# ==================================================

st.markdown(
    '<div class="page-title">Production Management</div>',
    unsafe_allow_html=True,
)

st.markdown(
    '<div class="page-subtitle">'
    'Kelola menu, catat aktivitas produksi, dan pantau surplus '
    'makanan bisnis secara terstruktur.'
    '</div>',
    unsafe_allow_html=True,
)


# ==================================================
# MERCHANT SELECTION
# ==================================================

merchants = get_merchants()

if not merchants:
    st.warning(
        "Belum ada merchant di database. "
        "Buat merchant demo melalui langkah pengujian Dashboard terlebih dahulu."
    )
    st.stop()

merchant_options = {
    merchant["nama"]: merchant["id"]
    for merchant in merchants
}

selected_merchant = st.selectbox(
    "Merchant aktif (sementara selama login belum tersedia)",
    options=list(merchant_options.keys()),
)

merchant_id = merchant_options[selected_merchant]


# ==================================================
# SUMMARY
# ==================================================

summary = get_dashboard_summary(merchant_id)

total_produksi = summary["total_produksi"]
total_terjual = summary["total_terjual"]
total_surplus = summary["total_surplus"]
menu_aktif = summary["menu_aktif"]

st.markdown("### Ringkasan Operasional")

m1, m2, m3, m4 = st.columns(4)

m1.metric("🍱 Menu Aktif", f"{menu_aktif:,}")
m2.metric("🏭 Total Produksi", f"{total_produksi:,}")
m3.metric("🛒 Total Terjual", f"{total_terjual:,}")
m4.metric("♻️ Total Surplus", f"{total_surplus:,}")

st.divider()


# ==================================================
# TABS
# ==================================================

tab_produksi, tab_menu, tab_riwayat = st.tabs(
    [
        "📝  Catat Produksi",
        "🍱  Kelola Menu",
        "📋  Riwayat Produksi",
    ]
)


# ==================================================
# TAB 1 - PRODUCTION INPUT
# ==================================================

with tab_produksi:
    st.markdown(
        '<div class="section-heading">Input Produksi Harian</div>',
        unsafe_allow_html=True,
    )

    st.markdown(
        '<p class="help-text">'
        'Catat jumlah makanan yang diproduksi dan berhasil terjual.'
        '</p>',
        unsafe_allow_html=True,
    )

    active_items = get_food_items(merchant_id)

    if not active_items:
        st.warning(
            "Kamu belum memiliki menu aktif. "
            "Tambahkan menu terlebih dahulu di tab Kelola Menu."
        )
    else:
        item_options = {
            f'{item["nama_menu"]} — Rp {item["harga_normal"]:,}': item["id"]
            for item in active_items
        }

        with st.form("production_form", clear_on_submit=True):
            selected_item_name = st.selectbox(
                "Pilih menu makanan",
                options=list(item_options.keys()),
            )

            col1, col2 = st.columns(2)

            with col1:
                production_date = st.date_input(
                    "Tanggal produksi",
                    value=date.today(),
                    max_value=date.today(),
                )

                production_quantity = st.number_input(
                    "Jumlah diproduksi",
                    min_value=0,
                    value=0,
                    step=1,
                    help="Masukkan jumlah makanan yang diproduksi.",
                )

            with col2:
                sold_quantity = st.number_input(
                    "Jumlah terjual",
                    min_value=0,
                    value=0,
                    step=1,
                    help="Jumlah terjual tidak boleh melebihi produksi.",
                )

            estimated_surplus = production_quantity - sold_quantity

            st.info(
                f"♻️ Estimasi surplus: **{estimated_surplus:,} unit**"
                if sold_quantity <= production_quantity
                else "⚠️ Jumlah terjual melebihi jumlah produksi."
            )

            submitted = st.form_submit_button(
                "Simpan Catatan Produksi",
                type="primary",
                use_container_width=True,
            )

            if submitted:
                if production_quantity < 1:
                    st.error("Jumlah produksi minimal 1.")
                elif sold_quantity > production_quantity:
                    st.error(
                        "Jumlah terjual tidak boleh melebihi jumlah produksi."
                    )
                else:
                    try:
                        record_id = add_daily_record(
                            merchant_id,
                            item_options[selected_item_name],
                            production_date.isoformat(),
                            int(production_quantity),
                            int(sold_quantity),
                        )

                        st.success(
                            f"Catatan produksi berhasil disimpan! "
                            f"ID pencatatan: {record_id}"
                        )
                        st.rerun()

                    except ValueError as error:
                        st.error(str(error))


# ==================================================
# TAB 2 - MENU MANAGEMENT
# ==================================================

with tab_menu:
    st.markdown(
        '<div class="section-heading">Manajemen Menu</div>',
        unsafe_allow_html=True,
    )

    st.markdown(
        '<p class="help-text">'
        'Tambahkan menu baru atau kelola menu yang sudah terdaftar.'
        '</p>',
        unsafe_allow_html=True,
    )

    menu_active = get_food_items(merchant_id)
    menu_all = get_food_items(merchant_id, include_inactive=True)

    st.markdown("#### Tambahkan Menu Baru")

    with st.form("add_menu_form", clear_on_submit=True):
        new_name = st.text_input(
            "Nama menu",
            placeholder="Contoh: Nasi Ayam Bakar",
        )

        col1, col2 = st.columns(2)

        with col1:
            new_category = st.selectbox(
                "Kategori",
                [
                    "Makanan",
                    "Minuman",
                    "Snack",
                    "Dessert",
                    "Lainnya",
                ],
            )

        with col2:
            new_price = st.number_input(
                "Harga normal (Rp)",
                min_value=0,
                value=10000,
                step=1000,
            )

        add_submitted = st.form_submit_button(
            "＋ Tambahkan Menu",
            type="primary",
            use_container_width=True,
        )

        if add_submitted:
            try:
                if not new_name.strip():
                    st.error("Nama menu wajib diisi.")
                else:
                    add_food_item(
                        merchant_id,
                        new_name,
                        new_category,
                        int(new_price),
                    )
                    st.success(f"Menu '{new_name}' berhasil ditambahkan!")
                    st.rerun()

            except ValueError as error:
                st.error(str(error))

    st.divider()
    st.markdown("#### Daftar Menu")

    if menu_all:
        menu_rows = []

        for item in menu_all:
            menu_rows.append({
                "Nama Menu": item["nama_menu"],
                "Kategori": item["kategori"],
                "Harga": item["harga_normal"],
                "Status": "Aktif" if item["aktif"] else "Nonaktif",
            })

        menu_df = pd.DataFrame(menu_rows)

        st.dataframe(
            menu_df,
            use_container_width=True,
            hide_index=True,
            column_config={
                "Harga": st.column_config.NumberColumn(
                    "Harga (Rp)",
                    format="Rp %d",
                ),
            },
        )

        if menu_active:
            st.markdown("#### Edit atau Nonaktifkan Menu")

            active_options = {
                item["nama_menu"]: item
                for item in menu_active
            }

            selected_menu_name = st.selectbox(
                "Pilih menu yang ingin dikelola",
                options=list(active_options.keys()),
                key="manage_menu_select",
            )

            selected_menu = active_options[selected_menu_name]

            with st.form("edit_menu_form"):
                edit_name = st.text_input(
                    "Nama menu",
                    value=selected_menu["nama_menu"],
                )

                col1, col2 = st.columns(2)

                with col1:
                    categories = [
                        "Makanan",
                        "Minuman",
                        "Snack",
                        "Dessert",
                        "Lainnya",
                    ]

                    current_category = selected_menu["kategori"]
                    if current_category not in categories:
                        categories.append(current_category)

                    edit_category = st.selectbox(
                        "Kategori",
                        categories,
                        index=categories.index(current_category),
                    )

                with col2:
                    edit_price = st.number_input(
                        "Harga normal (Rp)",
                        min_value=0,
                        value=int(selected_menu["harga_normal"]),
                        step=1000,
                    )

                edit_submitted = st.form_submit_button(
                    "Simpan Perubahan",
                    type="primary",
                    use_container_width=True,
                )

                if edit_submitted:
                    try:
                        if not edit_name.strip():
                            st.error("Nama menu wajib diisi.")
                        else:
                            success = update_food_item(
                                selected_menu["id"],
                                merchant_id,
                                edit_name,
                                edit_category,
                                int(edit_price),
                                selected_menu["foto_url"],
                            )

                            if success:
                                st.success("Menu berhasil diperbarui!")
                                st.rerun()
                            else:
                                st.error("Menu gagal diperbarui.")

                    except ValueError as error:
                        st.error(str(error))

            if st.button(
                "Nonaktifkan Menu Terpilih",
                type="secondary",
                use_container_width=True,
            ):
                success = deactivate_food_item(
                    selected_menu["id"],
                    merchant_id,
                )

                if success:
                    st.success(
                        f"Menu '{selected_menu_name}' berhasil dinonaktifkan."
                    )
                    st.rerun()
                else:
                    st.error("Menu gagal dinonaktifkan.")

        inactive_count = len(menu_all) - len(menu_active)

        if inactive_count:
            st.caption(
                f"{inactive_count} menu nonaktif tetap tersimpan "
                "sebagai arsip."
            )

    else:
        st.info("Belum ada menu. Tambahkan menu pertamamu di atas.")


# ==================================================
# TAB 3 - PRODUCTION HISTORY
# ==================================================

with tab_riwayat:
    st.markdown(
        '<div class="section-heading">Riwayat Produksi</div>',
        unsafe_allow_html=True,
    )

    st.markdown(
        '<p class="help-text">'
        'Pantau seluruh aktivitas produksi dan surplus makanan.'
        '</p>',
        unsafe_allow_html=True,
    )

    records = get_daily_records(merchant_id, limit=500)

    if records:
        history_df = pd.DataFrame([
            {
                "Tanggal": record["tanggal"],
                "Menu": record["nama_menu"],
                "Produksi": record["jumlah_produksi"],
                "Terjual": record["jumlah_terjual"],
                "Surplus": record["surplus"],
            }
            for record in records
        ])

        search_menu = st.text_input(
            "Cari nama menu",
            placeholder="Ketik nama menu...",
        )

        if search_menu:
            history_df = history_df[
                history_df["Menu"].str.contains(
                    search_menu,
                    case=False,
                    na=False,
                )
            ]

        st.dataframe(
            history_df,
            use_container_width=True,
            hide_index=True,
            column_config={
                "Produksi": st.column_config.NumberColumn(format="%d unit"),
                "Terjual": st.column_config.NumberColumn(format="%d unit"),
                "Surplus": st.column_config.NumberColumn(format="%d unit"),
            },
        )

        st.download_button(
            "⬇️ Unduh Riwayat CSV",
            data=history_df.to_csv(index=False).encode("utf-8-sig"),
            file_name="riwayat_produksi_foodrescue.csv",
            mime="text/csv",
            use_container_width=True,
        )

        if not history_df.empty:
            st.caption(
                f"Menampilkan {len(history_df)} catatan "
                "dari maksimal 500 catatan terbaru."
            )
        else:
            st.info("Tidak ditemukan catatan dengan nama menu tersebut.")

    else:
        st.info(
            "Belum ada riwayat produksi. "
            "Mulai dengan mencatat produksi pada tab pertama."
        )


# ==================================================
# FOOTER
# ==================================================

st.divider()
st.caption("FoodRescue • Production & Menu Management • Role 1")
