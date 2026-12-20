from __future__ import annotations

import uuid
from datetime import datetime
from typing import Annotated

from pydantic import Field, StringConstraints

from obravision.modules.inspections.schemas import ApiModel
from obravision.modules.jobs.models import JobStatus

Text = Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=5000)]


class ObservationEdit(ApiModel):
    text: Text


class ObservationOut(ApiModel):
    id: uuid.UUID
    inspection_id: uuid.UUID
    text: str | None = Field(description="What was written, followed by the transcription of the audio.")
    transcription: JobStatus | None = Field(
        description="Null without audio. DONE adds the transcription to `text`, unless no voice was heard."
    )
    transcription_error: str | None
    created_at: datetime
    audio_url: str | None
    audio_duration_ms: int | None
