from collections import OrderedDict
from typing import Any


class ResultCache:
    def __init__(self, size: int = 256):
        self.size = size
        self.data: OrderedDict[tuple, Any] = OrderedDict()

    def get(self, key: tuple):
        if key in self.data:
            self.data.move_to_end(key)
            return self.data[key]
        return None

    def put(self, key: tuple, value) -> None:
        self.data[key] = value
        self.data.move_to_end(key)
        while len(self.data) > self.size:
            self.data.popitem(last=False)


suggest_cache = ResultCache()
