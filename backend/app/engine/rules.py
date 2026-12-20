from app.engine.colors import family, is_neutral
from app.models import Category, Fit

FORMAL_SHOES = ("derby", "loafer", "oxford shoe", "brogue", "dress shoe", "monk")
CASUAL_SHOES = ("sneaker", "trainer", "runner", "canvas")
BOOTS = ("boot", "chelsea")
DRESSY_BOTTOMS = ("chino", "pleat", "balloon", "trouser", "slack", "tailored", "dress pant")
CASUAL_BOTTOMS = ("jean", "denim", "jogger", "cargo", "short", "sweatpant")
LONG_COAT = ("long coat", "overcoat", "trench", "topcoat")
CASUAL_OUTER = ("puffer", "parka", "hoodie", "bomber", "windbreaker", "fleece")
QUARTER_ZIP = ("quarter", "half-zip", "half zip")


def text(item) -> str:
    return f"{item.subtype} {item.name}".lower()


def has(item, words) -> bool:
    t = text(item)
    return any(w in t for w in words)


def shoe_kind(item) -> str:
    if has(item, FORMAL_SHOES):
        return "formal"
    if has(item, BOOTS):
        return "boot"
    return "casual"


def bottom_kind(item) -> str:
    if has(item, CASUAL_BOTTOMS):
        return "casual"
    if has(item, DRESSY_BOTTOMS):
        return "dressy"
    return "neutral"


def color_pair(a, b) -> float:
    na, nb = is_neutral(a.primary_color), is_neutral(b.primary_color)
    if na and nb:
        return 1.0
    if na or nb:
        return 0.9
    return 0.75 if family(a.primary_color) == family(b.primary_color) else 0.35


def formality_pair(a, b) -> float:
    diff = abs(a.formality - b.formality)
    if diff <= 1:
        return 1.0
    if diff == 2 and 3 in (a.formality, b.formality):
        return 0.7
    return 0.5 if diff == 2 else 0.1


def shoe_bottom_pair(shoes, bottom) -> float:
    kind, bk = shoe_kind(shoes), bottom_kind(bottom)
    if abs(shoes.formality - bottom.formality) > 1:
        base = 0.4
    else:
        base = 1.0
    if kind == "formal":
        table = {"dressy": 1.0, "neutral": 0.8, "casual": 0.35}
    elif kind == "casual":
        table = {"casual": 1.0, "neutral": 0.85, "dressy": 0.55}
    else:
        table = {"casual": 0.9, "neutral": 0.9, "dressy": 0.85}
    return base * table[bk]


def shoe_outer_pair(shoes, outer) -> float:
    kind = shoe_kind(shoes)
    if has(outer, LONG_COAT):
        return {"formal": 1.0, "boot": 0.9, "casual": 0.45}[kind]
    if has(outer, CASUAL_OUTER):
        return {"casual": 1.0, "boot": 0.9, "formal": 0.4}[kind]
    return 0.85


def shoe_layer_pair(shoes, layer) -> float:
    kind = shoe_kind(shoes)
    if has(layer, QUARTER_ZIP):
        return {"casual": 1.0, "boot": 0.9, "formal": 0.6}[kind]
    return 0.85


def silhouette_pair(bottom, top) -> float:
    wide_bottom = bottom.fit == Fit.baggy or has(bottom, ("balloon", "baggy", "wide"))
    if not wide_bottom:
        return 0.9
    if top.fit == Fit.baggy:
        return 0.45
    return 1.0


def warmth_pair(a, b) -> float:
    return 1.0 if abs(a.warmth - b.warmth) <= 2 else 0.5


def pair_score(a, b) -> float:
    cats = {a.category, b.category}
    parts = [(color_pair(a, b), 1.0), (formality_pair(a, b), 1.5)]
    if cats == {Category.shoes, Category.bottom}:
        shoes, bottom = (a, b) if a.category == Category.shoes else (b, a)
        parts.append((shoe_bottom_pair(shoes, bottom), 2.5))
    if cats == {Category.shoes, Category.outerwear}:
        shoes, outer = (a, b) if a.category == Category.shoes else (b, a)
        parts.append((shoe_outer_pair(shoes, outer), 1.5))
    if cats == {Category.shoes, Category.layer}:
        shoes, layer = (a, b) if a.category == Category.shoes else (b, a)
        parts.append((shoe_layer_pair(shoes, layer), 1.0))
    if cats == {Category.bottom, Category.top}:
        bottom, top = (a, b) if a.category == Category.bottom else (b, a)
        parts.append((silhouette_pair(bottom, top), 1.5))
    if cats == {Category.bottom, Category.layer}:
        bottom, layer = (a, b) if a.category == Category.bottom else (b, a)
        parts.append((silhouette_pair(bottom, layer), 1.0))
    if a.category in WARM and b.category in WARM:
        parts.append((warmth_pair(a, b), 1.0))
    total = sum(w for _, w in parts)
    return sum(s * w for s, w in parts) / total


WARM = {Category.top, Category.layer, Category.outerwear}


def accent_factor(items) -> float:
    accents = {family(i.primary_color) for i in items if not is_neutral(i.primary_color)}
    n = len(accents)
    if n <= 1:
        return 1.0
    if n == 2:
        return 0.92
    return 0.6 ** (n - 2) * 0.92


def formality_spread_factor(items) -> float:
    values = [i.formality for i in items]
    spread = max(values) - min(values) if values else 0
    if spread <= 1:
        return 1.0
    if spread == 2:
        return 0.88 if any(v == 3 for v in values) else 0.75
    return 0.5


def puffer_oversize_factor(items) -> float:
    puffer = any(has(i, ("puffer",)) for i in items)
    if not puffer:
        return 1.0
    oversized = [i for i in items if i.category in (Category.top, Category.bottom, Category.layer) and i.fit == Fit.baggy]
    return 0.7 if len(oversized) >= 2 else 1.0


def warmth_chain_factor(items) -> float:
    order = [Category.top, Category.layer, Category.outerwear]
    chain = [i.warmth for c in order for i in items if i.category == c]
    if len(chain) < 2:
        return 1.0
    penalty = 1.0
    for earlier, later in zip(chain, chain[1:]):
        if later < earlier:
            penalty *= 0.85
    return penalty


def outfit_factor(items) -> float:
    return accent_factor(items) * formality_spread_factor(items) * puffer_oversize_factor(items) * warmth_chain_factor(items)


def variety_bonus(item) -> float:
    return 0.06 / (1 + item.times_worn)
