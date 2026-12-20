import sys

from obravision.api.main import app as api_app
from obravision.api.routes.health import health as api_health
from obravision.computer_vision.main import app as vision_app


def test_health_routes_exist():
    assert "/health" in api_app.openapi()["paths"]
    assert "/health" in vision_app.openapi()["paths"]
    assert api_health()["status"] == "ok"


def test_entrypoints_do_not_load_torch():
    assert "torch" not in sys.modules
