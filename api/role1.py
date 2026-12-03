
"""Endpoint menu dan produksi untuk merchant (Peran 1)."""

from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel, Field

from services.food_item_service import (
    add_food_item,
    deactivate_food_item,
    get_food_items,
    update_food_item,
)
from services.daily_record_service import (
    add_daily_record,
    get_daily_records,
    get_dashboard_summary,
    get_daily_chart_data,
)

from api.routes import get_current_merchant

router = APIRouter(prefix="/merchant", tags=["Merchant - Peran 1"])


class MenuInput(BaseModel):
    nama_menu: str
    kategori: str = ""
    harga_normal: int = Field(default=0, ge=0)
    foto_url: str | None = None
    berat_gram: int | None = Field(default=None, gt=0)


class DailyRecordInput(BaseModel):
    food_item_id: int
    tanggal: str
    jumlah_produksi: int = Field(ge=0)
    jumlah_terjual: int = Field(ge=0)


def row_to_dict(row):
    return dict(row) if row is not None else None


def handle_value_error(function, *args, **kwargs):
    try:
        return function(*args, **kwargs)
    except ValueError as error:
        raise HTTPException(status_code=400, detail=str(error)) from error


@router.get("/menu")
def list_menu(user=Depends(get_current_merchant)):
    return [dict(item) for item in get_food_items(user.id, include_inactive=True)]


@router.post("/menu", status_code=201)
def create_menu(data: MenuInput, user=Depends(get_current_merchant)):
    menu_id = handle_value_error(
        add_food_item,
        user.id,
        data.nama_menu,
        data.kategori,
        data.harga_normal,
        data.foto_url,
        data.berat_gram,
    )
    return {"message": "Menu berhasil ditambahkan.", "id": menu_id}


@router.put("/menu/{menu_id}")
def edit_menu(menu_id: int, data: MenuInput, user=Depends(get_current_merchant)):
    # berat_gram yang tidak dikirim membiarkan berat lama; null mengosongkannya.
    berat = {}
    if "berat_gram" in data.model_fields_set:
        berat["berat_gram"] = data.berat_gram
    updated = handle_value_error(
        update_food_item,
        menu_id,
        user.id,
        data.nama_menu,
        data.kategori,
        data.harga_normal,
        data.foto_url,
        **berat,
    )
    if not updated:
        raise HTTPException(status_code=404, detail="Menu tidak ditemukan.")
    return {"message": "Menu berhasil diperbarui."}


@router.delete("/menu/{menu_id}")
def delete_menu(menu_id: int, user=Depends(get_current_merchant)):
    deleted = deactivate_food_item(menu_id, user.id)
    if not deleted:
        raise HTTPException(status_code=404, detail="Menu tidak ditemukan.")
    return {"message": "Menu berhasil dinonaktifkan."}


@router.post("/produksi", status_code=201)
def create_daily_record(
    data: DailyRecordInput,
    user=Depends(get_current_merchant),
):
    record_id = handle_value_error(
        add_daily_record,
        user.id,
        data.food_item_id,
        data.tanggal,
        data.jumlah_produksi,
        data.jumlah_terjual,
    )
    return {"message": "Catatan produksi berhasil disimpan.", "id": record_id}


@router.get("/produksi")
def list_daily_records(
    limit: int = 100,
    user=Depends(get_current_merchant),
):
    records = handle_value_error(get_daily_records, user.id, limit)
    return [dict(record) for record in records]


@router.get("/dashboard")
def merchant_dashboard(user=Depends(get_current_merchant)):
    summary = get_dashboard_summary(user.id)
    chart = get_daily_chart_data(user.id)

    return {
        "summary": row_to_dict(summary),
        "chart": [dict(item) for item in chart],
    }
