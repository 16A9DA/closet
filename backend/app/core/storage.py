import uuid
from functools import lru_cache
from pathlib import Path
from typing import Protocol

from app.core.config import get_settings


class Storage(Protocol):
    def save(self, data: bytes, ext: str = "png") -> str: ...
    def read(self, path: str) -> bytes: ...
    def delete(self, path: str) -> None: ...


class LocalStorage:
    def __init__(self, root: str):
        self.root = Path(root)
        self.root.mkdir(parents=True, exist_ok=True)

    def save(self, data: bytes, ext: str = "png") -> str:
        name = f"{uuid.uuid4().hex}.{ext}"
        (self.root / name).write_bytes(data)
        return name

    def read(self, path: str) -> bytes:
        return (self.root / Path(path).name).read_bytes()

    def delete(self, path: str) -> None:
        (self.root / Path(path).name).unlink(missing_ok=True)


@lru_cache
def get_storage() -> Storage:
    return LocalStorage(get_settings().storage_dir)
