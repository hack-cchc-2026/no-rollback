from fastapi import FastAPI

from obravision.config.settings import get_settings

app = FastAPI(title="ObraVision Vision Worker", version="0.1.0")


@app.get("/health")
def health() -> dict[str, str]:
    s = get_settings()
    return {
        "service": "vision",
        "status": "ok",
        "frameSource": s.frame_source.value,
        "recordingMode": s.recording_mode.value,
    }
