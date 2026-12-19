# Endpoints pendientes para la app: recomendaciones con IA y extracción de observaciones

Versión 2, 2026-12-19. Escrita por el área `mobile` después de leer `backend/API.md` y el código de `develop`
(PR #14 a #22). La primera versión pedía también resúmenes, patrones, edición del informe y observaciones: **eso ya
existe y coincide con esta guía**, así que aquí solo queda lo que falta. Es una propuesta para conversar: lo que no
se pueda hacer o convenga distinto se ajusta aquí, y después se ajusta la maqueta.

Convenciones que seguimos de la API actual: JSON en `camelCase`, ids `uuid`, tiempos `*Ms` desde el inicio de la
inspección, trabajos largos con `202` y consulta (`generation` = `PENDING | RUNNING | DONE | FAILED`), errores
`404`, `409`, `422`, `503`.

## 1. Estado: qué cubre ya `develop`

| Necesidad de la app | Endpoint | Estado |
|---|---|---|
| Inspecciones, incidencias, revisión, video, `sync` | `/api/inspections…`, `PATCH /api/incidents/{id}` | Existe; integrado en la app |
| Borrador, corrección, gravedad y aprobación del informe | `POST/GET/PUT /api/inspections/{id}/report`, `POST …/report/approve` | Existe; la app aprueba solo en local (por integrar) |
| Observaciones con texto o audio, transcripción, reintento, audio | `/api/inspections/{id}/observations`, `PATCH /api/observations/{id}`, `/transcription`, `/api/audio/{id}` | Existe; por integrar |
| Fotos del teléfono con rostros tapados | `/api/inspections/{id}/photos`, `/api/photos/{id}` | Existe; por integrar |
| Reporte diario y semanal (conteos, horas, sectores, cumplimiento) | `GET /api/summaries` | Existe; por integrar |
| Patrones y mapa de calor | `GET /api/patterns` | Existe; por integrar |

La guía y el código coinciden en lo que revisamos (esquemas de `summaries`, rutas y reglas de `ppeTime`).

## 2. Lo que falta

### 2.1 Recomendaciones generadas por IA (prioridad alta)

Es lo que más valor da y lo que depende de Claude o GPT. El backend envía al modelo **solo agregados y referencias**,
como ya hace `report_writer`. Flutter nunca llama a esos servicios ni guarda claves.

Generar, con el mismo patrón que `/report`:

```
POST /api/recommendations/generation        # 202
{ "project": "Edificio A", "scope": "DAY" | "WEEK" | "INSPECTION", "date": "2026-12-18", "inspectionId": null }
GET  /api/recommendations/generation/{id}   # { generation, error, recommendations: [...] }
```

`409` si el período no terminó o ya hay una generación en curso. Para `WEEK` y `DAY` la entrada natural son los
mismos agregados de `/api/summaries` y `/api/patterns`.

Leer, editar, validar y descartar:

```
GET   /api/recommendations?project=&scope=&from=&to=&status=PENDING|VALIDATED|DISCARDED
GET   /api/recommendations/{id}
PATCH /api/recommendations/{id}     { "text": "…", "status": "VALIDATED" }
```

`RecommendationOut`:

```json
{
  "id": "…",
  "scope": "WEEK",
  "ppe": ["VEST", "HELMET"],
  "priority": "HIGH",
  "text": "Reforzar la verificación de chaleco reflectante en el reingreso de las 14:00 en Sector B · Acopio.",
  "originalText": "…",
  "status": "PENDING",
  "origin": "AI",
  "model": "claude-…",
  "promptVersion": "1",
  "generatedAt": "2026-12-18T20:00:00-03:00",
  "editedAt": null,
  "reviewedAt": null,
  "stats": { "vest": 9, "helmet": 2, "inspections": 4 },
  "sources": [
    { "kind": "INCIDENT", "refId": "…", "inspectionId": "…" },
    { "kind": "PHOTO", "refId": "…", "inspectionId": "…", "capturedMs": 244000 },
    { "kind": "VIDEO_MOMENT", "inspectionId": "…", "startMs": 244000, "endMs": 251000 },
    { "kind": "TRANSCRIPT_FRAGMENT", "refId": "<observationId>", "inspectionId": "…", "startMs": 3000, "endMs": 9500, "quote": "…" },
    { "kind": "PATTERN", "refId": "…" },
    { "kind": "INSPECTION", "refId": "…" }
  ],
  "requiresHumanReview": true
}
```

Reglas que pedimos (en línea con el `SYSTEM` del `report_writer`):

- **Toda recomendación cita fuentes que existen.** El backend valida los `refId` como hoy valida `incident_ref`. La
  app solo muestra "Basada en registros" si `sources` no está vacío.
- Texto en español, acción **preventiva concreta**; sin sanciones, sin afirmar cumplimiento normativo y sin nombrar
  ni insinuar personas (una recomendación tipo "insistir con una persona" se rechaza en la validación).
- `PATCH` guarda el `text` editado y conserva `originalText`; `status` pasa a `VALIDATED` o `DISCARDED` y fija
  `reviewedAt`. Una recomendación nunca se aplica sola.
- Plan semanal = conjunto de recomendaciones `scope=WEEK`. **Pregunta abierta:** ¿un `POST
  /api/recommendations/approval { project, scope, date }` o se valida una por una?

### 2.2 Extracción de observaciones desde la transcripción

Ya hay transcripción (Whisper). Falta estructurar el texto y poder citar un minuto del audio.

```
POST  /api/observations/{id}/extraction    # 202; requiere transcription = DONE
GET   /api/observations/{id}/extraction
PATCH /api/observations/{id}/extraction/items/{itemId}   { "status": "CONFIRMED|DISMISSED", "text": "…" }
```

```json
{
  "generation": "DONE",
  "items": [
    { "id": "…", "kind": "PPE_VEST", "count": 4, "sector": "Sector B · Acopio", "text": "4 sin chaleco",
      "fragment": { "startMs": 3000, "endMs": 9500 }, "status": "PENDING" },
    { "id": "…", "kind": "OTHER", "text": "Despejar pasillo de acceso en Sector B.",
      "fragment": { "startMs": 13000, "endMs": 16000 }, "status": "PENDING" }
  ],
  "suggestedActions": [{ "text": "Entregar chalecos reflectantes en garita de acopio.", "kind": "PPE_VEST" }]
}
```

- `PPE_*` es lo que el supervisor **dice** haber visto: la app lo muestra como "Observación del supervisor", nunca
  como detección de YOLO. `OTHER` queda como nota manual.
- Además, `ObservationOut` necesita `segments: [{ startMs, endMs, text }]` para saltar al minuto del audio.

### 2.3 Ajustes pequeños a lo existente

1. `PhotoOut` sin `incidentId` (el `POST` lo acepta). Hoy lo resolvemos con `photoUrls` de la incidencia.
2. Lista de incidencias de toda la obra con `from`, `to`, `sector`, `type`, `reviewStatus`, y filtros en
   `GET /api/inspections`. Hoy se pide inspección por inspección.
3. `sector` y `level` dentro de `IncidentOut`.
4. Incidencias manuales: la guía dice "registrarlas como observación". Nos sirve; lo anotamos como decisión.
5. `GET /api/projects` (o el nombre exacto del proyecto vigente): `summaries` y `patterns` exigen el nombre exacto.

## 3. Privacidad y límites (en toda respuesta)

- Sin identificación ni ranking de personas; sin reconocimiento facial ni sanciones automáticas.
- Nada de video ni fotos hacia el modelo de lenguaje: solo texto, conteos y referencias.
- Toda foto y video mostrado lleva rostros cubiertos.
- Toda incidencia y toda recomendación requiere revisión humana (`requiresHumanReview: true`).
- `UNKNOWN` o `unknownMs` nunca cuenta como cumplimiento.

## 4. Preguntas abiertas

1. ¿Qué proveedor (Claude o GPT) y qué tope de costo o frecuencia tendrá la generación de recomendaciones?
2. ¿Aprobación del plan semanal en un paso o por recomendación?
3. ¿La extracción de observaciones entra en este MVP o la dejamos simulada en la app?
4. ¿Nos dan las recomendaciones en el mismo `POST …/report` cuando el alcance es una inspección, o siempre aparte?
