"""Reservasi dan pickup code - Role 3."""

from datetime import datetime

import streamlit as st

from database.connection import init_db
from services import listing_service, order_service
from ui_auth import require_login

STATUS = {
    "pending": "Menunggu konfirmasi",
    "dikonfirmasi": "Siap diambil",
    "selesai": "Selesai",
    "dibatalkan": "Dibatalkan",
    "kedaluwarsa": "Kedaluwarsa",
    "menunggu_customer": "Menunggu pilihan Anda",
    "ditugaskan": "Driver menuju toko",
    "diantar": "Sedang diantar",
    "gagal_terkirim": "Gagal terkirim",
}


def run_action(action, order_id: int, message: str) -> None:
    try:
        action(user.id, order_id)
        st.session_state["flash"] = message
        st.rerun()
    except ValueError as error:
        st.error(str(error))


st.set_page_config(page_title="Reservasi | FoodRescue", page_icon="🍃")
init_db()
st.title("Reservasi")
user = require_login()

if message := st.session_state.pop("flash", None):
    st.success(message)

if user.role == "customer":
    listings = {row["id"]: row for row in listing_service.get_available_listings()}
    if not listings:
        st.info("Belum ada makanan yang tersedia.")
    else:
        listing_id = st.selectbox(
            "Pilih makanan",
            list(listings),
            format_func=lambda i: (
                f"{listings[i]['nama_menu']} - {listings[i]['nama_merchant']} "
                f"(Rp{listings[i]['harga_khusus']:,}, stok {listings[i]['stok']})"
            ),
        )
        jumlah = st.number_input(
            "Jumlah",
            min_value=1,
            max_value=listings[listing_id]["stok"],
            step=1,
            key=f"jumlah_{listing_id}",
        )
        if st.button("Reservasi", type="primary"):
            try:
                order_service.create_order(user.id, listing_id, int(jumlah))
                st.session_state["flash"] = (
                    "Order dibuat. Pickup code muncul setelah merchant konfirmasi."
                )
                st.rerun()
            except ValueError as error:
                st.error(str(error))

    st.subheader("Order saya")
    st.button("Muat ulang status")
    orders = order_service.get_customer_orders(user.id)
else:
    with st.form("pickup", clear_on_submit=True):
        code = st.text_input("Masukkan pickup code customer")
        if st.form_submit_button("Verifikasi"):
            try:
                order = order_service.verify_pickup(user.id, code)
                st.success(f"Valid: {order['jumlah']} x {order['nama_menu']}")
            except ValueError as error:
                st.error(str(error))

    st.subheader("Order masuk")
    st.button("Muat ulang order")
    orders = order_service.get_merchant_orders(user.id)

if not orders:
    st.info("Belum ada order.")

for order in orders:
    deadline = datetime.fromisoformat(order["batas_waktu_pengambilan"])
    active = order["status"] in ("pending", "dikonfirmasi")
    with st.container(border=True):
        st.text(f"#{order['id']} · {order['jumlah']} x {order['nama_menu']}")
        st.write(
            f"Total Rp{order['jumlah'] * order['harga_khusus']:,} · "
            f"{STATUS.get(order['status'], order['status'])}"
        )
        st.caption(f"Ambil sebelum {deadline:%d-%m-%Y %H:%M}")

        if user.role == "merchant":
            # Kode tidak ditampilkan ke merchant: customer yang harus menunjukkan.
            st.text(f"Customer: {order['nama_customer']}")
            if order["status"] == "pending" and st.button(
                "Konfirmasi", key=f"confirm_{order['id']}"
            ):
                run_action(order_service.confirm_order, order["id"], "Dikonfirmasi.")
            if active and st.button("Tolak / batalkan", key=f"reject_{order['id']}"):
                run_action(order_service.reject_order, order["id"], "Dibatalkan.")
        else:
            st.text(f"Merchant: {order['nama_merchant']}")
            if order["status"] == "dikonfirmasi":
                st.code(order["pickup_code"])
            if active and st.button("Batalkan", key=f"cancel_{order['id']}"):
                run_action(order_service.cancel_order, order["id"], "Dibatalkan.")
