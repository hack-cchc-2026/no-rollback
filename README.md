# No Rollback

Repositorio del equipo **No Rollback** en el Hack 2026 CChC (18 al 20 de diciembre de 2026).

**Track:** Agentes para la obra

**ObraVision** ayuda al supervisor a revisar la seguridad en obra: detecta en video posibles faltas de casco y
chaleco y deja la decisión final a una persona. No certifica cumplimiento.

## Estructura

| Carpeta | Contenido |
|---|---|
| `apps/mobile` | App Flutter |
| `apps/dashboard` | Dashboard web (después) |
| `backend/src/obravision/api` | API, puerto 8000 |
| `backend/src/obravision/modules` | Módulos de negocio de la API |
| `backend/src/obravision/computer_vision` | Vision Worker, puerto 8001 |
| `backend/src/obravision/agents` | Agente de informes (al final) |
| `firmware` | ESP32-CAM y ESP32-S3 |
| `contracts` | JSON Schema compartidos entre equipos |

Dentro de `computer_vision`, `core` tiene contratos y reglas puras, `adapters` las implementaciones concretas,
`processors` las etapas sobre la imagen y `workers` los hilos.

## Backend

Requiere [uv](https://docs.astral.sh/uv/). Desde `backend/`:

```bash
cp ../.env.example ../.env
uv sync --extra vision
uv run pytest
uv run uvicorn obravision.api.main:app --port 8000
uv run uvicorn obravision.computer_vision.main:app --port 8001
```

Para que el teléfono llegue al notebook, agregar `--host 0.0.0.0` solo en una red privada.
