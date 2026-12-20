from datetime import datetime
from pydantic import BaseModel, ConfigDict, Field

from app.models import Category, Fit, Mode, Source


class ItemFields(BaseModel):
    name: str
    category: Category
    subtype: str = ""
    brand: str = ""
    product_name: str = ""
    material: str = ""
    size: str = ""
    care: str = ""
    primary_color: str = ""
    secondary_colors: list[str] = []
    pattern: str = "solid"
    fit: Fit = Fit.regular
    formality: int = Field(3, ge=1, le=5)
    warmth: int = Field(2, ge=1, le=5)
    seasons: list[str] = []
    source: Source = Source.photo
    source_url: str = ""


class ItemCreate(ItemFields):
    pass


class ItemPatch(BaseModel):
    name: str | None = None
    category: Category | None = None
    subtype: str | None = None
    brand: str | None = None
    product_name: str | None = None
    material: str | None = None
    size: str | None = None
    care: str | None = None
    primary_color: str | None = None
    secondary_colors: list[str] | None = None
    pattern: str | None = None
    fit: Fit | None = None
    formality: int | None = Field(None, ge=1, le=5)
    warmth: int | None = Field(None, ge=1, le=5)
    seasons: list[str] | None = None
    source: Source | None = None
    source_url: str | None = None
    times_worn: int | None = Field(None, ge=0)


class ItemOut(ItemFields):
    model_config = ConfigDict(from_attributes=True)
    id: str
    image_path: str
    times_worn: int
    created_at: datetime
    updated_at: datetime


class StyleProfileIn(BaseModel):
    preferred_fits: list[str] = []
    favorite_colors: list[str] = []
    occasions: list[str] = []


class OutfitIn(BaseModel):
    item_ids: list[str]
    mode: Mode = Mode.anchor
    title: str = ""
    occasion: str = ""
    reason: str = ""
    is_favorite: bool = False


class OutfitOut(OutfitIn):
    model_config = ConfigDict(from_attributes=True)
    id: str
    created_at: datetime


class SuggestIn(BaseModel):
    fixed_item_ids: list[str] = []
    occasion: str | None = None
    count: int = Field(3, ge=1, le=10)


class SuggestedOutfit(BaseModel):
    item_ids: list[str]
    mode: Mode
    title: str
    occasion: str
    reason: str
    score: float


class SuggestOut(BaseModel):
    outfits: list[SuggestedOutfit]
    ai_ranked: bool


class RankSlotIn(BaseModel):
    slot: Category
    fixed_item_ids: list[str] = []


class RankedItem(BaseModel):
    item_id: str
    score: float


class BuyResult(BaseModel):
    unlocked: int
    typical: float
    duplicates: list[str]
    verdict: str
    reason: str
    examples: list[list[str]]


class BuyIdea(BuyResult):
    name: str
    category: Category
    primary_color: str
    subtype: str


class BuyIdeas(BaseModel):
    buy: list[BuyIdea]
    skip: list[BuyIdea]


class WeatherIn(BaseModel):
    lat: float | None = Field(None, ge=-90, le=90)
    lon: float | None = Field(None, ge=-180, le=180)
    temp_c: float | None = None
    rain_chance: int = Field(0, ge=0, le=100)
    fixed_item_ids: list[str] = []
    occasion: str | None = None
    count: int = Field(3, ge=1, le=10)


class WeatherInfo(BaseModel):
    temp_c: float
    rain_chance: int
    summary: str
    target_warmth: tuple[int, int]


class WeatherSuggestOut(SuggestOut):
    weather: WeatherInfo
