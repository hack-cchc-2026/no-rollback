from __future__ import annotations

import uuid
from datetime import date, datetime
from enum import StrEnum
from typing import Literal

from pydantic import Field

from obravision.modules.inspections.models import PpeType
from obravision.modules.inspections.schemas import ApiModel

IncidentCode = Literal["POSSIBLE_MISSING_HELMET", "POSSIBLE_MISSING_VEST"]


class Period(StrEnum):
    DAY = "DAY"
    WEEK = "WEEK"


class InspectionTotals(ApiModel):
    count: int
    total_duration_ms: int


class PpeTotals(ApiModel):
    helmet: int = 0
    vest: int = 0


class HourTotals(PpeTotals):
    hour: int = Field(description="Hour of the site, 0 to 23.")


class SectorTotals(PpeTotals):
    sector: str


class DayTotals(PpeTotals):
    date: date


class PpeTime(ApiModel):
    compliant_ms: int
    non_compliant_ms: int
    unknown_ms: int = Field(description="Without evidence. Never counts as compliance.")
    compliance: float | None = Field(description="compliant / (compliant + nonCompliant), from 0 to 1.")


class PeriodPpeTime(PpeTime):
    by_type: dict[PpeType, PpeTime]


class ReviewTotals(ApiModel):
    pending: int = 0
    confirmed: int = 0
    dismissed: int = 0


class PeriodSummaryOut(ApiModel):
    period: Period
    from_: datetime = Field(alias="from")
    to: datetime = Field(description="Exclusive.")
    timezone: str
    project: str
    inspections: InspectionTotals
    incidents: dict[IncidentCode, int] = Field(description="Possible incidents, without the dismissed ones.")
    previous: dict[IncidentCode, int] | None = Field(
        description="Same totals for the period before. Null if it had no inspections."
    )
    by_hour: list[HourTotals]
    by_sector: list[SectorTotals]
    by_day: list[DayTotals] | None = Field(description="The seven days of the week. Null for a day.")
    ppe_time: PeriodPpeTime | None = Field(description="Null when no inspection measured it.")
    inspections_with_findings: list[uuid.UUID]
    review: ReviewTotals


class HeatmapCell(ApiModel):
    weekday: int = Field(description="1 is Monday and 7 is Sunday.")
    hour: int
    sector: str
    type: IncidentCode
    count: int


class PatternOut(ApiModel):
    id: uuid.UUID
    type: IncidentCode
    sector: str
    weekdays: list[int] = Field(description="1 is Monday and 7 is Sunday.")
    from_hour: float = Field(description="14.5 is 14:30.")
    to_hour: float
    cases: int
    days: int = Field(description="Different dates with cases.")
    share_of_type: float = Field(description="Part of all the incidents of this type, from 0 to 1.")
    trend_vs_previous: float | None = Field(
        description="Change against the previous range of the same length. Null if it had no cases."
    )
    sample_incident_ids: list[uuid.UUID]


class Thresholds(ApiModel):
    min_cases: int
    min_days: int
    window_minutes: int


class PatternsOut(ApiModel):
    heatmap: list[HeatmapCell]
    patterns: list[PatternOut]
    thresholds: Thresholds
