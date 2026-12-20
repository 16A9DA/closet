import base64
import ipaddress
import socket
from html.parser import HTMLParser
from urllib.parse import urlparse

import httpx
from pydantic import BaseModel, Field

from app.models import Category, Fit


class BBox(BaseModel):
    x: float = Field(ge=0, le=1)
    y: float = Field(ge=0, le=1)
    w: float = Field(gt=0, le=1)
    h: float = Field(gt=0, le=1)


class SuggestedFields(BaseModel):
    name: str = ""
    category: Category | None = None
    subtype: str = ""
    brand: str = ""
    product_name: str = ""
    material: str = ""
    size: str = ""
    care: str = ""
    primary_color: str = ""
    secondary_colors: list[str] = []
    pattern: str = ""
    fit: Fit | None = None
    formality: int | None = Field(None, ge=1, le=5)
    warmth: int | None = Field(None, ge=1, le=5)
    seasons: list[str] = []
    price: str = ""
    product_code: str = ""
    bbox: BBox | None = None
    image_url: str = ""


class LinkRequest(BaseModel):
    url: str


SYSTEM = (
    "Extract clothing item attributes. Fill only what is visible or stated; leave unknown fields empty. "
    "category is one of top, layer, outerwear, bottom, shoes, accessory. fit is one of baggy, relaxed, regular, slim. "
    "formality and warmth are integers 1 to 5. bbox is the garment bounding box as fractions of image width and height."
)


def merge(parts: list[SuggestedFields]) -> SuggestedFields:
    merged = SuggestedFields()
    for part in parts:
        for key, value in part.model_dump().items():
            if value in ("", [], None):
                continue
            if getattr(merged, key) in ("", [], None):
                setattr(merged, key, getattr(part, key))
    return merged


def image_block(data: bytes, media_type: str = "image/png") -> dict:
    return {"type": "image", "source": {"type": "base64", "media_type": media_type, "data": base64.b64encode(data).decode()}}


def sniff(data: bytes) -> str:
    if data[:3] == b"\xff\xd8\xff":
        return "image/jpeg"
    if data[:4] == b"RIFF":
        return "image/webp"
    return "image/png"


def extract(llm, images: list[bytes], ocr_text: str = "", hint: str = "") -> SuggestedFields:
    content: list[dict] = [{"type": "text", "text": f"{hint}\nOCR text from label:\n{ocr_text}".strip()}]
    content += [image_block(i, sniff(i)) for i in images]
    chain = llm.with_structured_output(SuggestedFields)
    return name_fallback(chain.invoke([("system", SYSTEM), ("human", content)]))


def name_fallback(f: SuggestedFields) -> SuggestedFields:
    if not f.name:
        f.name = " ".join(p for p in (f.primary_color, f.subtype or (f.category.value if f.category else "")) if p).strip().capitalize()
    return f


def extract_from_text(llm, text: str) -> SuggestedFields:
    chain = llm.with_structured_output(SuggestedFields)
    return chain.invoke([("system", SYSTEM), ("human", text)])


class OGParser(HTMLParser):
    def __init__(self):
        super().__init__()
        self.tags: dict[str, str] = {}

    def handle_starttag(self, tag, attrs):
        if tag != "meta":
            return
        d = dict(attrs)
        key = d.get("property") or d.get("name") or ""
        if key.startswith("og:") and d.get("content"):
            self.tags.setdefault(key, d["content"])


def parse_og(html: str) -> dict[str, str]:
    p = OGParser()
    p.feed(html)
    return p.tags


def public_host(url: str) -> bool:
    parsed = urlparse(url)
    if parsed.scheme not in ("http", "https") or not parsed.hostname:
        return False
    try:
        infos = socket.getaddrinfo(parsed.hostname, None)
    except socket.gaierror:
        return False
    return all(ipaddress.ip_address(i[4][0]).is_global for i in infos)


class LinkError(Exception):
    pass


def fetch_og(url: str, client: httpx.Client | None = None) -> dict[str, str]:
    if not public_host(url):
        raise LinkError("url not allowed")
    own = client is None
    client = client or httpx.Client(timeout=6, follow_redirects=False, headers={"User-Agent": "Mozilla/5.0 (compatible; ClosetBot)"})
    try:
        r = client.get(url)
        hops = 0
        while r.is_redirect and hops < 3:
            nxt = str(r.next_request.url) if r.next_request else ""
            if not public_host(nxt):
                raise LinkError("url not allowed")
            r = client.get(nxt)
            hops += 1
        if r.status_code != 200:
            raise LinkError(f"status {r.status_code}")
        tags = parse_og(r.text[:500_000])
    except httpx.HTTPError as e:
        raise LinkError(str(e))
    finally:
        if own:
            client.close()
    if not tags.get("og:title") and not tags.get("og:image"):
        raise LinkError("no open graph tags")
    return tags
