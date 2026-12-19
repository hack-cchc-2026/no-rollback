# Lista de comprobación: pruebas de la app contra la API

Documento para probar, endpoint por endpoint, qué debe mostrar la app y cómo debe comportarse. Se basa en
`backend/API.md`. Marca cada casilla al probarla y anota la fecha y el dispositivo.

**Estado hasta el 2026-12-19:** `[x]` = ya probado contra el servidor real (`10.59.186.44`) · `[~]` = probado solo con
respuestas simuladas en las pruebas automáticas · `[ ]` = sin probar.

## 0. Preparación

- [ ] El teléfono y el servidor están en la misma red (el teléfono debe alcanzar `http://<ip>:8000`).
- [ ] La API y el Vision Worker corren con `--host 0.0.0.0`.
- [ ] Compilar en modo remoto, con la IP y el kit reales:

```bash
flutter build apk --debug --target-platform android-arm64 \
  --dart-define=DATA_SOURCE=remote \
  --dart-define=API_BASE_URL=http://<ip>:8000 \
  --dart-define=KIT_ID=<kit> \
  --dart-define="ANALYTICS_PROJECT=<nombre exacto del proyecto>"
```

- [ ] Instalar, cerrar la app (`am force-stop`) y abrirla. Si antes se usó el modo simulado, borrar los datos de la app.
- [ ] HTTP sin cifrar: solo funciona en compilaciones debug (D-044). Una versión release lo bloquea.
- [ ] Datos de demostración cargados: `uv run python -m obravision.database.demo` (proyecto "Obra Demo (datos simulados)").

**Regla general de errores (todas las pantallas):**

| Código | La app debe mostrar | Y permitir |
|---|---|---|
| Sin red o tiempo agotado | "Sin conexión con el servidor" | Reintentar |
| 404 | "No se encontró lo que se pidió" | Volver |
| 409 | El motivo en español, sin texto técnico | Volver a leer |
| 422 | Mensaje de dato inválido | Corregir |
| 503 | "El servidor de visión no está disponible" | Reintentar |

- [x] Sin conexión: apagar el Wi-Fi y abrir Historial muestra "Sin conexión" con botón Reintentar.
- [ ] Con el servidor caído (red sí, API no) se ve el mismo estado, sin pantalla en blanco.

## 1. Inspecciones

### `GET /api/inspections?limit=100`
- **Qué devuelve:** lista de inspecciones, las más recientes primero.
- **Qué muestra la app:** Historial › Inspecciones: tarjetas agrupadas por día ("HOY", "AYER", fecha), con nombre
  `proyecto · sector`, hora de inicio, duración y la etiqueta de hallazgos; contador "N sesiones" arriba.
- **Debe comportarse así:**
  - [x] Aparecen las inspecciones reales (64 sesiones en la demo) y la más nueva va arriba.
  - [x] Una inspección `FAILED` se ve como terminada, sin hallazgos.
  - [ ] Una inspección `ACTIVE` aparece como en curso y no ofrece "Generar informe".
  - [ ] Los filtros "Con hallazgos" y "Sin hallazgos" separan bien.
  - [ ] Si hay más de 100, solo se ven las 100 más nuevas (la app no pagina todavía).

### `GET /api/inspections/{id}`
- **Qué muestra la app:** el estado actualizado al abrir una inspección o su informe.
- [~] Un id inexistente (404) no rompe la pantalla.
- [ ] La hora de inicio se ve en hora local (no UTC).

### `POST /api/inspections` + `POST /api/inspections/{id}/start`
- **Qué hace la app:** Inspección › nueva; envía kit, proyecto, sector y supervisor; luego inicia.
- **Debe comportarse así:**
  - [ ] Con la cámara disponible: la inspección queda `ACTIVE` y la pantalla en vivo muestra el video.
  - [x] Con la cámara no disponible: el servidor responde 503 y la inspección queda `FAILED`; la app debe avisar y
        permitir reintentar (`start` se puede repetir).
  - [ ] Iniciar otra con el mismo kit activo da 409 y el mensaje dice que ya hay una en curso.
  - [ ] Esperar hasta 25 s sin congelar la pantalla ni duplicar la inspección.
  - [ ] El proyecto, el sector y el supervisor nuevos se crean solos; revisarlo en el servidor.

### `POST /api/inspections/{id}/stop`
- [ ] Finalizar deja la inspección `FINISHED` (o `PARTIAL`), con `videoUrl` si se grabó.
- [ ] Llamarlo dos veces no cambia nada (es repetible).
- [ ] Sobre una `FAILED` da 409 y la app lo explica.
- [ ] Al detener, comienzan las transcripciones de los audios pendientes (ver sección 3).

### `GET /api/inspections/{id}/video`
- [ ] El video se reproduce y permite saltar a un momento (desde una incidencia, minuto `startedMs`).
- [ ] Sin video (`videoUrl` nulo) la app dice "Sin video" y no falla.
- [ ] El video tiene los rostros tapados. Nunca mostrar un video local del teléfono como evidencia.
- **Nota:** la app todavía no reproduce este video desde el servidor.

### `POST /api/inspections/{id}/sync`
- [ ] Fuera de alcance de la app por ahora (`stop` ya lo hace solo). Solo comprobar que no se llama.

## 2. Incidencias

### `GET /api/inspections/{id}/incidents`
- **Qué muestra la app:** Alertas, detalle de la inspección y el recuento "N hallazgos / N crítico".
- **Debe comportarse así:**
  - [x] Aparecen las incidencias de las 10 inspecciones más recientes en Alertas.
  - [ ] Casco = azul, chaleco = amarillo en tarjetas y gráficos.
  - [ ] Sin casco se muestra como "crítico" y sin chaleco como "advertencia" (regla de la app).
  - [ ] Se habla de "posible falta", nunca de "infracción" ni de cantidad de trabajadores.
  - [ ] El `trackId` no se muestra.
  - [ ] Una incidencia abierta (`endedMs` nulo) se ve como "en curso".
  - [ ] Con una inspección activa, la lista se actualiza sola cada 2 a 5 segundos y no parpadea.

### `PATCH /api/incidents/{id}` (`CONFIRMED`, `DISMISSED`, `PENDING`)
- [~] Confirmar una incidencia la deja "en proceso" y el servidor la guarda como `CONFIRMED`.
- [~] Descartarla en el informe la envía como `DISMISSED` y desaparece de las cifras.
- [~] "Reabrir" envía `PENDING` y deshace la revisión.
- [ ] Tras cada cambio, cerrar y abrir la app: el estado persiste (viene del servidor).
- [ ] Sin red, el cambio falla con aviso y no queda un estado a medias.

### `GET /api/photos/{id}` (fotos de la incidencia, `photoUrls`)
- [ ] La foto se ve con los rostros tapados y la etiqueta "Identidad protegida".
- [ ] Si la URL falla, se ve un recuadro de error y no una pantalla rota.
- **Nota:** hoy el detalle de incidencia no carga las fotos del servidor.

## 3. Observaciones y audio

### `POST /api/inspections/{id}/observations` (multipart)
- **Qué hace la app:** Agente inteligente: enviar texto, audio o ambos.
- **Debe comportarse así:**
  - [x] Solo texto: se crea y se ve "Observación escrita".
  - [~] Solo audio: se sube el audio y la duración; **no** se envía el texto de relleno del teléfono.
  - [~] Texto vacío y sin audio: la app avisa "Escribe o graba la observación primero" sin llamar al servidor.
  - [ ] Audio real grabado con el micrófono: `durationMs` coincide con lo grabado y el archivo `.m4a` sube.
  - [ ] Archivo de más de 25 MB: el servidor da 413 y la app lo explica.
  - [ ] Sin red: queda el texto/audio en pantalla para reintentar.

### `GET /api/inspections/{id}/observations`
- [~] Las observaciones del servidor se mezclan con las del teléfono y conservan el audio local.
- [~] Sin red se ve lo que ya estaba guardado.
- [x] Una observación de texto creada aparece en la lista del servidor.

### Estados de transcripción (`transcription`)
| Estado | La app debe mostrar |
|---|---|
| `null` | El texto del supervisor, sin etiqueta |
| `PENDING`, `RUNNING` | "Transcribiendo en el servidor. Empieza cuando no hay una inspección en curso." |
| `DONE` con texto | El texto, editable |
| `DONE` sin texto | "No se oyó voz en el audio." |
| `FAILED` | El error en español y el botón "Reintentar transcripción" |

- [ ] Grabar un audio con la inspección activa: queda `PENDING` hasta detener la inspección.
- [ ] Al detener, pasa a `RUNNING` y luego `DONE`; al reabrir la grabación aparece el texto.
- [ ] El texto que escribió el supervisor nunca se reemplaza por la transcripción.
- [ ] Extracción de observaciones: sigue **simulada** y marcada "Extracción simulada" (el servidor no la ofrece).

### `PATCH /api/observations/{id}`
- [x] Corregir el texto lo guarda en el servidor y se ve el texto nuevo al recargar.
- [ ] Más de 5000 caracteres da 422 y la app lo explica.

### `POST /api/observations/{id}/transcription`
- [~] "Reintentar transcripción" envía el pedido (202) y el estado pasa a "Transcribiendo".
- [ ] Probado con una transcripción que fallara de verdad.

### `GET /api/audio/{id}`
- [ ] Escuchar el audio desde el servidor (otro teléfono o dispositivo nuevo).
- **Nota:** hoy la app solo reproduce el archivo local; las grabaciones sin archivo local no se pueden oír.

## 4. Fotos del teléfono

### `POST /api/inspections/{id}/photos` (multipart)
- [x] Una foto JPEG válida se sube (201) con `source: APP`.
- [ ] Con `incidentId`: la foto aparece en `photoUrls` de esa incidencia.
- [~] Con 503 la foto **no se pierde**: queda en el teléfono y se reintenta en la siguiente lectura.
- [~] Un video del teléfono nunca se sube (no tiene rostros tapados).
- [ ] Una imagen que no es foto válida (422) se explica y no se reintenta sin fin.
- [ ] Toda foto que se muestra o sube lleva los rostros tapados por el servidor.

### `GET /api/inspections/{id}/photos`
- [ ] Lista todas las fotos, también las automáticas (`VISION`).
- **Nota:** la app todavía no usa este endpoint.

## 5. Informe

### `POST /api/inspections/{id}/report` y `GET .../report`
- [ ] Solo con la inspección terminada. En curso da 409 ("La inspección no ha terminado") y la app lo dice.
- [~] Tras generar, la app consulta cada 2 a 3 segundos hasta `DONE` o `FAILED` (10 a 40 s).
- [~] `FAILED` muestra el error del servidor en español.
- [~] Se detiene a los 120 s con un mensaje claro.
- [~] Sin informe, `GET` da 404 y la app lo trata como "sin informe".
- [ ] Generar otra vez **borra las correcciones**: la app debe pedir confirmación.
- [ ] El informe muestra resumen, hallazgos (uno por incidencia), notas del supervisor y acciones sugeridas.
- [ ] Las observaciones sin texto (en transcripción) no aparecen como notas vacías.

### `PUT /api/inspections/{id}/report`
- [~] Confirmar o descartar hallazgos envía antes la revisión de cada incidencia.
- [~] Los hallazgos descartados no van en la lista y el servidor los quita.
- [~] Quitar una acción sugerida envía esa recomendación como `null`.
- [~] La versión que se envía es la última que devolvió el servidor.
- [~] Un 409 dice "El informe cambió en el servidor. Ábrelo de nuevo".
- [ ] Probado contra el servidor real con una inspección que no sea de demostración.
- [ ] La gravedad hoy sigue la regla de la app (sin casco crítico, sin chaleco advertencia); el servidor espera que la
      ponga el supervisor. Falta que la pantalla deje elegirla.

### `POST /api/inspections/{id}/report/approve`
- [~] Con hallazgos pendientes la app no llama al servidor y avisa.
- [~] Guarda primero y aprueba con la versión que devolvió el `PUT`.
- [~] Un 409 explica: revisar que no queden hallazgos sin revisar y que todos tengan gravedad.
- [ ] Tras aprobar: el informe queda de solo lectura y no permite editar ni generar de nuevo.
- [ ] La fecha de aprobación se ve en hora local.
- [ ] **Irreversible:** probar solo con una inspección propia, nunca con las de demostración.

## 6. Reportes por período

### `GET /api/summaries?project=&period=&date=&sector=&ppe=`
- **Qué muestra la app:** Historial › Día y Semana.
- **Debe comportarse así:**
  - [~] El `project` es el nombre exacto; si no existe, 404 y mensaje claro.
  - [ ] Día: 4 tarjetas (inspecciones, tiempo, casco, chaleco), gráfico por hora 08 a 18 y lista de inspecciones con
        hallazgos.
  - [ ] Semana: barras de lunes a domingo, comparación con la semana anterior, sectores y puntos recurrentes.
  - [ ] `previous` nulo: no se muestra la variación (sin "+0 %").
  - [ ] `byDay` nulo en el día: no se rompe.
  - [ ] `ppeTime` nulo: se oculta la tarjeta de cumplimiento.
  - [ ] `unknownMs` se muestra como "Sin evidencia" y nunca suma al cumplimiento.
  - [ ] El día siguiente al último no aparece (`to` es exclusivo).
  - [ ] Las incidencias descartadas no cuentan.
  - [ ] Navegar con las flechas no pasa de la fecha de hoy.
  - [ ] La hora es la de Chile (`America/Santiago`), igual que en el teléfono.

### `GET /api/patterns?project=&from=&to=&sector=&ppe=`
- **Qué muestra la app:** Historial › icono de gráfico: mapa de calor y patrones.
- [ ] Filtros por EPP (casco azul, chaleco amarillo), sector y período (7, 14, 30 días) cambian el resultado.
- [ ] Tocar una celda muestra su detalle (día, hora, sector, cantidad).
- [ ] Una celda vacía dice que quizá no se inspeccionó, no que no haya riesgo.
- [ ] `trendVsPrevious` nulo se muestra como "Nuevo".
- [ ] Los patrones son solo por franja horaria, sector y tipo de EPP: **nunca por persona**.
- [ ] El umbral (casos, días, ventana) se ve como leyenda.
- [ ] En modo remoto, las recomendaciones del patrón siguen siendo de ejemplo.

## 7. Lo que el backend todavía no tiene (la app lo simula y lo marca)

- [ ] Recomendaciones con IA: texto "Simulado" en reporte diario, semanal y patrones; Validar, Editar y Descartar.
- [ ] Extracción de observaciones desde el audio: "Extracción simulada".
- [ ] Lista de incidencias de toda la obra con filtros: hoy la app lee las 10 inspecciones más recientes.
- [ ] Pausar, acciones correctivas, estado o batería del kit: no se usan.

Cuando el backend publique estos endpoints, repetir esta lista para ellos y reemplazar los datos de ejemplo
(propuesta en `docs/propuesta-endpoints-backend.md`).

## 8. Privacidad (revisar en todas las pantallas)

- [ ] Ninguna pantalla muestra rostros sin tapar.
- [ ] No hay reconocimiento facial, identificación de personas ni sanciones automáticas.
- [ ] Toda incidencia pasa por revisión humana antes de entrar en un informe aprobado.
- [ ] Un estado desconocido (`unknownMs`) no cuenta como cumplimiento.
- [ ] Lo simulado lleva siempre la etiqueta "Simulado".
- [ ] No se guardan claves de IA en la app; no se llama a ningún proveedor de IA desde el teléfono.
- [ ] El audio queda solo en el teléfono hasta que el supervisor lo envía.
