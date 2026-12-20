from app.engine.graph import LLMPick, Rerank
from tests.conftest import FakeLLM, seed
from tests.factories import wardrobe


def test_suggest_without_llm_falls_back(client, use_llm):
    use_llm(None)
    ids = seed(client, wardrobe())
    r = client.post("/outfits/suggest", json={"fixed_item_ids": [ids["White Oxford shirt"]], "count": 3})
    assert r.status_code == 200
    body = r.json()
    assert body["ai_ranked"] is False and len(body["outfits"]) == 3
    assert all(ids["White Oxford shirt"] in o["item_ids"] for o in body["outfits"])
    assert all(o["mode"] == "anchor" for o in body["outfits"])


def good_pick(ids, fixed):
    return LLMPick(item_ids=[fixed, ids["Beige chinos"], ids["White sneakers"]], title="Easy day", occasion="casual", reason="Clean and simple.")


def test_suggest_uses_llm_pick(client, use_llm):
    ids = seed(client, wardrobe())
    fixed = ids["White Oxford shirt"]
    llm = use_llm(FakeLLM([Rerank(picks=[good_pick(ids, fixed)])]))
    body = client.post("/outfits/suggest", json={"fixed_item_ids": [fixed], "count": 1}).json()
    assert body["ai_ranked"] is True and body["outfits"][0]["title"] == "Easy day"
    assert llm.calls == 1


def test_invalid_pick_retries_then_falls_back(client, use_llm):
    ids = seed(client, wardrobe())
    fixed = ids["White Oxford shirt"]
    bad = Rerank(picks=[LLMPick(item_ids=["ghost", fixed], title="x", occasion="y", reason="z")])
    llm = use_llm(FakeLLM([bad, bad]))
    body = client.post("/outfits/suggest", json={"fixed_item_ids": [fixed], "count": 2}).json()
    assert llm.calls == 2 and body["ai_ranked"] is False and len(body["outfits"]) == 2


def test_invalid_then_valid_recovers(client, use_llm):
    ids = seed(client, wardrobe())
    fixed = ids["White Oxford shirt"]
    bad = Rerank(picks=[LLMPick(item_ids=[ids["Beige chinos"], ids["White sneakers"], ids["Black tee"]], title="x", occasion="y", reason="z")])
    llm = use_llm(FakeLLM([bad, Rerank(picks=[good_pick(ids, fixed)])]))
    body = client.post("/outfits/suggest", json={"fixed_item_ids": [fixed], "count": 1}).json()
    assert llm.calls == 2 and body["ai_ranked"] is True


def test_llm_error_falls_back_unflagged_as_ai(client, use_llm):
    ids = seed(client, wardrobe())
    use_llm(FakeLLM([TimeoutError("slow")]))
    body = client.post("/outfits/suggest", json={"fixed_item_ids": [ids["Black tee"]], "count": 2}).json()
    assert body["ai_ranked"] is False and body["outfits"]


def test_suggest_cached(client, use_llm):
    ids = seed(client, wardrobe())
    fixed = ids["White Oxford shirt"]
    llm = use_llm(FakeLLM([Rerank(picks=[good_pick(ids, fixed)])]))
    payload = {"fixed_item_ids": [fixed], "count": 1}
    client.post("/outfits/suggest", json=payload)
    client.post("/outfits/suggest", json=payload)
    assert llm.calls == 1
    client.patch(f"/items/{fixed}", json={"brand": "Zara"})
    llm.responses.append(Rerank(picks=[good_pick(ids, fixed)]))
    client.post("/outfits/suggest", json=payload)
    assert llm.calls == 2


def test_suggest_unknown_and_conflicting_fixed(client, use_llm):
    use_llm(None)
    ids = seed(client, wardrobe())
    assert client.post("/outfits/suggest", json={"fixed_item_ids": ["nope"]}).status_code == 404
    two_tops = [ids["White Oxford shirt"], ids["Black tee"]]
    assert client.post("/outfits/suggest", json={"fixed_item_ids": two_tops}).status_code == 422


def test_rank_slot_endpoint(client):
    ids = seed(client, wardrobe())
    r = client.post("/outfits/rank-slot", json={"slot": "bottom", "fixed_item_ids": [ids["Black derby shoes"]]})
    assert r.status_code == 200
    order = [x["item_id"] for x in r.json()]
    assert order.index(ids["Grey pleated balloon pants"]) < order.index(ids["Black baggy jeans"])


def test_lookbook_crud(client):
    ids = seed(client, wardrobe())
    payload = {"item_ids": [ids["Black tee"], ids["Beige chinos"], ids["White sneakers"]], "mode": "builder", "title": "T"}
    saved = client.post("/outfits", json=payload).json()
    assert len(client.get("/outfits").json()) == 1
    assert client.patch(f"/outfits/{saved['id']}/favorite").json()["is_favorite"] is True
    assert client.delete(f"/outfits/{saved['id']}").status_code == 204
    assert client.get("/outfits").json() == []
    assert client.post("/outfits", json={**payload, "item_ids": ["ghost"]}).status_code == 404


def test_style_profile_roundtrip(client):
    assert client.get("/style-profile").json()["favorite_colors"] == []
    client.put("/style-profile", json={"preferred_fits": ["relaxed"], "favorite_colors": ["navy"], "occasions": ["work"]})
    assert client.get("/style-profile").json()["preferred_fits"] == ["relaxed"]


def test_deleting_item_removes_its_outfits(client):
    ids = seed(client, wardrobe())
    tee = ids["Black tee"]
    client.post("/outfits", json={"item_ids": [tee, ids["Beige chinos"], ids["White sneakers"]], "title": "T"})
    client.post("/outfits", json={"item_ids": [ids["White Oxford shirt"], ids["Beige chinos"], ids["White sneakers"]], "title": "O"})
    client.delete(f"/items/{tee}")
    assert [o["title"] for o in client.get("/outfits").json()] == ["O"]
