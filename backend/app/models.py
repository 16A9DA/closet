import uuid
from datetime import datetime, timezone
from enum import Enum

from sqlalchemy import JSON, Column
from sqlmodel import Field, SQLModel


def now() -> datetime:
    return datetime.now(timezone.utc)


def new_id() -> str:
    return uuid.uuid4().hex


class Category(str, Enum):
    top = "top"
    layer = "layer"
    outerwear = "outerwear"
    bottom = "bottom"
    shoes = "shoes"
    accessory = "accessory"


class Fit(str, Enum):
    baggy = "baggy"
    relaxed = "relaxed"
    regular = "regular"
    slim = "slim"


class Source(str, Enum):
    photo = "photo"
    tag = "tag"
    screenshot = "screenshot"
    link = "link"


class Mode(str, Enum):
    anchor = "anchor"
    builder = "builder"
    surprise = "surprise"


class ClothingItem(SQLModel, table=True):
    id: str = Field(default_factory=new_id, primary_key=True)
    name: str
    category: Category = Field(index=True)
    subtype: str = ""
    brand: str = ""
    product_name: str = ""
    material: str = ""
    size: str = ""
    care: str = ""
    primary_color: str = ""
    secondary_colors: list[str] = Field(default_factory=list, sa_column=Column(JSON))
    pattern: str = "solid"
    fit: Fit = Fit.regular
    formality: int = 3
    warmth: int = 2
    seasons: list[str] = Field(default_factory=list, sa_column=Column(JSON))
    image_path: str = ""
    source: Source = Source.photo
    source_url: str = ""
    times_worn: int = 0
    created_at: datetime = Field(default_factory=now)
    updated_at: datetime = Field(default_factory=now)


class Outfit(SQLModel, table=True):
    id: str = Field(default_factory=new_id, primary_key=True)
    item_ids: list[str] = Field(default_factory=list, sa_column=Column(JSON))
    mode: Mode = Mode.anchor
    title: str = ""
    occasion: str = ""
    reason: str = ""
    is_favorite: bool = False
    created_at: datetime = Field(default_factory=now)


class StyleProfile(SQLModel, table=True):
    id: int = Field(default=1, primary_key=True)
    preferred_fits: list[str] = Field(default_factory=list, sa_column=Column(JSON))
    favorite_colors: list[str] = Field(default_factory=list, sa_column=Column(JSON))
    occasions: list[str] = Field(default_factory=list, sa_column=Column(JSON))
