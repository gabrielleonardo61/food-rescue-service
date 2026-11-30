"""Rescue Listing - Role 3."""

from datetime import datetime, timedelta

import streamlit as st

from database.connection import init_db
from services import listing_service
from services.food_item_service import get_food_items
from ui_auth import require_login

st.set_page_config(page_title="Rescue Listing | FoodRescue", page_icon="🍃")
init_db()
st.title("Rescue Listing")
user = require_login()

if message := st.session_state.pop("flash", None):
    st.success(message)

if user.role == "merchant":
    items = {item["id"]: item for item in get_food_items(user.id)}
    if not items:
        st.warning("Tambahkan menu aktif dulu di halaman Catat Produksi.")
    else:
        default_deadline = datetime.now() + timedelta(hours=3)
        # Nilai awal disimpan agar tidak berubah setiap halaman dimuat ulang.
        st.session_state.setdefault("deadline_date", default_deadline.date())
        st.session_state.setdefault(
            "deadline_time", default_deadline.time().replace(second=0, microsecond=0)
        )
        with st.form("new_listing"):
            st.subheader("Tambah listing")
            food_item_id = st.selectbox(
                "Menu",
                list(items),
                format_func=lambda i: (
                    f"{items[i]['nama_menu']} (Rp{items[i]['harga_normal'] or 0:,})"
                ),
            )
            harga = st.number_input("Harga khusus (Rp)", min_value=0, step=1000)
            stok = st.number_input("Stok", min_value=1, step=1)
            tanggal = st.date_input("Tanggal batas pengambilan", key="deadline_date")
            jam = st.time_input("Jam batas pengambilan", key="deadline_time")
            if st.form_submit_button("Terbitkan"):
                try:
                    listing_service.create_listing(
                        user.id,
                        food_item_id,
                        int(harga),
                        int(stok),
                        datetime.combine(tanggal, jam),
                    )
                    st.session_state["flash"] = "Listing diterbitkan."
                    st.rerun()
                except ValueError as error:
                    st.error(str(error))

    st.subheader("Listing saya")
    listings = listing_service.get_merchant_listings(user.id)
else:
    st.subheader("Makanan tersedia")
    listings = listing_service.get_available_listings()

if not listings:
    st.info("Belum ada listing.")

for listing in listings:
    deadline = datetime.fromisoformat(listing["batas_waktu_pengambilan"])
    with st.container(border=True):
        st.text(f"{listing['nama_menu']} - {listing['nama_merchant']}")
        st.write(
            f"Harga: Rp{listing['harga_khusus']:,} "
            f"(normal Rp{listing['harga_normal'] or 0:,})"
        )
        st.write(f"Stok: {listing['stok']} · Ambil sebelum {deadline:%d-%m-%Y %H:%M}")
        if user.role == "merchant":
            st.caption(f"Status: {listing['status']}")
        else:
            st.caption("Pesan di halaman Reservasi.")
