import time

from app.engine import rules
from app.engine.scorer import Scorer
from app.models import Category as C
from app.models import Fit
from tests.factories import item, wardrobe


def by_name(items, name):
    return next(i for i in items if i.name == name)


def test_neutrals_pair_with_anything():
    black = item("Black tee", C.top, "black")
    red = item("Red pants", C.bottom, "red")
    blue = item("Blue shirt", C.top, "blue")
    assert rules.color_pair(black, red) > rules.color_pair(blue, red)


def test_accent_limit():
    one = [item("a", C.top, "red"), item("b", C.bottom, "black")]
    three = [item("a", C.top, "red"), item("b", C.bottom, "blue"), item("c", C.shoes, "green")]
    assert rules.accent_factor(one) == 1.0
    assert rules.accent_factor(three) < 0.6


def test_formality_spread():
    assert rules.formality_spread_factor([item("a", C.top, formality=2), item("b", C.bottom, formality=3)]) == 1.0
    assert rules.formality_spread_factor([item("a", C.top, formality=1), item("b", C.bottom, formality=5)]) < 0.6


def test_formal_shoes_prefer_dressy_bottoms():
    w = wardrobe()
    derby, sneakers = by_name(w, "Black derby shoes"), by_name(w, "White sneakers")
    chinos, jeans = by_name(w, "Beige chinos"), by_name(w, "Black baggy jeans")
    assert rules.shoe_bottom_pair(derby, chinos) > rules.shoe_bottom_pair(derby, jeans)
    assert rules.shoe_bottom_pair(sneakers, jeans) > rules.shoe_bottom_pair(sneakers, chinos)


def test_long_coat_prefers_formal_shoes_puffer_prefers_sneakers():
    w = wardrobe()
    derby, sneakers = by_name(w, "Black derby shoes"), by_name(w, "White sneakers")
    coat, puffer = by_name(w, "Camel long coat"), by_name(w, "Black puffer")
    assert rules.shoe_outer_pair(derby, coat) > rules.shoe_outer_pair(sneakers, coat)
    assert rules.shoe_outer_pair(sneakers, puffer) > rules.shoe_outer_pair(derby, puffer)


def test_baggy_bottom_prefers_non_baggy_top():
    balloon = item("balloon pants", C.bottom, fit=Fit.baggy)
    boxy = item("boxy tee", C.top, fit=Fit.relaxed)
    huge = item("huge tee", C.top, fit=Fit.baggy)
    assert rules.silhouette_pair(balloon, boxy) > rules.silhouette_pair(balloon, huge)


def test_puffer_with_all_oversized_penalised():
    puffer = item("puffer", C.outerwear, fit=Fit.baggy, subtype="puffer")
    top = item("tee", C.top, fit=Fit.baggy)
    jeans = item("jeans", C.bottom, fit=Fit.baggy)
    assert rules.puffer_oversize_factor([puffer, top, jeans]) < 1.0
    assert rules.puffer_oversize_factor([puffer, item("tee", C.top), jeans]) == 1.0


def test_warmth_chain():
    ok = [item("t", C.top, warmth=1), item("l", C.layer, warmth=3), item("o", C.outerwear, warmth=5)]
    bad = [item("t", C.top, warmth=4), item("l", C.layer, warmth=1), item("o", C.outerwear, warmth=1)]
    assert rules.warmth_chain_factor(ok) > rules.warmth_chain_factor(bad)


def test_generate_anchor_includes_fixed_and_required_slots():
    w = wardrobe()
    s = Scorer(w)
    oxford = by_name(w, "White Oxford shirt")
    out = s.generate([oxford.id], count=5)
    assert out
    for cand in out:
        assert oxford.id in cand.ids
        cats = {i.category for i in cand.items}
        assert {C.top, C.bottom, C.shoes} <= cats
        assert len(cand.ids) == len(set(cand.ids))


def test_generate_anchor_any_category():
    w = wardrobe()
    s = Scorer(w)
    for cat in C:
        for it in [i for i in w if i.category == cat]:
            out = s.generate([it.id], count=3)
            assert out and all(it.id in c.ids for c in out)


def test_generate_is_deterministic_and_diverse():
    w = wardrobe()
    a = Scorer(w).generate([], count=5)
    b = Scorer(w).generate([], count=5)
    assert [c.ids for c in a] == [c.ids for c in b]
    assert len({tuple(c.ids) for c in a}) == len(a)


def test_rank_slot_orders_by_match():
    w = wardrobe()
    s = Scorer(w)
    derby = by_name(w, "Black derby shoes")
    ranked = s.rank_slot(C.bottom, [derby.id])
    names = [i.name for i, _ in ranked]
    assert names.index("Grey pleated balloon pants") < names.index("Black baggy jeans")


def test_rank_slot_excludes_fixed_and_handles_empty_fixed():
    w = wardrobe()
    s = Scorer(w)
    assert len(s.rank_slot(C.top, [])) == 3
    oxford = by_name(w, "White Oxford shirt")
    ranked = s.rank_slot(C.top, [oxford.id])
    assert len(ranked) == 3


def test_missing_required_slot_returns_empty():
    w = [i for i in wardrobe() if i.category != C.shoes]
    assert Scorer(w).generate([], count=3) == []


def test_scales_to_200_items_under_200ms():
    w = []
    colors = ["black", "white", "grey", "navy", "beige", "red", "blue", "green", "olive", "brown"]
    for n in range(240):
        cat = [C.top, C.layer, C.outerwear, C.bottom, C.shoes, C.accessory][n % 6]
        w.append(item(f"item {n}", cat, colors[n % 10], formality=1 + n % 5, warmth=1 + n % 5, times_worn=n % 7))
    s = Scorer(w)
    t = time.perf_counter()
    out = s.generate([], count=15)
    elapsed = time.perf_counter() - t
    assert out and elapsed < 0.2, elapsed
