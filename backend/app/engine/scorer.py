from dataclasses import dataclass
from itertools import combinations

from app.engine import rules
from app.models import Category

REQUIRED = (Category.bottom, Category.top, Category.shoes)
OPTIONAL = (Category.layer, Category.outerwear, Category.accessory)
SLOT_ORDER = (Category.bottom, Category.top, Category.shoes, Category.layer, Category.outerwear, Category.accessory)
FILL_BONUS = {Category.layer: 0.03, Category.outerwear: 0.03, Category.accessory: 0.01}


@dataclass
class Candidate:
    items: list
    score: float

    @property
    def ids(self) -> list[str]:
        return [i.id for i in self.items]


class Scorer:
    def __init__(self, items, weather=None):
        self.weather = weather
        self.items = list(items)
        self.by_id = {i.id: i for i in self.items}
        self.by_slot: dict[Category, list] = {c: [] for c in Category}
        for i in self.items:
            self.by_slot[i.category].append(i)
        for lst in self.by_slot.values():
            lst.sort(key=lambda i: i.id)
        self._pairs: dict[tuple, float] = {}

    def pair(self, a, b) -> float:
        key = (a.id, b.id) if a.id < b.id else (b.id, a.id)
        cached = self._pairs.get(key)
        if cached is None:
            cached = rules.pair_score(a, b)
            self._pairs[key] = cached
        return cached

    def score(self, items) -> float:
        items = list(items)
        if not items:
            return 0.0
        pairs = [self.pair(a, b) for a, b in combinations(items, 2)]
        base = sum(pairs) / len(pairs) if pairs else 0.8
        bonus = sum(rules.variety_bonus(i) for i in items) / len(items)
        fill = sum(FILL_BONUS.get(i.category, 0) for i in items)
        factor = rules.outfit_factor(items) * (self.weather.factor(items) if self.weather else 1.0)
        return base * factor + bonus + fill

    def validate_fixed(self, fixed_ids):
        fixed = []
        seen = set()
        for fid in fixed_ids:
            item = self.by_id.get(fid)
            if item is None:
                raise KeyError(fid)
            if item.category in seen:
                raise ValueError(f"two fixed items in slot {item.category.value}")
            seen.add(item.category)
            fixed.append(item)
        return fixed

    def rank_slot(self, slot: Category, fixed_ids) -> list[tuple]:
        fixed = [i for i in self.validate_fixed(fixed_ids) if i.category != slot]
        ranked = []
        for item in self.by_slot[slot]:
            if fixed:
                s = self.score(fixed + [item])
            else:
                s = 0.5 + rules.variety_bonus(item) + (0.1 if rules.is_neutral(item.primary_color) else 0.0)
            ranked.append((item, s))
        ranked.sort(key=lambda t: (-t[1], t[0].id))
        return ranked

    def generate(self, fixed_ids, count: int = 15, beam: int = 24) -> list[Candidate]:
        fixed = self.validate_fixed(fixed_ids)
        fixed_slots = {i.category for i in fixed}
        states = [(self.score(fixed) if fixed else 0.0, fixed)]
        for slot in SLOT_ORDER:
            if slot in fixed_slots:
                continue
            options = self.by_slot[slot]
            if slot in REQUIRED and not options:
                return []
            nxt = []
            for _, chosen in states:
                if slot not in REQUIRED:
                    nxt.append((self.score(chosen), chosen))
                for item in options:
                    new = chosen + [item]
                    nxt.append((self.score(new), new))
            nxt.sort(key=lambda s: (-s[0], [i.id for i in s[1]]))
            states = nxt[:beam]
        done = [Candidate(items, s) for s, items in states if all(c in {i.category for i in items} for c in REQUIRED)]
        return self.diversify(done, count)

    @staticmethod
    def diversify(cands: list[Candidate], count: int) -> list[Candidate]:
        chosen: list[Candidate] = []
        pool = sorted(cands, key=lambda c: (-c.score, c.ids))
        while pool and len(chosen) < count:
            def adjusted(c):
                overlap = sum(len(set(c.ids) & set(p.ids)) for p in chosen)
                return c.score - 0.05 * overlap
            best = max(pool, key=adjusted)
            pool.remove(best)
            chosen.append(best)
        return chosen
