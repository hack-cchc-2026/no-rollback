from __future__ import annotations

import uuid
from datetime import datetime

from pydantic import Field

from obravision.modules.inspections.schemas import ApiModel
from obravision.modules.media.models import MediaSource


class PhotoOut(ApiModel):
    id: uuid.UUID
    inspection_id: uuid.UUID
    source: MediaSource = Field(description="APP for phone photos, VISION for automatic evidence.")
    captured_ms: int | None = Field(description="Milliseconds since the inspection started.")
    created_at: datetime
    url: str
