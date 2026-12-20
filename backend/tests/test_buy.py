from app.engine import buy
from app.models import Category as C
from app.models import Fit
from tests.conftest import seed
from tests.factories import item, wardrobe


def cand(name, cat, color, subtype, formality=3, fit=Fit.regular):
    return item(name, cat, color, fit, formality, 2, subtype)


def test_duplicate_detected():
    w = wardrobe()
    assert buy.is_duplicate(w[13], cand("Another white sneakers", C.shoes, "white", "sneakers", 2))
    assert not buy.is_duplicate(w[13], cand("White loafers", C.shoes, "white", "loafers", 4))
    assert not buy.is_duplicate(w[13], cand("Black sneakers", C.shoes, "black", "sneakers", 2))


def test_duplicate_is_skip():
    w = wardrobe()
    r = buy.evaluate(w, cand("White sneakers 2", C.shoes, "white", "sneakers", 2))
    assert r["verdict"] == "skip" and r["duplicates"]


def test_useful_item_unlocks_outfits():
    w = wardrobe()
    r = buy.evaluate(w, cand("Navy chinos", C.bottom, "navy", "chinos", 3))
    assert r["unlocked"] > 0 and r["verdict"] in ("buy", "maybe")
    assert all(len(set(e)) == len(e) for e in r["examples"])


def test_clashing_item_unlocks_nothing():
    w = wardrobe()
    r = buy.evaluate(w, cand("Neon suit", C.bottom, "red", "trousers", 5))
    assert r["unlocked"] <= buy.evaluate(w, cand("Navy chinos", C.bottom, "navy", "chinos", 3))["unlocked"]


def test_empty_wardrobe_is_safe():
    r = buy.evaluate([], cand("Tee", C.top, "white", "t-shirt", 2))
    assert r["unlocked"] == 0 and r["verdict"] == "maybe"


def test_accessory_and_layer_candidates_count():
    w = wardrobe()
    assert buy.count_unlocked(w, cand("Cream sweater", C.layer, "cream", "sweater", 3))[0] > 0


def test_ideas_exclude_owned_duplicates():
    w = wardrobe()
    out = buy.ideas(w)
    assert all(not r["duplicates"] for r in out["buy"])
    assert "White sneakers" not in {r["name"] for r in out["buy"]}
    assert out["buy"] == sorted(out["buy"], key=lambda r: -r["unlocked"])


def test_buy_endpoints(client):
    seed(client, wardrobe())
    body = {"name": "White sneakers", "category": "shoes", "primary_color": "white", "subtype": "sneakers", "formality": 2}
    assert client.post("/buy/evaluate", json=body).json()["verdict"] == "skip"
    ideas = client.get("/buy/ideas").json()
    assert set(ideas) == {"buy", "skip"}
