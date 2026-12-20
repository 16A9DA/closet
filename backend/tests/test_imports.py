import httpx
import pytest

from app.services import analyze
from app.services.analyze import BBox, SuggestedFields
from tests.conftest import FakeLLM, png_bytes


def files(n=1):
    return [("images", (f"{i}.png", png_bytes(), "image/png")) for i in range(n)]


def test_analyze_needs_llm(client, use_llm):
    use_llm(None)
    assert client.post("/items/analyze", files=files()).status_code == 503


def test_analyze_needs_input(client, use_llm):
    use_llm(FakeLLM())
    assert client.post("/items/analyze").status_code == 422


def test_analyze_returns_fields(client, use_llm):
    use_llm(FakeLLM([SuggestedFields(name="Zara tee", brand="Zara", material="100% cotton", category="top", size="M")]))
    r = client.post("/items/analyze", files=files(2), data={"ocr_text": "ZARA 100% COTTON M"})
    assert r.status_code == 200 and r.json()["brand"] == "Zara" and r.json()["material"] == "100% cotton"


def test_analyze_llm_failure_is_502(client, use_llm):
    use_llm(FakeLLM([RuntimeError("boom")]))
    assert client.post("/items/analyze", files=files()).status_code == 502


def test_screenshot_returns_bbox_and_price(client, use_llm):
    fields = SuggestedFields(name="Wool coat", price="$129", bbox=BBox(x=0.1, y=0.2, w=0.5, h=0.6))
    use_llm(FakeLLM([fields]))
    r = client.post("/import/screenshot", files={"image": ("s.png", png_bytes(), "image/png")})
    assert r.json()["price"] == "$129" and r.json()["bbox"]["w"] == 0.5


def test_merge_fills_gaps_without_overwriting():
    a = SuggestedFields(name="Tee", primary_color="white")
    b = SuggestedFields(name="Other", brand="Zara", material="cotton", primary_color="black")
    m = analyze.merge([a, b])
    assert (m.name, m.primary_color, m.brand, m.material) == ("Tee", "white", "Zara", "cotton")


def test_parse_og():
    html = '<head><meta property="og:title" content="Linen shirt"><meta property="og:image" content="http://x/i.jpg"></head>'
    assert analyze.parse_og(html) == {"og:title": "Linen shirt", "og:image": "http://x/i.jpg"}


@pytest.mark.parametrize("url", ["http://localhost/x", "http://127.0.0.1/a", "http://192.168.1.2/", "ftp://example.com/", "file:///etc/passwd"])
def test_private_urls_blocked(url):
    assert analyze.public_host(url) is False


def test_link_blocked_asks_for_screenshot(client, use_llm):
    use_llm(None)
    r = client.post("/import/link", json={"url": "http://127.0.0.1:9/x"})
    assert r.status_code == 422 and r.json()["detail"]["code"] == "need_screenshot"


def test_link_success(client, use_llm, monkeypatch):
    use_llm(FakeLLM([SuggestedFields(name="Linen shirt", brand="Zara", category="top")]))
    monkeypatch.setattr(analyze, "fetch_og", lambda url, client=None: {"og:title": "Linen shirt", "og:image": "http://x/i.jpg"})
    r = client.post("/import/link", json={"url": "https://zara.com/p"})
    assert r.json()["brand"] == "Zara" and r.json()["image_url"] == "http://x/i.jpg"


def test_link_without_llm_uses_title(client, use_llm, monkeypatch):
    use_llm(None)
    monkeypatch.setattr(analyze, "fetch_og", lambda url, client=None: {"og:title": "Linen shirt"})
    assert client.post("/import/link", json={"url": "https://zara.com/p"}).json()["name"] == "Linen shirt"


def test_fetch_og_handles_http_error(monkeypatch):
    monkeypatch.setattr(analyze, "public_host", lambda u: True)
    transport = httpx.MockTransport(lambda req: httpx.Response(403))
    with pytest.raises(analyze.LinkError):
        analyze.fetch_og("https://x.com", httpx.Client(transport=transport))


def test_name_fallback(client, use_llm):
    use_llm(FakeLLM([SuggestedFields(primary_color="camel", subtype="overcoat")]))
    assert client.post("/items/analyze", files=files()).json()["name"] == "Camel overcoat"
