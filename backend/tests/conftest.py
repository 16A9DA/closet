import io

import pytest
from fastapi.testclient import TestClient
from PIL import Image
from sqlalchemy.pool import StaticPool
from sqlmodel import Session, SQLModel, create_engine

from app.config import Settings, get_settings
from app.db import get_session
from app.main import app
from app.storage import LocalStorage, get_storage

TOKEN = "test-token"


@pytest.fixture
def engine():
    eng = create_engine("sqlite://", connect_args={"check_same_thread": False}, poolclass=StaticPool)
    SQLModel.metadata.create_all(eng)
    return eng


@pytest.fixture
def client(engine, tmp_path):
    def session_override():
        with Session(engine) as s:
            yield s

    app.dependency_overrides[get_session] = session_override
    app.dependency_overrides[get_storage] = lambda: LocalStorage(str(tmp_path))
    app.dependency_overrides[get_settings] = lambda: Settings(api_token=TOKEN)
    c = TestClient(app)
    c.headers["Authorization"] = f"Bearer {TOKEN}"
    yield c
    app.dependency_overrides.clear()


def png_bytes() -> bytes:
    buf = io.BytesIO()
    Image.new("RGBA", (4, 4), (255, 0, 0, 255)).save(buf, "PNG")
    return buf.getvalue()


def make_item(client, **overrides):
    import json

    body = {"name": "White Oxford", "category": "top", "primary_color": "white", **overrides}
    files = {"image": ("a.png", png_bytes(), "image/png")}
    r = client.post("/items", data={"data": json.dumps(body)}, files=files)
    assert r.status_code == 201, r.text
    return r.json()
