"""Entry point FoodRescue. Jalankan: streamlit run app.py"""

import streamlit as st

from database.connection import init_db
from ui_auth import require_login

st.set_page_config(page_title="FoodRescue", page_icon="🍃", layout="wide")
init_db()

st.title("🍃 FoodRescue")
user = require_login()
st.success(f"Halo, {user.nama}! Pilih halaman di sidebar.")
