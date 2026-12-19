from __future__ import annotations

import json
from typing import Any

from obravision.integrations.storage.local import LocalStorage


class JsonlEventPublisher:
    def __init__(self, storage: LocalStorage, key: str) -> None:
        self._path = storage.path(key)

    def publish(self, event: dict[str, Any]) -> None:
        self._path.parent.mkdir(parents=True, exist_ok=True)
        with self._path.open("a", encoding="utf-8") as file:
            file.write(json.dumps(event) + "\n")
