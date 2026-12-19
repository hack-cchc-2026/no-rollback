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

Para desarrollar solo la app no hace falta instalar el backend: basta con apuntar a la IP del equipo que lo ejecuta.

Requiere [uv](https://docs.astral.sh/uv/). El equipo que ejecuta el Vision Worker necesita además `ffmpeg` 7.1 o
superior para grabar (`brew install ffmpeg`). Por ahora solo graba en Mac; en Linux, usar `RECORDING_MODE=off`.
Desde `backend/`:

```bash
cp ../.env.example ../.env
uv sync --extra vision
uv run pytest
uv run uvicorn obravision.api.main:app --port 8000
uv run python -m obravision.computer_vision
```

### Base de datos

PostgreSQL 15 o superior, instalado en la máquina. La primera vez:

```bash
psql -d postgres -c "CREATE ROLE obravision LOGIN" -c "CREATE DATABASE obravision OWNER obravision"
uv run alembic upgrade head
uv run python -m obravision.database.seed
```

El último comando carga `seeds/default.json`: kits, dispositivos, proyectos con sectores y supervisores. Se puede
repetir: agrega o actualiza, nunca borra. Para otros datos, pasar la ruta de un archivo con el mismo formato. No
versionar nombres de personas reales.

Si tu PostgreSQL exige clave, agrégala en `DATABASE_URL`. Los modelos están en `modules/*/models.py`. Al cambiarlos,
generar la migración y revisarla antes de aplicarla:

```bash
uv run alembic revision --autogenerate -m "describe change"
uv run alembic upgrade head
```

Una migración ya integrada no se edita: se crea otra.

### Probar el video

Descargar antes los pesos (`backend/models/README.md`). En `.env`, `FRAME_SOURCE` acepta por ahora `usb` (webcam)
o `file` (con `VIDEO_FILE`). En macOS, la terminal necesita permiso de cámara.

```bash
curl -X POST localhost:8001/internal/processing/start -H 'Content-Type: application/json' -d '{"sessionId":"TEST-1"}'
open http://localhost:8001/preview/TEST-1
curl localhost:8001/internal/processing/status
curl -X POST localhost:8001/internal/processing/stop -H 'Content-Type: application/json' -d '{"sessionId":"TEST-1"}'
```

La app consume `http://<ip>:8001/streams/<sessionId>/processed` (MJPEG). Si se pierde la cámara, el video muestra
"SIN SENAL". `status` entrega FPS, latencia, frames descartados e incidencias.

Si a una persona le falta casco o chaleco por 3 segundos se crea una posible incidencia. Los tiempos se ajustan en la
sección `incidents` de `configs/vision/*.yaml`. Cada sesión queda en `storage/<sessionId>/`:

| Archivo | Contenido |
|---|---|
| `events.jsonl` | Inicio y término de cada incidencia (`contracts/detection-event.schema.json`) |
| `evidence/*.jpg` | Fotos con el rostro tapado |
| `recording.mp4` | Video con los rostros tapados y las detecciones marcadas, a 15 FPS |
| `summary.json` | Métricas al cerrar y tiempo con EPP, sin EPP y sin evidencia |

Con `RECORDING_MODE=off` no se graba; `raw` todavía no está disponible. Si la grabación falla, la inspección continúa y
`status` muestra `"recording": "FAILED"`. Si el proceso se corta, el video queda en `recording.partial.mp4`.

### API para la app

Los campos exactos y un formulario para probar están en `http://localhost:8000/docs`.

| Endpoint | Uso |
|---|---|
| `POST /api/inspections` | Crear con `kitId`, `project`, `sector` y `supervisor` |
| `GET /api/inspections` | Listar las más recientes (`limit`, `offset`) |
| `GET /api/inspections/{id}` | Ver estado, `streamUrl` y `videoUrl` |
| `POST /api/inspections/{id}/start` | Iniciar; desde aquí `streamUrl` entrega el video en vivo (MJPEG) |
| `POST /api/inspections/{id}/stop` | Finalizar; desde aquí `videoUrl` entrega la grabación (MP4), si existe |
| `GET /api/inspections/{id}/incidents` | Listar incidencias con sus `photoUrls` |
| `PATCH /api/incidents/{id}` | Revisar: `{"reviewStatus": "CONFIRMED"}`, `DISMISSED` o `PENDING` para deshacer |

- Usar las URL tal como llegan. No hay avisos en tiempo real: durante la inspección, consultar las incidencias cada
  pocos segundos.
- `startedMs` es el tiempo desde el inicio de la inspección y calza con la grabación: sirve para saltar a la incidencia.
- Cada kit admite una inspección activa a la vez; iniciar otra responde 409. Un 503 indica que falló el Vision Worker.
- Una inspección queda `PARTIAL` si el Vision Worker se cortó antes de finalizar.

Para que el teléfono llegue al notebook, iniciar la API y el Vision Worker con `--host 0.0.0.0`, solo en una red
privada: la API no tiene inicio de sesión. En Android hay que permitir HTTP sin cifrar (`usesCleartextTraffic`).
