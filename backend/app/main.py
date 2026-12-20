from contextlib import asynccontextmanager

from fastapi import Depends, FastAPI

from app.core.auth import require_token
from app.core.db import init_db
from app.routers import buy, imports, items, outfits


@asynccontextmanager
async def lifespan(_: FastAPI):
    init_db()
    yield


app = FastAPI(title="Closet", lifespan=lifespan)


@app.get("/health")
def health():
    return {"status": "ok"}


app.include_router(items.router, dependencies=[Depends(require_token)])
app.include_router(outfits.router, dependencies=[Depends(require_token)])
app.include_router(imports.router, dependencies=[Depends(require_token)])
app.include_router(buy.router, dependencies=[Depends(require_token)])
