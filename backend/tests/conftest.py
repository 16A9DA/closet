import io

import pytest
from fastapi.testclient import TestClient
from PIL import Image
from sqlalchemy.pool import StaticPool
from sqlmodel import Session, SQLModel, create_engine

from app.core.config import Settings, get_settings
from app.core.db import get_session
from app.main import app
from app.core.storage import LocalStorage, get_storage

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


class FakeStructured:
    def __init__(self, llm, schema):
        self.llm, self.schema = llm, schema

    def invoke(self, messages):
        self.llm.calls += 1
        out = self.llm.responses.pop(0) if self.llm.responses else None
        if isinstance(out, Exception):
            raise out
        return out


class FakeLLM:
    def __init__(self, responses=None):
        self.responses = list(responses or [])
        self.calls = 0

    def with_structured_output(self, schema):
        return FakeStructured(self, schema)


@pytest.fixture
def use_llm(client):
    from app.services.llm import get_llm

    def install(llm):
        app.dependency_overrides[get_llm] = lambda: llm
        return llm

    from app.services.cache import suggest_cache
    suggest_cache.data.clear()
    return install


def seed(client, items):
    import json

    ids = {}
    for it in items:
        body = {"name": it.name, "category": it.category.value, "primary_color": it.primary_color, "fit": it.fit.value,
                "formality": it.formality, "warmth": it.warmth, "subtype": it.subtype}
        r = client.post("/items", data={"data": json.dumps(body)})
        assert r.status_code == 201, r.text
        ids[it.name] = r.json()["id"]
    return ids
