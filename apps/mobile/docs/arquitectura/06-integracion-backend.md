# 6. Integración con el backend

> **Estado (2026-12-19):** con `DATA_SOURCE=remote` la app ya usa la API para **inspecciones**, **incidencias de
> visión** y el **borrador del informe**. Está probado con un servidor falso (`MockClient`) y **no contra el servidor
> real**, que no estaba alcanzable. Lo que no tiene endpoint sigue en el teléfono. Pendiente: fotos de incidencias,
> video grabado y usar `streamUrl`.

## Cómo está conectado

```mermaid
flowchart LR
    UI["Pantallas"] --> Prov["repository_providers.dart"]
    Prov --> RI["RemoteInspectionRepository"]
    Prov --> RN["RemoteIncidentRepository"]
    Prov --> RR["RemoteReportRepository"]
    RI & RN & RR --> Api["ApiClient<br/>(http, errores en español)"]
    Api --> Srv["API FastAPI :8000"]
    RI & RN & RR --> Loc["Base local<br/>(local_db, sin datos de demo)"]
    Loc --> Mix["Observaciones, evidencia, acciones,<br/>hallazgos manuales, resolución,<br/>decisiones del informe y aprobación"]
```

| Pieza | Qué hace | Qué guarda en el teléfono |
|---|---|---|
| `RemoteInspectionRepository` | Crea (`POST` + `start`), lista, detalla y finaliza (`stop`) | Observaciones, evidencia y acciones; copia de cada inspección leída |
| `RemoteIncidentRepository` | Lista por inspección y global (las 10 más recientes); la revisión humana va por `PATCH` | Resolución, nota, acción correctiva, hallazgos manuales |
| `RemoteReportRepository` | `POST` y sondeo de `GET` cada 2 s hasta `DONE` o `FAILED` (límite de 120 s) | Decisión por hallazgo, resumen editado, aprobación |

**Reglas de mapeo (D-035):** casco falta = crítica y chaleco = advertencia; `CONFIRMED` = "en curso", `DISMISSED` =
resuelta, `PENDING` = pendiente; "Resolver" confirma en el servidor y marca resuelta en el teléfono; la hora de una
incidencia es el inicio de la inspección más `startedMs`; el nombre de la inspección es "proyecto · sector"; el
`kitId` sale de `KIT_ID` (por defecto `OV-KIT-001`) hasta que exista el QR. La pausa no existe en el servidor y la app
avisa con un mensaje.

Cómo probar contra un servidor real:

```bash
flutter run --dart-define=DATA_SOURCE=remote --dart-define=API_BASE_URL=http://<ip>:8000 --dart-define=KIT_ID=<kit>
```

Este documento deja claro qué endpoints existen, cuáles cubren cada función de la app y qué falta decidir.

**Fuente de esta lista:** el código de `backend/` en `origin/develop` (commit `413a4ed`, PR #12 integrado) y la
documentación OpenAPI del servidor local de un compañero, consultada solo con lecturas (`GET`) el 2026-12-19. Cuando
el backend cambie, esta tabla se vuelve a generar desde `backend/src/obravision/api/routes/`.

## Servicios

| Servicio | Puerto | Para qué | Autenticación |
|---|---|---|---|
| API (FastAPI) | 8000 | Inspecciones, incidencias, fotos, video grabado, informe | Ninguna por ahora |
| Vision Worker | 8001 | Video en vivo procesado (MJPEG) | Ninguna por ahora |

## Endpoints disponibles

| Método | Ruta | Qué hace | Respuestas relevantes |
|---|---|---|---|
| GET | `/health` | Comprueba que la API vive | 200 |
| POST | `/api/inspections` | Crea una inspección (`kitId`, `project`, `sector`, `supervisor`) | 201; 404 si el `kitId` no existe |
| GET | `/api/inspections` | Lista las inspecciones recientes (`limit` 1 a 100, `offset`) | 200 |
| GET | `/api/inspections/{id}` | Detalle de una inspección | 200, 404 |
| POST | `/api/inspections/{id}/start` | Inicia la inspección (arranca el Vision Worker) | 200, 409 (kit ocupado), 503 (worker apagado) |
| POST | `/api/inspections/{id}/stop` | Finaliza la inspección | 200, 409 |
| GET | `/api/inspections/{id}/video` | Descarga el MP4 grabado (solo tras finalizar) | 200, 404 |
| GET | `/api/inspections/{id}/incidents` | Lista las incidencias de la inspección | 200 |
| PATCH | `/api/incidents/{id}` | Revisión humana: `PENDING`, `CONFIRMED`, `DISMISSED` | 200, 404 |
| GET | `/api/photos/{mediaId}` | Descarga la foto de una incidencia | 200, 404 |
| POST | `/api/inspections/{id}/report` | Pide generar el borrador (lo escribe un agente con Claude en segundo plano) | **202**, 404, 409 |
| GET | `/api/inspections/{id}/report` | Consulta el estado y el borrador | 200, 404 |
| POST | `/internal/events/incident` | Evento del worker a la API. **Solo local**, la app no lo usa | 204 |

Además, el video en vivo: `GET http://<ip>:8001/streams/{id}/processed` (MJPEG). La inspección devuelve `streamUrl`
(solo mientras corre) y `videoUrl` (solo al terminar); la app debería usarlos en lugar de armar la URL a mano.

### Cómo es una inspección en el backend

```mermaid
stateDiagram-v2
    [*] --> CREATED: POST /api/inspections
    CREATED --> STARTING: POST .../start
    FAILED --> STARTING: POST .../start (se puede reintentar)
    STARTING --> ACTIVE: el worker arrancó
    STARTING --> FAILED: el worker no arrancó
    ACTIVE --> FINALIZING: POST .../stop
    DEGRADED --> FINALIZING: POST .../stop
    FINALIZING --> FINISHED: cierre completo
    FINALIZING --> PARTIAL: cierre incompleto
    FINISHED --> [*]
    PARTIAL --> [*]
```

`DEGRADED` existe en el modelo y cuenta como "en curso", pero hoy **ningún código lo asigna**. Solo se puede iniciar
desde `CREATED` o `FAILED` y detener desde `ACTIVE` o `DEGRADED`; cualquier otro caso responde 409.

### Cómo es el informe en el backend

`POST .../report` responde **202** y escribe el borrador en segundo plano. La app debe **consultar con `GET` hasta que
`generation` sea `DONE` o `FAILED`**. `ReportState` trae `generation` (`PENDING`, `RUNNING`, `DONE`, `FAILED`), `error`
y `report` (título, resumen, `status` `DRAFT`/`APPROVED`, `version`, `approvedAt` e ítems). Cada ítem tiene
`incidentId`, `position`, `description`, `recommendation` y `source` (`AI` o `HUMAN`).

## Qué función de la app cubre cada endpoint

| Función de la app | Endpoint que la cubre | Cobertura |
|---|---|---|
| Crear inspección | `POST /api/inspections` | Parcial: pide `kitId` y `supervisor`, la app pide nombre, proyecto, sector y nivel |
| Iniciar y finalizar | `POST .../start`, `POST .../stop` | Sí |
| **Pausar y reanudar** | — | **No existe** |
| Video en vivo | MJPEG del worker (`streamUrl`) | Sí |
| Lista de inspecciones, historial | `GET /api/inspections` | Parcial: `limit` (1 a 100, por defecto 20) y `offset`, sin filtros |
| Incidencias de una inspección | `GET .../incidents` | Sí, **solo de visión** |
| Foto de la incidencia | `GET /api/photos/{id}` | Sí |
| Revisión de la incidencia | `PATCH /api/incidents/{id}` | Distinto modelo de estados (ver abajo) |
| Video grabado | `GET .../video` | Sí; la app aún no lo reproduce desde el servidor |
| Generar borrador del informe | `POST` y `GET .../report` | Sí |
| **Editar el resumen y los hallazgos** | — | **No existe** |
| **Aprobar el informe** | — | **No existe** (el modelo ya tiene `APPROVED`, falta la ruta) |
| Hallazgos manuales | — | No existe |
| Fotos y video del teléfono | — | No existe (y el video del teléfono no debe subirse, D-020) |
| Observaciones de voz y agente del asistente | — | No existe |
| Perfil del supervisor, kit y dispositivos | — | No existe |
| Listado de alertas global | — | Solo por inspección |

## Diferencias de modelo que hay que resolver

| Tema | En la app hoy | En el backend | Propuesta |
|---|---|---|---|
| Estado de la incidencia | `pending`, `inProgress`, `resolved` | `PENDING`, `CONFIRMED`, `DISMISSED` | Mapear `resolved` → `CONFIRMED` y agregar el botón "Descartar" donde corresponda; son conceptos distintos (revisar vs resolver) y conviene hablarlo con quien lleva la API |
| Estados de la inspección | `active`, `paused`, `finished` | 8 estados (`CREATED` … `FAILED`) | Traducir en el repositorio: `ACTIVE` y `DEGRADED` → activa; `FINISHED` y `PARTIAL` → finalizada; `FAILED` → error |
| Tipos de incidencia | 5 (casco, chaleco, baranda, tablero, otro) | Solo casco y chaleco | Lo demás queda como hallazgo manual local (D-018) |
| Hallazgos del informe | `Finding` con decisión confirmar/descartar | `ReportItem` sin decisión | Ver preguntas abiertas |
| Identificadores | Texto (`INS-0042`) | UUID | Cambiar los modelos a `String` UUID sin lógica sobre su forma |
| Campos en JSON | `camelCase` | `camelCase` (alias) | Sin conflicto |

## Plan de integración propuesto

```mermaid
flowchart TD
    P1["1. Cliente HTTP base<br/>http + AppFailure<br/>errores 404, 409, 503, sin red"] --> P2["2. HttpInspectionRepository<br/>crear, iniciar, detener, listar, detalle"]
    P2 --> P3["3. HttpIncidentRepository<br/>lista por inspección, foto, revisión"]
    P3 --> P4["4. HttpReportRepository<br/>POST + sondeo del GET hasta DONE o FAILED"]
    P4 --> P5["5. Video en vivo<br/>usar streamUrl de la inspección"]
    P5 --> P6["6. Repositorio mixto<br/>lo que falta en el backend sigue simulado<br/>y marcado como tal"]
    P6 --> P7["7. Pruebas con servidor falso<br/>y prueba real en el teléfono"]
```

**Principios**

- La conexión se hace **detrás de las interfaces existentes**: las pantallas no cambian (D-010).
- Lo que el backend aún no ofrece (pausar, aprobar, editar, hallazgos manuales) sigue en local y **marcado como
  simulado**. No se presenta como guardado en el servidor.
- Se pasa de datos simulados a reales con una variable (`DATA_SOURCE=remote`), así la demostración sin servidor sigue
  funcionando.
- Errores con mensaje claro: 409 ("el kit ya está en uso"), 503 ("el servidor de visión no está disponible"),
  404 y falta de red.
- Hay que **no** escribir en el servidor de un compañero durante las pruebas sin avisar: crear una inspección guarda
  datos en su base.

## Preguntas abiertas para el equipo de backend

1. ¿Habrá endpoint para **editar y aprobar** el informe? (`PATCH`/`POST .../approve`)
2. ¿Qué `kitId` existen en la base y se pueden usar para probar? El QR contiene ese código.
3. ¿El Vision Worker (puerto 8001) se levantará con `--host 0.0.0.0` y el cortafuegos abierto para que el teléfono lo
   alcance?
4. ¿El teléfono y el servidor estarán en la misma red Wi‑Fi durante la demo?
5. ¿Habrá **pausa**, o la app la oculta?
6. ¿Incidencias manuales, evidencia del teléfono y observaciones tendrán endpoint, o se quedan locales?
7. ¿Se agregarán filtros (por fecha o estado) a `GET /api/inspections`? Hoy solo tiene `limit` y `offset`.
8. ¿Qué modelo usa el agente de informes y qué credenciales necesita? (El PR #12 agrega la variable
   `ANTHROPIC_API_KEY` y `report_model`; nunca se versionan claves.)
