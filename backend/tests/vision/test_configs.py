from pathlib import Path

import pytest

from obravision.computer_vision.core.config import VisionConfig

CONFIGS = sorted((Path(__file__).parents[2] / "configs/vision").glob("*.yaml"))


@pytest.mark.parametrize("path", CONFIGS, ids=lambda p: p.stem)
def test_config_loads(path):
    assert VisionConfig.from_yaml(path).association.required_ppe == ["helmet", "vest"]
