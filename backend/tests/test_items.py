from tests.conftest import make_item


def test_auth_required(client):
    client.headers.pop("Authorization")
    assert client.get("/items").status_code == 401
    client.headers["Authorization"] = "Bearer nope"
    assert client.get("/items").status_code == 401


def test_health_open(client):
    client.headers.pop("Authorization")
    assert client.get("/health").status_code == 200


def test_create_list_filter(client):
    make_item(client)
    make_item(client, name="Jeans", category="bottom")
    assert len(client.get("/items").json()) == 2
    tops = client.get("/items", params={"category": "top"}).json()
    assert [i["name"] for i in tops] == ["White Oxford"]


def test_patch_and_image(client):
    item = make_item(client)
    r = client.patch(f"/items/{item['id']}", json={"brand": "Zara", "formality": 4})
    assert r.json()["brand"] == "Zara" and r.json()["formality"] == 4
    img = client.get(f"/items/{item['id']}/image")
    assert img.status_code == 200 and img.content[:4] == b"\x89PNG"


def test_patch_validates(client):
    item = make_item(client)
    assert client.patch(f"/items/{item['id']}", json={"formality": 9}).status_code == 422


def test_delete(client):
    item = make_item(client)
    assert client.delete(f"/items/{item['id']}").status_code == 204
    assert client.get(f"/items/{item['id']}").status_code == 404


def test_auth_disabled_when_token_empty(client):
    from app.core.config import Settings, get_settings
    from app.main import app
    app.dependency_overrides[get_settings] = lambda: Settings(api_token="")
    client.headers.pop("Authorization")
    assert client.get("/items").status_code == 200
