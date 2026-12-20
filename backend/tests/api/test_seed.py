import pytest
from pydantic import ValidationError
from sqlalchemy import func, select

from obravision.database.models import Device, HardwareKit, Project, Sector, Supervisor
from obravision.database.seed import DEFAULT_FILE, SeedData, seed


def test_default_file_is_valid():
    data = SeedData.model_validate_json(DEFAULT_FILE.read_text(encoding="utf-8"))
    assert [kit.code for kit in data.kits] == ["OV-KIT-001"]


def test_unknown_fields_are_rejected():
    with pytest.raises(ValidationError):
        SeedData.model_validate({"kit": []})


def test_seed_can_be_repeated_and_updates(session):
    def load(name, **device):
        kit = {"code": "K1", "name": name, "devices": [{"code": "C1", "type": "CAMERA", **device}]}
        projects = [{"name": "Edificio A", "sectors": ["Piso 1", "Piso 2"]}]
        seed(session, SeedData(kits=[kit], projects=projects, supervisors=["Ana Soto"]))

    load("Old", endpoint="http://camera")
    load("New")
    models = (HardwareKit, Device, Project, Sector, Supervisor)
    counts = [session.scalar(select(func.count()).select_from(m)) for m in models]
    assert counts == [1, 1, 1, 2, 1]
    assert session.scalar(select(HardwareKit.name)) == "New"
    assert session.scalar(select(Device.endpoint)) == "http://camera"
