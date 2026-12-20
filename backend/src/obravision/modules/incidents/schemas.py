from __future__ import annotations

import uuid
from datetime import datetime
from typing import Annotated, Literal

from pydantic import Field, StringConstraints

from obravision.modules.incidents.models import ReviewStatus
from obravision.modules.inspections.schemas import ApiModel

FileId = Annotated[str, StringConstraints(pattern=r"^[A-Za-z0-9_-]{1,64}$")]


class IncidentData(ApiModel):
    type: Literal["POSSIBLE_MISSING_HELMET", "POSSIBLE_MISSING_VEST", "POSSIBLE_MISSING_HELMET_AND_VEST"]
    confidence: float = Field(ge=0, le=1)
    duration_ms: int = Field(ge=0)
    requires_human_review: Literal[True]


class IncidentEventIn(ApiModel):
    """contracts/detection-event.schema.json"""

    schema_version: Literal["1.0"]
    event_id: str = Field(min_length=1, max_length=64)
    event_type: Literal["INCIDENT_DETECTED", "INCIDENT_ENDED"]
    session_id: str
    device_id: str
    elapsed_ms: int = Field(ge=0)
    frame_id: int = Field(ge=0)
    track_id: int
    incident: IncidentData
    evidence_ids: list[FileId]


class SyncOut(ApiModel):
    recovered_incidents: int = Field(description="Incidents that were missing from the database.")
    unreadable_events: int


class IncidentReview(ApiModel):
    review_status: ReviewStatus = Field(description="PENDING undoes a previous review.")


class IncidentOut(ApiModel):
    id: uuid.UUID
    inspection_id: uuid.UUID
    type: str
    type_name: str
    track_id: int | None
    started_ms: int = Field(description="Milliseconds since the inspection started.")
    ended_ms: int | None
    confidence: float
    review_status: ReviewStatus
    reviewed_at: datetime | None
    photo_urls: list[str]
