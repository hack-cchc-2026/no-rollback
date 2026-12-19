"""Load reference data: python -m obravision.database.seed [file.json]"""

from __future__ import annotations

import argparse
from pathlib import Path
from typing import Annotated

from pydantic import BaseModel, ConfigDict, Field, StringConstraints
from sqlalchemy import func
from sqlalchemy.dialects.postgresql import insert
from sqlalchemy.orm import Session

from obravision.config.settings import BACKEND_ROOT
from obravision.database.session import get_engine
from obravision.modules.devices.models import Device, DeviceType, HardwareKit
from obravision.modules.inspections.schemas import Name
from obravision.modules.inspections.service import ensure_project, ensure_sector, ensure_supervisor

DEFAULT_FILE = BACKEND_ROOT / "seeds" / "default.json"

Code = Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=64)]


class SeedModel(BaseModel):
    model_config = ConfigDict(extra="forbid")


class DeviceSeed(SeedModel):
    code: Code
    type: DeviceType
    endpoint: str | None = Field(default=None, max_length=255)


class KitSeed(SeedModel):
    code: Code
    name: str = Field(min_length=1, max_length=120)
    devices: list[DeviceSeed] = []


class ProjectSeed(SeedModel):
    name: Name
    sectors: list[Name] = []


class SeedData(SeedModel):
    kits: list[KitSeed] = []
    projects: list[ProjectSeed] = []
    supervisors: list[Name] = []


def seed(session: Session, data: SeedData) -> None:
    """Add or update by code or name. Rows missing from the file are kept."""
    for kit in data.kits:
        kit_id = session.scalar(
            insert(HardwareKit)
            .values(code=kit.code, name=kit.name)
            .on_conflict_do_update(index_elements=[HardwareKit.code], set_={"name": kit.name})
            .returning(HardwareKit.id)
        )
        for device in kit.devices:
            values = {"kit_id": kit_id, **device.model_dump(exclude_unset=True)}
            session.execute(
                insert(Device)
                .values(values)
                .on_conflict_do_update(
                    index_elements=[Device.code], set_={**values, "updated_at": func.now()}
                )
            )
    for project in data.projects:
        project_id = ensure_project(session, project.name)
        for sector in project.sectors:
            ensure_sector(session, project_id, sector)
    for supervisor in data.supervisors:
        ensure_supervisor(session, supervisor)
    session.commit()


def main() -> None:
    parser = argparse.ArgumentParser(prog="python -m obravision.database.seed")
    parser.add_argument("file", type=Path, nargs="?", default=DEFAULT_FILE)
    path = parser.parse_args().file
    data = SeedData.model_validate_json(path.read_text(encoding="utf-8"))
    with Session(get_engine()) as session:
        seed(session, data)
    print(
        f"Loaded {path.name}: {len(data.kits)} kits, {len(data.projects)} projects, "
        f"{len(data.supervisors)} supervisors"
    )


if __name__ == "__main__":
    main()
