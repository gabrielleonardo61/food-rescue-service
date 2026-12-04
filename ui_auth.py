"""Form login bersama untuk halaman Streamlit."""

import streamlit as st

from models.user import User
from services import auth_service

LABELS = {"merchant": "Merchant", "customer": "Customer", "driver": "Driver"}


def require_login() -> User:
    """Tampilkan form login/daftar. Halaman berhenti sampai user login."""
    user = st.session_state.get("user")
    if user:
        st.sidebar.text(f"Login: {user.nama} ({LABELS[user.role]})")
        if st.sidebar.button("Logout"):
            del st.session_state["user"]
            st.rerun()
        return user

    tab_login, tab_register = st.tabs(["Login", "Daftar"])
    with tab_login, st.form("login"):
        email = st.text_input("Email")
        password = st.text_input("Password", type="password")
        if st.form_submit_button("Masuk"):
            found = auth_service.login(email, password)
            if found:
                st.session_state["user"] = found
                st.rerun()
            st.error("Email atau password salah.")

    with tab_register, st.form("register"):
        nama = st.text_input("Nama")
        email = st.text_input("Email", key="register_email")
        password = st.text_input(
            "Password (min. 8 karakter)", type="password", key="register_password"
        )
        role = st.selectbox(
            "Daftar sebagai", auth_service.ROLES, format_func=LABELS.get
        )
        if st.form_submit_button("Daftar"):
            try:
                st.session_state["user"] = auth_service.register(
                    nama, email, password, role
                )
                st.rerun()
            except ValueError as error:
                st.error(str(error))
    st.stop()
