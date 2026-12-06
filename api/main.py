"""Entry point FastAPI FoodRescue.

Jalankan dengan satu worker (penjadwal dan kunci pembagian tawaran hidup di memori
proses):  uvicorn api.main:app --workers 1
"""

import asyncio
import logging
from contextlib import asynccontextmanager

from fastapi import FastAPI

from api import auth, listing, pengguna, pesanan, role1, role2
from database.connection import init_db
from services import notifikasi_service, order_service, poin_service

_log = logging.getLogger(__name__)
JEDA_PENJADWAL_DETIK = 5


async def penjadwal():
    """Pembagian tawaran, batal otomatis, dan sanksi telat, setiap 5 detik."""
    while True:
        try:
            await asyncio.to_thread(poin_service.bagikan_tawaran)
        except Exception:  # noqa: BLE001
            logging.exception("Penjadwal tawaran gagal")
        await asyncio.sleep(JEDA_PENJADWAL_DETIK)


@asynccontextmanager
async def lifespan(app: FastAPI):
    init_db()
    poin_service.atur_pengirim_push(notifikasi_service.kirim_fcm)
    order_service.atur_pengirim_push(notifikasi_service.kirim_fcm)
    tugas = asyncio.create_task(penjadwal())
    try:
        yield
    finally:
        tugas.cancel()
        poin_service.atur_pengirim_push(None)
        order_service.atur_pengirim_push(None)


app = FastAPI(
    title="FoodRescue API",
    description="Backend API aplikasi FoodRescue.",
    version="1.0.0",
    lifespan=lifespan,
)

for modul in (auth, pengguna, listing, pesanan, role1, role2):
    app.include_router(modul.router)


@app.get("/")
def root():
    return {"message": "FoodRescue API berjalan."}
