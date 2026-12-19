from __future__ import annotations

from collections.abc import Iterator

import httpx2 as httpx

from obravision.config.settings import get_settings

# Opening the camera can take several seconds.
TIMEOUT_S = 20.0


class VisionError(RuntimeError):
    """The Vision Worker rejected the request or did not answer."""


class VisionOffline(VisionError):
    """Nothing is listening, so no session can be running."""


class VisionClient:
    def __init__(self, http: httpx.Client) -> None:
        self._http = http

    def start(self, session_id: str) -> None:
        """Safe to repeat: the worker ignores a start for the running session."""
        response = self._post("start", session_id)
        if response.is_error:
            raise VisionError(f"Vision Worker answered {response.status_code}: {response.text[:200]}")

    def stop(self, session_id: str) -> bool:
        """Return False if the worker was not running this session."""
        response = self._post("stop", session_id)
        if response.status_code == 404:
            return False
        if response.is_error:
            raise VisionError(f"Vision Worker answered {response.status_code}: {response.text[:200]}")
        return True

    def _post(self, action: str, session_id: str) -> httpx.Response:
        try:
            return self._http.post(f"/internal/processing/{action}", json={"sessionId": session_id})
        except httpx.ConnectError as exc:
            raise VisionOffline("Vision Worker is not running") from exc
        except httpx.HTTPError as exc:
            raise VisionError(f"Vision Worker did not answer: {type(exc).__name__}") from exc


def get_vision_client() -> Iterator[VisionClient]:
    url = f"http://127.0.0.1:{get_settings().vision_port}"
    with httpx.Client(base_url=url, timeout=TIMEOUT_S, trust_env=False) as http:
        yield VisionClient(http)
