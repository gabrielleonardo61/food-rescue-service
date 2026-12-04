"""Pembantu bersama untuk router."""

from fastapi import HTTPException


def jalankan(fungsi, *args, **kwargs):
    """Panggil service; ValueError jadi 400 dengan pesan yang sama."""
    try:
        return fungsi(*args, **kwargs)
    except ValueError as error:
        raise HTTPException(status_code=400, detail=str(error)) from error
