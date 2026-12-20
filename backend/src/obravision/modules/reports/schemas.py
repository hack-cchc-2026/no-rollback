from __future__ import annotations

import uuid
from datetime import datetime
from typing import Annotated

from pydantic import Field, StringConstraints

from obravision.modules.inspections.schemas import ApiModel
from obravision.modules.jobs.models import JobStatus
from obravision.modules.reports.models import ItemSource, ReportStatus, Severity


Title = Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=200)]
Text = Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=5000)]
OptionalText = Annotated[str, StringConstraints(strip_whitespace=True, max_length=5000)]


class ReportItemIn(ApiModel):
    id: uuid.UUID | None = Field(default=None, description="Leave empty to add a finding.")
    description: Text
    recommendation: OptionalText | None = None
    severity: Severity | None = None


class ReportEdit(ApiModel):
    version: int = Field(description="The version that was read. 409 if someone changed the report since.")
    title: Title
    summary: Text
    supervisor_notes: OptionalText | None = None
    items: list[ReportItemIn] = Field(
        max_length=500, description="The whole list, in order. Findings left out are deleted."
    )


class ReportApproval(ApiModel):
    version: int


class ReportItemOut(ApiModel):
    id: uuid.UUID
    incident_id: uuid.UUID | None
    position: int
    description: str
    recommendation: str | None
    severity: Severity | None
    source: ItemSource


class ReportOut(ApiModel):
    id: uuid.UUID
    title: str
    summary: str
    supervisor_notes: str | None
    status: ReportStatus
    version: int
    approved_at: datetime | None
    items: list[ReportItemOut]


class ReportState(ApiModel):
    generation: JobStatus
    error: str | None
    report: ReportOut | None
