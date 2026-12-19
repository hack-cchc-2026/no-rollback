from __future__ import annotations

import uuid
from datetime import datetime

from obravision.modules.inspections.schemas import ApiModel
from obravision.modules.jobs.models import JobStatus
from obravision.modules.reports.models import ItemSource, ReportStatus


class ReportItemOut(ApiModel):
    id: uuid.UUID
    incident_id: uuid.UUID | None
    position: int
    description: str
    recommendation: str | None
    source: ItemSource


class ReportOut(ApiModel):
    id: uuid.UUID
    title: str
    summary: str
    status: ReportStatus
    version: int
    approved_at: datetime | None
    items: list[ReportItemOut]


class ReportState(ApiModel):
    generation: JobStatus
    error: str | None
    report: ReportOut | None
