"""Nama lama yang masih diimpor kode lain; pakai api.auth untuk kode baru."""

from api.auth import (  # noqa: F401
    get_current_customer,
    get_current_driver,
    get_current_merchant,
    get_current_user,
    router,
)
