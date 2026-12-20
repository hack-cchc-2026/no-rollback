from __future__ import annotations

import uuid
from datetime import datetime
from typing import Annotated, Literal

from pydantic import BaseModel, ConfigDict, Field, StringConstraints
from pydantic.alias_generators import to_camel

from obravision.modules.inspections.models import InspectionStatus

Name = Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=160)]


class ApiModel(BaseModel):
    model_config = ConfigDict(alias_generator=to_camel, populate_by_name=True)


class InspectionCreate(ApiModel):
    kit_id: str = Field(max_length=64, description="Kit code printed in the QR.", examples=["OV-KIT-001"])
    project: Name = Field(examples=["Edificio A"])
    sector: Name = Field(examples=["Piso 2"])
    supervisor: Name


class InspectionStart(ApiModel):
    source: Literal["esp32", "push"] | None = Field(
        default=None,
        description="`esp32`: helmet camera. `push`: phone with the /camera page open. "
        "Without it, the camera configured on the server.",
    )


class InspectionOut(ApiModel):
    id: uuid.UUID
    kit_id: str
    project: str
    sector: str
    supervisor: str
    status: InspectionStatus
    created_at: datetime
    started_at: datetime | None
    ended_at: datetime | None
    stream_url: str | None = Field(
        default=None, description="Protected MJPEG video. Only while the inspection is running."
    )
    video_url: str | None = Field(
        default=None, description="Protected MP4 recording. Only after the inspection ends."
    )
