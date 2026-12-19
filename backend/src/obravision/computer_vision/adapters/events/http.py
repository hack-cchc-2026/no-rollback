from __future__ import annotations

import logging
import time
from typing import Any

import httpx2 as httpx

log = logging.getLogger(__name__)

ATTEMPTS = 2
RETRY_DELAY_S = 0.5
TIMEOUT_S = 4.0


class HttpEventPublisher:
    """Sends incidents to the API. The API ignores repeated events, so retries are safe."""

    def __init__(self, base_url: str, transport: httpx.BaseTransport | None = None) -> None:
        self._http = httpx.Client(base_url=base_url, timeout=TIMEOUT_S, trust_env=False, transport=transport)

    def publish(self, event: dict[str, Any]) -> None:
        response = self._post(event)
        if response.status_code == 404:
            # Sessions started by hand, without the API, have no inspection.
            log.warning("Session %s has no inspection; event kept only in the log", event["sessionId"])
            return
        response.raise_for_status()

    def _post(self, event: dict[str, Any]) -> httpx.Response:
        for attempt in range(1, ATTEMPTS + 1):
            try:
                return self._http.post("/internal/events/incident", json=event)
            except httpx.TransportError:
                if attempt == ATTEMPTS:
                    raise
                time.sleep(RETRY_DELAY_S)
        raise AssertionError("unreachable")
