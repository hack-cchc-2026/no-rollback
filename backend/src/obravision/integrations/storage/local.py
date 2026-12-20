from __future__ import annotations

from pathlib import Path

from obravision.config.settings import get_settings


def evidence_key(session_id: str, evidence_id: str) -> str:
    return f"{session_id}/evidence/{evidence_id}.jpg"


def photo_key(inspection_id: str, media_id: str) -> str:
    return f"{inspection_id}/photos/{media_id}.jpg"


def audio_key(inspection_id: str, media_id: str) -> str:
    return f"{inspection_id}/audio/{media_id}.m4a"


def events_key(session_id: str) -> str:
    return f"{session_id}/events.jsonl"


def recording_key(session_id: str) -> str:
    return f"{session_id}/recording.mp4"


def partial_recording_key(session_id: str) -> str:
    return f"{session_id}/recording.partial.mp4"


def summary_key(session_id: str) -> str:
    return f"{session_id}/summary.json"


class LocalStorage:
    def __init__(self, root: Path) -> None:
        self._root = root.resolve()

    def path(self, key: str) -> Path:
        path = (self._root / key).resolve()
        if not path.is_relative_to(self._root):
            raise ValueError(f"Invalid storage key: {key}")
        return path

    def save(self, key: str, data: bytes) -> None:
        path = self.path(key)
        path.parent.mkdir(parents=True, exist_ok=True)
        # Readers never see a partially written file.
        temporary = path.with_name(f".{path.name}.tmp")
        temporary.write_bytes(data)
        temporary.replace(path)


def get_storage() -> LocalStorage:
    return LocalStorage(get_settings().storage_path)
