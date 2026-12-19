# Propuesta de endpoints para reportes, patrones, recomendaciones y observaciones

Documento para el equipo de backend. Lo escribe el área `mobile` (ObraVision) el 2026-12-19 después de revisar
`origin/develop` (PR #12, #14 y #15). Es una **propuesta para conversar**: lo que no se pueda hacer o convenga
hacer distinto se ajusta aquí y después se ajusta la maqueta. Hasta entonces la app usa datos de ejemplo con
**exactamente estas formas**, de modo que cambiar a la API real no toque las pantallas.

Convenciones que seguimos de la API actual: JSON en `camelCase`, ids `uuid`, fechas ISO 8601 en UTC, tiempos de
video en milisegundos desde el inicio de la inspección, trabajos largos con `202` y consulta (`generation` =
`PENDING | RUNNING | DONE | FAILED`, como en `/report`), errores `404`, `409`, `422`, `503` con mensaje en español.

## 1. Qué usamos hoy sin pedir nada nuevo

| Necesidad de la app | Endpoint existente | Estado |
|---|---|---|
| Inspecciones, incidencias, revisión | `/api/inspections`, `/incidents`, `PATCH /api/incidents/{id}` | Integrado en la app |
| Borrador de informe por inspección | `POST` y `GET /api/inspections/{id}/report` | Integrado en la app |
| Observaciones con texto o audio `.m4a` | `POST` y `GET /api/inspections/{id}/observations`, `PATCH /api/observations/{id}`, `POST /api/observations/{id}/transcription`, `GET /api/audio/{id}` | Por integrar (fase 6 de la app) |
| Fotos con rostros tapados | `POST` y `GET /api/inspections/{id}/photos`, `GET /api/photos/{id}` | Por integrar |

Ajustes pequeños a lo existente que nos ahorran trabajo:

1. **`PhotoOut` no devuelve `incidentId`**, aunque el `POST` lo acepta. Sin él no podemos mostrar la foto junto a su
   incidencia (solo vía `IncidentOut.photoUrls`).
2. **`ObservationOut` con segmentos de la transcripción**: `segments: [{startMs, endMs, text}]`. Permite que una
   recomendación cite un fragmento y que la app salte a ese minuto del audio.
3. **`GET /api/inspections` con filtros** `from`, `to`, `sector`, `status` (hoy solo `limit` y `offset`).
4. **`GET /api/incidents` a nivel de obra** con `from`, `to`, `sector`, `type`, `reviewStatus`. Hoy hay que pedir las
   incidencias inspección por inspección; para el reporte de una semana serían decenas de llamadas.
5. **`sector` y `level` en `IncidentOut`** (hoy solo están en la inspección) para agrupar sin cruzar tablas.
6. **Editar y aprobar el informe**: `PATCH /api/reports/{id}/items/{itemId}` (texto, descartar) y
   `POST /api/reports/{id}/approval`. Hoy la aprobación es solo local y se pierde al cambiar de teléfono.

## 2. Resúmenes por período (reporte diario y semanal)

Los números los calcula el backend con SQL, **no un modelo de lenguaje**. Así son reproducibles y auditables.

```
GET /api/summaries?period=DAY&date=2026-12-18&project=Torre%20Costanera&sector=&ppe=
GET /api/summaries?period=WEEK&date=2026-12-18        # la semana (lun–sáb) que contiene la fecha
```

Respuesta `PeriodSummaryOut`:

```json
{
  "period": "DAY",
  "from": "2026-12-18T00:00:00Z",
  "to": "2026-12-18T23:59:59Z",
  "project": "Torre Costanera",
  "inspections": { "count": 12, "totalDurationMs": 15120000 },
  "incidents": { "POSSIBLE_MISSING_HELMET": 2, "POSSIBLE_MISSING_VEST": 4 },
  "previous": { "POSSIBLE_MISSING_HELMET": 3, "POSSIBLE_MISSING_VEST": 2 },
  "byHour": [{ "hour": 12, "helmet": 1, "vest": 2 }, { "hour": 14, "helmet": 0, "vest": 2 }],
  "bySector": [{ "sector": "Sector B · Acopio", "helmet": 0, "vest": 4 }],
  "byDay": [{ "date": "2026-12-14", "helmet": 1, "vest": 3 }],
  "ppeTime": { "compliantMs": 0, "nonCompliantMs": 0, "unknownMs": 0 },
  "inspectionsWithFindings": ["<inspectionId>", "<inspectionId>"],
  "review": { "pending": 5, "confirmed": 1, "dismissed": 0 }
}
```

Notas:

- **Cumplimiento.** La maqueta muestra "Cumplimiento EPP 93%". Proponemos que lo entregue el backend a partir de
  `ppeTime` y que `unknownMs` se muestre aparte como "sin evidencia", **nunca sumado como cumplimiento** (regla de
  `CLAUDE.md`). Si el dato por período no existe, la app oculta esa tarjeta en vez de inventarla.
- `byDay` solo para `WEEK`; `byHour` y `bySector` para ambos.
- Solo se cuentan incidencias; las confirmadas, pendientes y descartadas se informan en `review` y el filtro
  `reviewStatus` (por defecto sin descartadas).

## 3. Patrones de seguridad y mapa de calor

También deterministas. Agrupan por **hora, día, sector y tipo de EPP. Nunca por persona**: `trackId` no se expone ni
se usa para contar personas.

```
GET /api/patterns?from=2026-11-19&to=2026-12-18&sector=&ppe=HELMET|VEST
```

```json
{
  "heatmap": [{ "weekday": 3, "hour": 14, "sector": "Sector B · Acopio", "type": "POSSIBLE_MISSING_VEST", "count": 6 }],
  "patterns": [
    {
      "id": "…",
      "type": "POSSIBLE_MISSING_VEST",
      "sector": "Sector B · Acopio",
      "weekdays": [1, 2, 3, 4, 5],
      "fromHour": 14, "toHour": 15.5,
      "cases": 9,
      "shareOfType": 0.53,
      "trendVsPrevious": 0.18,
      "sampleIncidentIds": ["…"]
    }
  ]
}
```

Criterio de "patrón" (para acordar): al menos N casos (propuesta N=5) del mismo tipo y sector dentro de una ventana
de 90 minutos en 3 o más días distintos. El umbral lo decide el backend y va en la respuesta (`thresholds`).

## 4. Recomendaciones generadas por IA

El backend envía a Claude o GPT **solo agregados y referencias**, como ya hace `report_writer`. Flutter nunca llama
a esos servicios ni guarda claves.

### 4.1 Generar

```
POST /api/recommendations/generation        # 202
{ "scope": "DAY" | "WEEK" | "INSPECTION", "date": "2026-12-18", "inspectionId": null }
GET  /api/recommendations/generation/{id}   # { generation, error, recommendations: [...] }
```

Mismo patrón asíncrono que `/report`. `409` si el período no terminó o ya hay una generación en curso.

### 4.2 Leer, editar, validar, descartar

```
GET   /api/recommendations?scope=&from=&to=&status=PENDING|VALIDATED|DISCARDED
GET   /api/recommendations/{id}
PATCH /api/recommendations/{id}     { "text": "…", "status": "VALIDATED" }
```

`RecommendationOut`:

```json
{
  "id": "…",
  "code": "R-04",
  "scope": "WEEK",
  "category": "PPE",
  "ppe": ["VEST", "HELMET"],
  "priority": "HIGH",
  "text": "Reforzar la verificación de chaleco reflectante en el reingreso de las 14:00 en Sector B · Acopio.",
  "originalText": "…",
  "status": "PENDING",
  "origin": "AI",
  "model": "claude-…",
  "promptVersion": "1",
  "generatedAt": "2026-12-18T20:00:00Z",
  "editedAt": null,
  "reviewedAt": null,
  "stats": { "vest": 9, "helmet": 2, "inspections": 4 },
  "sources": [
    { "kind": "INCIDENT",   "refId": "…", "inspectionId": "…" },
    { "kind": "PHOTO",      "refId": "…", "inspectionId": "…", "capturedMs": 244000 },
    { "kind": "VIDEO_MOMENT", "inspectionId": "…", "startMs": 244000, "endMs": 251000 },
    { "kind": "TRANSCRIPT_FRAGMENT", "refId": "<observationId>", "inspectionId": "…", "startMs": 3000, "endMs": 9500, "quote": "…" },
    { "kind": "PATTERN",    "refId": "…" },
    { "kind": "INSPECTION", "refId": "…" }
  ],
  "requiresHumanReview": true
}
```

Reglas que pedimos al backend (en línea con las del `report_writer`):

- **Toda recomendación cita fuentes que existen** (el backend valida los `refId` como hoy valida `incident_ref`) y
  la app solo muestra "Basada en registros" si `sources` no está vacío.
- Texto en español, acción **preventiva concreta**; sin sanciones, sin afirmar cumplimiento normativo, sin nombrar
  ni insinuar personas. Una recomendación del tipo "insistir con una persona" se rechaza en la validación.
- `PATCH` guarda `text` editado y conserva `originalText`; `status` pasa a `VALIDATED` o `DISCARDED` y fija
  `reviewedAt`. Una recomendación nunca se aplica sola.
- Plan semanal: es el conjunto de recomendaciones `scope=WEEK`. Para "Aprobar plan semanal" bastaría
  `PATCH` de cada una, o un `POST /api/recommendations/approval { "scope": "WEEK", "date": "…" }` si prefieren un
  solo paso. **Pregunta abierta.**

## 5. Extracción de observaciones desde la transcripción

Ya existe transcripción (Whisper). Falta convertir el texto en observaciones estructuradas.

```
POST /api/observations/{id}/extraction     # 202; requiere transcription = DONE
GET  /api/observations/{id}/extraction
PATCH /api/observations/{id}/extraction/items/{itemId}   { "status": "CONFIRMED|DISMISSED", "text": "…" }
```

```json
{
  "generation": "DONE",
  "items": [
    { "id": "…", "kind": "PPE_VEST", "count": 4, "atMs": 3000, "sector": "Sector B · Acopio",
      "text": "4 sin chaleco", "fragment": { "startMs": 3000, "endMs": 9500 }, "status": "PENDING" },
    { "id": "…", "kind": "PPE_HELMET", "count": 1, "sector": "Nivel 3", "text": "1 sin casco",
      "fragment": { "startMs": 9500, "endMs": 12000 }, "status": "PENDING" },
    { "id": "…", "kind": "OTHER", "text": "Despejar pasillo de acceso en Sector B.",
      "fragment": { "startMs": 13000, "endMs": 16000 }, "status": "PENDING" }
  ],
  "suggestedActions": [{ "text": "Entregar chalecos reflectantes en garita de acopio.", "kind": "PPE_VEST" }]
}
```

- `PPE_*` es lo que el supervisor **dice** haber visto. La app lo muestra como "Observación del supervisor", **nunca
  como detección automática** ni como incidencia de YOLO. `OTHER` queda como nota manual.
- Un ítem confirmado puede convertirse en incidencia manual (`source=MANUAL`). Esa conversión la pedimos aparte
  para no mezclarla con las incidencias de visión: `POST /api/inspections/{id}/incidents` (manual) queda como
  **pregunta abierta**.
- Si no se puede hacer ahora, la app mantiene la extracción simulada y marcada "Simulado".

## 6. Privacidad y límites (lo que no debe pasar en ninguna respuesta)

- Sin identificación ni ranking de personas; sin reconocimiento facial; sin sanciones automáticas.
- Nada de video ni fotos hacia el modelo de lenguaje: solo texto, conteos y referencias.
- Toda foto y todo video que la app muestre debe tener rostros cubiertos (las fotos subidas ya los cubren).
- Toda incidencia y toda recomendación requiere revisión humana (`requiresHumanReview: true`).
- `UNKNOWN` o `unknownMs` nunca cuenta como cumplimiento.
- El audio se graba solo con aviso y consentimiento visibles en la app.

## 7. Prioridad sugerida

| Prioridad | Qué | Por qué |
|---|---|---|
| P0 | Ajustes 1 a 5 de la sección 1 | Permiten calcular reporte y patrones reales hoy, sin endpoints nuevos |
| P1 | `GET /api/summaries` y `GET /api/patterns` | Reporte diario, semanal, gráficos y mapa de calor reales |
| P2 | Recomendaciones (generar, listar, `PATCH`) | Es lo que más valor aporta y lo que depende de Claude o GPT |
| P3 | Extracción de observaciones | Se puede dejar simulada |
| P3 | Editar y aprobar el informe (ajuste 6) | Hoy la aprobación es local |

## 8. Preguntas abiertas

1. ¿Los resúmenes y patrones se calculan en el backend o prefieren que la app los calcule con
   `GET /api/incidents` (ajuste 4)? Con el ajuste 4 la app puede hacerlo, pero los números quedarían duplicados.
2. ¿`ppeTime` existe por inspección y por período? ¿Cómo definen "cumplimiento"?
3. ¿Qué proveedor (Claude o GPT) y qué tope de costo o frecuencia tendrá la generación de recomendaciones?
4. ¿La semana laboral es lunes a sábado (seis días)? ¿Zona horaria de los períodos?
5. ¿Habrá endpoint de incidencias manuales (sección 5) o las observaciones quedan solo como texto?
6. ¿Un solo paso para aprobar el plan semanal o una aprobación por recomendación?
