"""Listing surplus: merchant membuat dan melihat miliknya, customer melihat yang tersedia."""

from fastapi import APIRouter, Depends

from api import serialisasi
from api.auth import get_current_customer, get_current_merchant
from api.skema import ListingIn
from api.umum import jalankan
from services import listing_service

router = APIRouter(tags=["Listing"])


@router.post("/merchant/listing", status_code=201)
def buat_listing(data: ListingIn, user=Depends(get_current_merchant)):
    listing_id = jalankan(
        listing_service.create_listing,
        user.id,
        data.food_item_id,
        data.harga_khusus,
        data.stok,
        # waktu server memakai zona lokal tanpa offset; buang offset dari klien
        data.batas_waktu_pengambilan.replace(tzinfo=None),
    )
    return {"message": "Listing diterbitkan.", "id": listing_id}


@router.get("/merchant/listing")
def listing_saya(user=Depends(get_current_merchant)):
    return [
        serialisasi.listing(row)
        for row in listing_service.get_merchant_listings(user.id)
    ]


@router.get("/listing")
def listing_tersedia(user=Depends(get_current_customer)):
    return [
        serialisasi.listing(row) for row in listing_service.get_available_listings()
    ]
