from enum import Enum
from functools import lru_cache
from pathlib import Path
from zoneinfo import ZoneInfo

from pydantic import Field, SecretStr
from pydantic_settings import BaseSettings, SettingsConfigDict

BACKEND_ROOT = Path(__file__).resolve().parents[3]
REPO_ROOT = BACKEND_ROOT.parent
# Days, weeks and hours of the reports follow the clock of the site.
TIMEZONE = ZoneInfo("America/Santiago")


class FrameSourceKind(str, Enum):
    ESP32 = "esp32"
    PHONE = "phone"
    PUSH = "push"  # a phone sends its images from /camera
    USB = "usb"
    FILE = "file"
    MOCK = "mock"


class RecordingMode(str, Enum):
    PROTECTED = "protected"
    RAW = "raw"  # unprotected faces: testing only
    OFF = "off"


class Settings(BaseSettings):
    model_config = SettingsConfigDict(env_file=REPO_ROOT / ".env", extra="ignore")

    api_port: int = 8000
    vision_port: int = 8001
    database_url: str = "postgresql+psycopg://obravision@localhost:5432/obravision"
    frame_source: FrameSourceKind = FrameSourceKind.USB
    camera_url: str = ""
    usb_camera_index: int = 0
    video_file: Path | None = None
    frame_max_side: int = 960
    stream_max_fps: float = Field(default=30, gt=0)
    camera_device_id: str = "CAM-001"
    vision_config: Path = Path("configs/vision/buildvision.yaml")
    recording_mode: RecordingMode = RecordingMode.PROTECTED
    whisper_model: Path = Path("models/ggml-small-q8_0.bin")
    storage_root: Path = Path("./storage")
    # Optional: without it the SDK looks for credentials in the environment.
    anthropic_api_key: SecretStr | None = None
    report_model: str = "claude-haiku-5-5"

    @property
    def storage_path(self) -> Path:
        return (REPO_ROOT / self.storage_root).resolve()


@lru_cache
def get_settings() -> Settings:
    return Settings()
