from dataclasses import dataclass

from app.models import Category

BANDS = [(28, (1, 2)), (22, (2, 4)), (15, (3, 6)), (8, (5, 8)), (0, (8, 11))]
COLD = (11, 15)


@dataclass(frozen=True)
class Weather:
    temp_c: float
    rain_chance: int = 0
    wind_kmh: float = 0.0

    @property
    def target(self) -> tuple[int, int]:
        for floor, band in BANDS:
            if self.temp_c >= floor:
                return band
        return COLD

    @property
    def summary(self) -> str:
        feel = "hot" if self.temp_c >= 28 else "warm" if self.temp_c >= 22 else "mild" if self.temp_c >= 15 else "cool" if self.temp_c >= 8 else "cold" if self.temp_c >= 0 else "freezing"
        rain = ", rain likely" if self.rain_chance >= 50 else ""
        return f"{self.temp_c:.0f}C, {feel}{rain}"

    def key(self) -> tuple:
        return (round(self.temp_c), self.rain_chance // 25)

    def outfit_warmth(self, items) -> int:
        return sum(i.warmth for i in items if i.category in (Category.top, Category.layer, Category.outerwear))

    def factor(self, items) -> float:
        lo, hi = self.target
        w = self.outfit_warmth(items)
        gap = lo - w if w < lo else w - hi if w > hi else 0
        f = max(0.3, 1 - 0.12 * gap)
        if self.rain_chance >= 50 and self.temp_c < 20 and not any(i.category == Category.outerwear for i in items):
            f *= 0.9
        return f
