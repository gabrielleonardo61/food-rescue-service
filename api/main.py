
"""Entry point FastAPI FoodRescue."""

from fastapi import FastAPI

from database.connection import init_db
from api.routes import router as auth_router
from api.role1 import router as role1_router

init_db()

app = FastAPI(
    title="FoodRescue API",
    description="Backend API aplikasi FoodRescue.",
    version="1.0.0",
)

app.include_router(auth_router)
app.include_router(role1_router)


@app.get("/")
def root():
    return {"message": "FoodRescue API berjalan."}
