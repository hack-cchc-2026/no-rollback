# API para la app

Guía para integrar la app. Los campos exactos y un formulario para probar están en `http://<ip>:8000/docs`.

## Conexión

| Servicio | Dirección |
|---|---|
| API | `http://<ip>:8000` |
| Video en vivo | `http://<ip>:8001/streams/<id>/processed`; usar el `streamUrl` que entrega la API |

- `<ip>` es la del notebook en la red local y puede cambiar: dejarla configurable.
- No hay inicio de sesión: usar solo en una red privada. En Android hay que permitir HTTP sin cifrar
  (`usesCleartextTraffic`).
- En el servidor, iniciar la API y el Vision Worker con `--host 0.0.0.0`.

## Reglas generales

- JSON en `camelCase`, ids UUID y fechas ISO 8601 con zona horaria. En Dart: `DateTime.parse(x).toLocal()`.
- Los campos terminados en `Ms` son milisegundos. `startedMs`, `endedMs` y `capturedMs` se cuentan desde el inicio de la
  inspección y calzan con la grabación.
- Usar las URL (`streamUrl`, `videoUrl`, `photoUrls`, `audioUrl`, `url`) tal como llegan.
- No hay avisos en tiempo real: consultar cada pocos segundos lo que esté en curso.
- Ignorar los campos desconocidos: se pueden agregar otros.

### Errores

| Código | Significado | Qué hacer |
|---|---|---|
| 404 | No existe | |
| 409 | El estado actual no lo permite | Volver a leer y mostrar el motivo |
| 413 | Archivo de más de 25 MB | |
| 422 | Datos inválidos | Corregir la solicitud |
| 503 | El Vision Worker o la cámara no responden | Permitir reintentar |

El motivo viene en `detail`. Es un texto en inglés, o una lista (`[{"loc": [...], "msg": "..."}]`) cuando falla la
validación de un campo. Para el usuario, traducir según el código.

## Flujo de una inspección

1. `POST /api/inspections` y luego `POST /api/inspections/{id}/start`.
2. Mostrar `streamUrl` y consultar las incidencias cada 2 a 5 segundos. Subir observaciones, audios y fotos.
3. `POST /api/inspections/{id}/stop`. Desde aquí existe `videoUrl` y se transcriben los audios.
4. Confirmar o descartar cada incidencia.
5. `POST /api/inspections/{id}/report` y consultar hasta que termine.
6. Corregir, poner la gravedad y aprobar.

## Inspecciones

| Endpoint | Uso |
|---|---|
| `POST /api/inspections` | Crear |
| `GET /api/inspections?limit=20&offset=0` | Listar, primero las más recientes (`limit` hasta 100) |
| `GET /api/inspections/{id}` | Ver una |
| `POST /api/inspections/{id}/start` | Iniciar, con la cámara elegida. Puede tardar varios segundos en abrir la cámara: esperar al menos 25 s |
| `POST /api/inspections/{id}/stop` | Finalizar. También esperar al menos 25 s |
| `GET /api/inspections/{id}/video` | Grabación MP4; permite saltar a un momento |
| `POST /api/inspections/{id}/sync` | Recuperar incidencias, cumplimiento y video que no llegaron a la base. Se puede repetir |

```json
{ "kitId": "OV-KIT-001", "project": "Edificio A", "sector": "Piso 2", "supervisor": "Nombre" }
```

El proyecto, el sector y el supervisor se crean si no existen. `kitId` debe existir.

`start` acepta un cuerpo opcional para elegir la cámara de esa inspección:

```json
{ "source": "esp32" }
```

| `source` | Cámara |
|---|---|
| `esp32` | La del casco, en la dirección `CAMERA_URL` del servidor |
| `push` | Otro teléfono con `http://<ip>:8001/camera` abierto en Chrome. La inspección inicia aunque todavía no envíe video |
| Sin `source` | La configurada en el servidor |

Si la cámara del casco no responde, `start` entrega 503 y la inspección queda `FAILED`: se puede repetir `start` con la
otra cámara. Con la inspección en curso no se cambia de cámara: hay que finalizarla y crear otra.

Respuesta de todos, salvo el video y `sync`:

```json
{
  "id": "…", "kitId": "OV-KIT-001", "project": "Edificio A", "sector": "Piso 2", "supervisor": "Nombre",
  "status": "ACTIVE",
  "createdAt": "2026-12-19T10:00:00-03:00", "startedAt": "2026-12-19T10:00:05-03:00", "endedAt": null,
  "streamUrl": "http://<ip>:8001/streams/…/processed",
  "videoUrl": null
}
```

| `status` | Significado |
|---|---|
| `CREATED` | Creada, sin iniciar |
| `STARTING` | Abriendo la cámara |
| `ACTIVE` | En curso; `streamUrl` disponible |
| `FINISHED` | Terminada; `videoUrl` disponible si se grabó |
| `PARTIAL` | Terminada, pero el video se cortó antes |
| `FAILED` | No se pudo iniciar; se puede volver a llamar a `start` |

`DEGRADED` y `FINALIZING` están reservados: tratarlos como en curso.

- `start` y `stop` se pueden repetir sin efectos extra. Cada kit admite una sola inspección activa: iniciar otra da 409.
- El video en vivo es MJPEG con los rostros tapados. Si se pierde la cámara, muestra "SIN SENAL" y se reconecta solo.
- `sync` responde `{"recoveredIncidents": 2, "unreadableEvents": 0}`. `stop` ya lo hace solo.

## Incidencias

| Endpoint | Uso |
|---|---|
| `GET /api/inspections/{id}/incidents` | Listar, en orden de aparición |
| `PATCH /api/incidents/{id}` | Revisar: `{"reviewStatus": "CONFIRMED"}`, `"DISMISSED"`, o `"PENDING"` para deshacer |
| `GET /api/photos/{id}` | Foto JPEG con los rostros tapados |

```json
{
  "id": "…", "inspectionId": "…",
  "type": "POSSIBLE_MISSING_HELMET", "typeName": "Posible falta de casco",
  "trackId": 1, "startedMs": 174686, "endedMs": 205499, "confidence": 0.79,
  "reviewStatus": "PENDING", "reviewedAt": null,
  "photoUrls": ["http://<ip>:8000/api/photos/…", "http://<ip>:8000/api/photos/…"]
}
```

- `type` es `POSSIBLE_MISSING_HELMET`, `POSSIBLE_MISSING_VEST` o `POSSIBLE_MISSING_HELMET_AND_VEST`. Para el título, usar
  `typeName`: así se muestran bien los tipos que se agreguen después.
- Hay una incidencia por persona. Puede pasar de un elemento a ambos si luego falta el otro; si ya se revisó, no cambia.
- `endedMs` es `null` mientras sigue abierta.
- `photoUrls` trae primero el recorte de la persona y luego la escena completa con solo ella marcada. Después van las del
  teléfono. Puede venir vacía: mostrar un aviso y dejar que el supervisor decida con el video.
- `trackId` es un seguimiento temporal: no mostrarlo ni usarlo para contar personas.
- Hablar de "posibles incidencias", nunca de infracciones ni de cantidad de trabajadores.
- No existe la gravedad en la incidencia: la pone el supervisor en el informe.
- Si la falta vuelve antes de 30 segundos, es la misma incidencia. Por eso `endedMs` llega 30 segundos después de la última
  vez, o al finalizar la inspección.

## Observaciones y audio

| Endpoint | Uso |
|---|---|
| `POST /api/inspections/{id}/observations` | Crear, como `multipart/form-data` |
| `GET /api/inspections/{id}/observations` | Listar |
| `PATCH /api/observations/{id}` | Corregir el texto: `{"text": "…"}` |
| `POST /api/observations/{id}/transcription` | Transcribir un audio que quedó `FAILED` o sin transcribir (202) |
| `GET /api/audio/{id}` | Escuchar el audio |

Campos del `POST`: `text` (hasta 5000 caracteres), `audio` (`.m4a`) y `durationMs`. Enviar `text`, `audio` o ambos.

```dart
final request = http.MultipartRequest('POST', Uri.parse('$api/api/inspections/$id/observations'))
  ..fields['durationMs'] = '${duration.inMilliseconds}'
  ..files.add(await http.MultipartFile.fromPath('audio', path));
final response = await http.Response.fromStream(await request.send());
```

```json
{
  "id": "…", "inspectionId": "…", "text": null, "createdAt": "2026-12-19T10:04:00-03:00",
  "audioUrl": "http://<ip>:8000/api/audio/…", "audioDurationMs": 4200,
  "transcription": "PENDING", "transcriptionError": null
}
```

| `transcription` | `text` | Qué mostrar |
|---|---|---|
| `null` | Lo que escribió el supervisor | El texto. No hay audio |
| `PENDING`, `RUNNING` | Lo escrito, o `null` | El texto y "Transcribiendo". Espera a que no haya una inspección activa |
| `DONE` | Lo escrito más la transcripción | El texto, editable. Es `null` si no escribió nada y no se oyó voz |
| `FAILED` | Lo escrito, o `null` | El texto, `transcriptionError` (en español) y un botón para reintentar |

El audio siempre se transcribe. Si también hay texto escrito, se conserva y la transcripción se agrega al final, en otro
párrafo: `Transcripción del audio: …`.

## Fotos del teléfono

| Endpoint | Uso |
|---|---|
| `POST /api/inspections/{id}/photos` | Subir, como `multipart/form-data`: `photo` (JPEG o PNG) e `incidentId` opcional |
| `GET /api/inspections/{id}/photos` | Listar todas, también las automáticas |

```json
{ "id": "…", "inspectionId": "…", "source": "APP", "capturedMs": 10725, "createdAt": "…", "url": "http://<ip>:8000/api/photos/…" }
```

- `source` es `APP` (teléfono) o `VISION` (automática). `capturedMs` es `null` si no había una inspección en curso.
- El servidor tapa los rostros antes de guardar. Con **503 no se guardó nada**: conservar la foto y reintentar.
- Con `incidentId`, la foto también aparece en el `photoUrls` de esa incidencia.

## Informe

| Endpoint | Uso |
|---|---|
| `POST /api/inspections/{id}/report` | Generar el borrador (202). La inspección debe haber terminado |
| `GET /api/inspections/{id}/report` | Ver el estado y el informe. 404 si nunca se generó |
| `PUT /api/inspections/{id}/report` | Guardar las correcciones |
| `POST /api/inspections/{id}/report/approve` | Aprobar: `{"version": 3}` |

Todos responden lo mismo. Después de generar, consultar cada 2 o 3 segundos hasta que `generation` sea `DONE` o
`FAILED`; suele tardar entre 10 y 40 segundos.

```json
{
  "generation": "DONE",
  "error": null,
  "report": {
    "id": "…", "title": "…", "summary": "…", "supervisorNotes": null,
    "status": "DRAFT", "version": 3, "approvedAt": null,
    "items": [
      {
        "id": "…", "incidentId": "…", "position": 1,
        "description": "Posible falta de casco entre 1:05 y 1:32.",
        "recommendation": "Verificar el uso de casco al ingresar al sector.",
        "severity": null, "source": "AI"
      }
    ]
  }
}
```

- `generation`: `PENDING`, `RUNNING`, `DONE` o `FAILED`. `error` viene en español.
- `status`: `DRAFT` o `APPROVED`. `source`: `AI` o `HUMAN`. `incidentId` es `null` si el hallazgo viene de una observación
  o lo agregó el supervisor.

### Corregir

`PUT` reemplaza todo: enviar la lista completa de hallazgos en el orden deseado. Los que no van se borran, y los que van sin
`id` se agregan.

```json
{
  "version": 3,
  "title": "…", "summary": "…", "supervisorNotes": "…",
  "items": [
    { "id": "…", "description": "…", "recommendation": "…", "severity": "CRITICAL" },
    { "description": "Hallazgo agregado a mano", "recommendation": null, "severity": "WARNING" }
  ]
}
```

- `summary` es texto con saltos de línea: una conclusión, la lista "Lo revisado por el supervisor" (sale de sus notas y
  audios) y los tipos de falta que detectó la cámara. Mostrarlo respetando los saltos.
- `severity` es `CRITICAL` o `WARNING`. La pone el supervisor; la IA nunca la asigna.
- Enviar la `version` recién leída. Si alguien cambió el informe antes, responde 409: leerlo de nuevo.
- Generar otra vez **borra las correcciones** del título, el resumen y los hallazgos: pedir confirmación.

### Aprobar

Responde 409 si queda una incidencia `PENDING` o un hallazgo sin `severity`. Los hallazgos de incidencias descartadas se
quitan solos. Un informe aprobado ya no se puede editar ni generar de nuevo.

## Reportes por período

```
GET /api/summaries?project=Edificio%20A&period=WEEK&date=2026-12-18
GET /api/patterns?project=Edificio%20A&from=2026-11-21&to=2026-12-18
```

Parámetros comunes: `project` (obligatorio, el nombre exacto) y los filtros opcionales `sector` y `ppe` (`HELMET` o
`VEST`). Todo se calcula con la hora de Chile, sin IA, y excluye las incidencias descartadas. Una
incidencia de casco y chaleco cuenta una vez en cada uno; en `review` cuenta una sola vez.

### `GET /api/summaries`

`period` es `DAY` (por defecto) o `WEEK`, de lunes a domingo. `date` es cualquier día del período; sin ella, hoy.

```json
{
  "period": "WEEK",
  "from": "2026-12-14T00:00:00-03:00", "to": "2026-12-21T00:00:00-03:00", "timezone": "America/Santiago",
  "project": "Obra Demo (datos simulados)",
  "inspections": { "count": 15, "totalDurationMs": 24000000 },
  "incidents": { "POSSIBLE_MISSING_HELMET": 4, "POSSIBLE_MISSING_VEST": 9 },
  "previous": { "POSSIBLE_MISSING_HELMET": 12, "POSSIBLE_MISSING_VEST": 11 },
  "byHour": [{ "hour": 14, "helmet": 0, "vest": 6 }],
  "bySector": [{ "sector": "Sector B · Acopio", "helmet": 0, "vest": 6 }],
  "byDay": [{ "date": "2026-12-14", "helmet": 0, "vest": 2 }],
  "ppeTime": {
    "compliantMs": 77220115, "nonCompliantMs": 1646463, "unknownMs": 12304566, "compliance": 0.9791,
    "byType": {
      "HELMET": { "compliantMs": 39452032, "nonCompliantMs": 384446, "unknownMs": 6018872, "compliance": 0.9903 },
      "VEST": { "compliantMs": 37768083, "nonCompliantMs": 1262017, "unknownMs": 6285694, "compliance": 0.9677 }
    }
  },
  "inspectionsWithFindings": ["…"],
  "review": { "pending": 7, "confirmed": 6, "dismissed": 0 }
}
```

- `to` es exclusivo: marca el inicio del día siguiente al último.
- `previous` es el período anterior completo, o `null` si no tuvo inspecciones.
- `byHour` y `bySector` solo traen los que tienen incidencias. `byDay` trae los siete días, o `null` con `DAY`.
- `compliance` va de 0 a 1. Mostrar `unknownMs` aparte, como "sin evidencia": nunca cuenta como cumplimiento.
- `ppeTime` es `null` si ninguna inspección lo midió: ocultar la tarjeta.

### `GET /api/patterns`

`from` y `to` son días inclusivos. Sin ellos, los últimos 28 días.

```json
{
  "heatmap": [{ "weekday": 3, "hour": 14, "sector": "Sector B · Acopio", "type": "POSSIBLE_MISSING_VEST", "count": 6 }],
  "patterns": [
    {
      "id": "…", "type": "POSSIBLE_MISSING_VEST", "sector": "Sector B · Acopio",
      "weekdays": [1, 2, 3, 4, 5], "fromHour": 14, "toHour": 15.5,
      "cases": 37, "days": 20, "shareOfType": 0.73, "trendVsPrevious": -0.33,
      "sampleIncidentIds": ["…"]
    }
  ],
  "thresholds": { "minCases": 5, "minDays": 3, "windowMinutes": 90 }
}
```

- `weekday`: 1 es lunes y 7 es domingo. `fromHour` 14.5 son las 14:30.
- `days` es la cantidad de fechas distintas. `shareOfType` es la parte del total de ese tipo, de 0 a 1.
- `trendVsPrevious` compara con el rango anterior del mismo largo: -0.33 es un 33 % menos. Es `null` si antes no hubo casos.
- El mapa solo muestra horas inspeccionadas: una celda vacía no significa que no haya riesgo.

## Datos de demostración

El proyecto `Obra Demo (datos simulados)` tiene cuatro semanas de historial para estas pantallas. No trae fotos ni videos, y
la app debe mostrarlo como simulado. Se carga o se reinicia en el servidor, desde `backend/`:

```bash
uv run python -m obravision.database.demo
```

## Todavía no existe

- Filtros por fecha, sector o estado en las inspecciones, y una lista de incidencias de toda la obra.
- La incidencia asociada en la lista de fotos; por ahora usar `photoUrls` de la incidencia.
- Incidencias manuales: registrarlas como observación.
- Recomendaciones semanales con IA, extracción de datos desde el audio y minutos de la transcripción.
- Pausar una inspección, acciones correctivas, y estado o batería del kit.
