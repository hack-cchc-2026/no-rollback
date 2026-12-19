from __future__ import annotations

import json
import logging
import uuid

from sqlalchemy.dialects.postgresql import insert
from sqlalchemy.orm import Session

from obravision.integrations.storage.local import LocalStorage, summary_key
from obravision.modules.inspections.models import InspectionPpeMetric, PpeType

log = logging.getLogger(__name__)


def save_ppe_time(session: Session, storage: LocalStorage, inspection_id: uuid.UUID) -> None:
    """Copy the totals that the Vision Worker writes when it stops. Safe to repeat."""
    try:
        times = json.loads(storage.path(summary_key(str(inspection_id))).read_text())["ppeTime"]
        rows = [
            {
                "inspection_id": inspection_id,
                "ppe_type": ppe,
                "present_ms": int(times[ppe.lower()]["presentMs"]),
                "absent_ms": int(times[ppe.lower()]["absentMs"]),
                "unknown_ms": int(times[ppe.lower()]["unknownMs"]),
            }
            for ppe in PpeType
            if ppe.lower() in times
        ]
    except (OSError, ValueError, KeyError, TypeError):
        log.warning("Inspection %s has no PPE time", inspection_id)
        return
    if not rows:
        return
    statement = insert(InspectionPpeMetric).values(rows)
    values = {name: statement.excluded[name] for name in ("present_ms", "absent_ms", "unknown_ms")}
    keys = [InspectionPpeMetric.inspection_id, InspectionPpeMetric.ppe_type]
    session.execute(statement.on_conflict_do_update(index_elements=keys, set_=values))
