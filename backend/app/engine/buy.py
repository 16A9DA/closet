from itertools import product
from statistics import median

from app.engine.colors import family, norm
from app.engine.scorer import REQUIRED, Scorer
from app.models import Category, ClothingItem, Fit

GOOD = 0.8
CAP = 12

ARCHETYPES = [
    ("White tee", Category.top, "white", Fit.regular, 2, 1, "t-shirt"),
    ("Black tee", Category.top, "black", Fit.regular, 2, 1, "t-shirt"),
    ("Grey hoodie", Category.top, "grey", Fit.relaxed, 2, 3, "hoodie"),
    ("White oxford shirt", Category.top, "white", Fit.regular, 3, 2, "oxford shirt"),
    ("Navy polo", Category.top, "navy", Fit.regular, 3, 2, "polo"),
    ("Navy quarter-zip", Category.layer, "navy", Fit.regular, 3, 3, "quarter-zip"),
    ("Grey crewneck sweater", Category.layer, "grey", Fit.regular, 3, 3, "sweater"),
    ("Cream knit sweater", Category.layer, "cream", Fit.relaxed, 3, 3, "sweater"),
    ("Black denim jacket", Category.outerwear, "black", Fit.regular, 2, 3, "denim jacket"),
    ("Navy overcoat", Category.outerwear, "navy", Fit.regular, 4, 4, "long coat"),
    ("Olive bomber", Category.outerwear, "olive", Fit.regular, 2, 3, "bomber"),
    ("Camel long coat", Category.outerwear, "camel", Fit.regular, 4, 4, "long coat"),
    ("Navy chinos", Category.bottom, "navy", Fit.regular, 3, 2, "chinos"),
    ("Beige chinos", Category.bottom, "beige", Fit.regular, 3, 2, "chinos"),
    ("Blue straight jeans", Category.bottom, "blue", Fit.regular, 2, 2, "jeans"),
    ("Black baggy jeans", Category.bottom, "black", Fit.baggy, 2, 2, "jeans"),
    ("Grey pleated trousers", Category.bottom, "grey", Fit.relaxed, 4, 2, "pleated trousers"),
    ("White sneakers", Category.shoes, "white", Fit.regular, 2, 1, "sneakers"),
    ("Black sneakers", Category.shoes, "black", Fit.regular, 2, 1, "sneakers"),
    ("Black derby shoes", Category.shoes, "black", Fit.regular, 4, 1, "derby"),
    ("Brown loafers", Category.shoes, "brown", Fit.regular, 4, 1, "loafers"),
    ("Brown leather boots", Category.shoes, "brown", Fit.regular, 3, 2, "boots"),
]


def archetype_items() -> list[ClothingItem]:
    return [ClothingItem(id=f"idea-{n}", name=name, category=cat, primary_color=color, fit=fit, formality=f, warmth=w, subtype=sub)
            for n, (name, cat, color, fit, f, w, sub) in enumerate(ARCHETYPES)]


def words(item) -> set[str]:
    return set(norm(f"{item.subtype} {item.name}").replace("-", " ").split())


def is_duplicate(a, b) -> bool:
    if a.category != b.category or abs(a.formality - b.formality) > 1:
        return False
    same_color = norm(a.primary_color) == norm(b.primary_color)
    if not same_color:
        return False
    wa, wb = words(a), words(b)
    generic = {"the", "a", "and"}
    return bool((wa & wb) - generic - {norm(a.primary_color), norm(b.primary_color)}) or not (wa and wb)


def count_unlocked(items: list, cand, cap: int = CAP):
    scorer = Scorer(list(items) + [cand])
    pools = []
    for slot in REQUIRED:
        if slot == cand.category:
            pools.append([cand])
        else:
            pool = [i for i in scorer.by_slot[slot] if i.id != cand.id]
            pool.sort(key=lambda i: (-scorer.pair(cand, i), i.id))
            pools.append(pool[:cap])
    if any(not p for p in pools):
        return 0, []
    good = []
    for combo in product(*pools):
        outfit = list(combo) if cand.category in REQUIRED else list(combo) + [cand]
        s = scorer.score(outfit)
        if s >= GOOD:
            good.append((s, [i.id for i in outfit if i.id != cand.id]))
    good.sort(key=lambda t: (-t[0], t[1]))
    return len(good), [ids for _, ids in good[:3]]


def baseline(items: list, cand) -> float:
    peers = [i for i in items if i.category == cand.category]
    peers.sort(key=lambda i: i.created_at, reverse=True)
    counts = []
    for p in peers[:8]:
        rest = [i for i in items if i.id != p.id]
        counts.append(count_unlocked(rest, p)[0])
    return float(median(counts)) if counts else 0.0


def evaluate(items: list, cand, base: float | None = None) -> dict:
    unlocked, examples = count_unlocked(items, cand)
    base = baseline(items, cand) if base is None else base
    dupes = [i.id for i in items if is_duplicate(i, cand)]
    if unlocked == 0:
        verdict, reason = "skip", "It would not form a good outfit with what you own."
        if not any(i.category in REQUIRED for i in items):
            verdict, reason = "maybe", "Add a few basics first so this can be judged."
    elif dupes:
        verdict, reason = "skip", "You already own something very similar, so it adds no new looks."
    elif unlocked >= max(3, base):
        verdict, reason = "buy", f"It unlocks {unlocked} new outfits, at least as many as a typical {cand.category.value} you own."
    else:
        verdict, reason = "maybe", f"It unlocks {unlocked} outfits, fewer than a typical {cand.category.value} you own ({base:.0f})."
    return {"unlocked": unlocked, "typical": round(base, 1), "duplicates": dupes, "verdict": verdict, "reason": reason, "examples": examples}


def ideas(items: list, limit: int = 6) -> dict:
    results = []
    bases: dict[Category, float] = {}
    for cand in archetype_items():
        if cand.category not in bases:
            bases[cand.category] = baseline(items, cand)
        r = evaluate(items, cand, bases[cand.category])
        results.append({**r, "name": cand.name, "category": cand.category.value, "primary_color": cand.primary_color, "subtype": cand.subtype})
    buy = sorted((r for r in results if r["verdict"] == "buy"), key=lambda r: -r["unlocked"])[:limit]
    skip = [r for r in results if r["verdict"] == "skip" and r["duplicates"]][:limit]
    return {"buy": buy, "skip": skip}
