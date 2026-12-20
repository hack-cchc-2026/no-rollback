# Tareas de la app móvil

Última actualización: 2026-12-19 (fase 8) · Rama: `feature/mobile-app`

**Estados:** `PENDING`, `IN_PROGRESS`, `BLOCKED`, `DONE`.
**Prioridad:** P0 (flujo principal), P1 (necesario para la demo), P2 (si alcanza el tiempo).
**Tipo de implementación** (se actualiza al terminar cada tarea): `REAL` (funciona con hardware o datos reales),
`SIMULADO` (funciona con datos mock), `UI` (solo interfaz, no cuenta como terminada), `PENDIENTE` (espera al backend).

Una tarea con interfaz pero sin su lógica **no** pasa a `DONE`.

## 1. Maqueta analizada

Fuente: `/home/naikodev/Desktop/Maqueta app no rollback/stitch_ui_design_system_library/` (solo lectura).

### Inventario de pantallas (9 HTML)

| # | Pantalla | Carpeta Stitch | Funciones representadas | Ruta propuesta |
|---|---|---|---|---|
| 1 | Inicio | `inicio_panel_principal` | Saludo, proyecto y sector, estado del casco, botón "Iniciar inspección", resumen del día (inspecciones, detectadas, resueltas), incidencias recientes, actividad reciente | `/` |
| 2 | Inspección en vivo | `inspecci_n_en_vivo` | Video a pantalla completa, cajas de detección, selector casco/celular, cronómetro, latencia, batería, panel de detecciones, voz, evidencia, pausar, finalizar, volver | `/inspection/live` |
| 3 | Agente inteligente | `agente_inteligente` | Onda de audio, observación por voz, texto escrito, evidencia adjunta, respuesta de IA, acciones sugeridas con "Confirmar", consultas recientes, adjuntar foto | `/inspection/assistant` |
| 4 | Incidencias | `centro_de_incidencias` | Contadores, filtros (todas, críticas, advertencias, resueltas), tarjetas con foto, severidad, hora, confianza, estado, hoja "Detalle" con "Marcar resuelta" | `/incidents` |
| 5 | Historial | `historial_de_inspecciones` | Lista por día, filtros (todas, con hallazgos, sin riesgos), estado, duración, "Ver informe" | `/history` |
| 6 | Informe | `informe_de_inspecci_n` | Resumen ejecutivo, métricas, riesgos con foto, observaciones del supervisor, acciones correctivas, compartir, exportar PDF | `/reports/:id` |
| 7 | Dispositivos | `dispositivos` | Fuente de video (casco/celular), tarjeta del casco (IP, batería, Wi-Fi, latencia, sensores), "Probar conexión", "Desvincular", "Vincular QR", cámara del celular | `/devices` |
| 8 | Configuración | `configuraci_n` | Proyecto activo, sincronización sin conexión, tema, cámara y asistente, alertas, gestionar dispositivos, versión | `/settings` |
| 9 | Perfil | `perfil_del_supervisor` | Datos, estadísticas del mes, correo, credencial, idioma, respaldo, cerrar sesión | `/settings/profile` |

Además hay 6 capturas PNG (2 son idénticas) que son conversaciones de ChatGPT con la paleta y el plan de
pantallas; sirven de contexto, no de diseño. También hay dos `.md` de sistema de diseño (`design_7173b4.md` es una
versión resumida de `obravision_design_system.md`; se usa la completa).

### Sistema de diseño extraído

- **Color:** amarillo `#EABF45` (acción, navegación activa), grafito `#14181C` (fondo), pizarra `#232A31`
  (superficie), `#2D353D` (elevada), blanco mineral `#F4F5F7`, gris acero `#94A3B8`, borde `#374151`. Semánticos:
  seguro `#22C55E`, advertencia `#F59E0B`, crítico `#EF4444`, información `#60A5FA`. Paleta clara definida.
- **Tipografía:** Manrope (interfaz) e IBM Plex Mono (cronómetro y métricas, con cifras tabulares). Escala de 12 a 30 px.
- **Medidas:** base de 4 px, margen de página 20, padding de tarjeta 16, radio tarjeta 16, botón 12, objetivo táctil 48.
- **Iconos:** Lucide.
- **Glassmorphism** solo en controles de cámara, barra inferior, selector de fuente, estado de la inspección,
  superposición de voz y hojas inferiores; nunca en informes, formularios ni alertas críticas.
- **Movimiento:** 120 ms cambio de estado, 240 ms entrada, 160 ms salida, 200 ms fundido.
- **Navegación:** barra inferior de 5 elementos: Inicio, Historial, **Inspección** (botón central amarillo),
  Alertas, Ajustes. La inspección en vivo es inmersiva y no muestra la barra.

### Componentes compartidos

Botón primario, secundario e icono; chip de estado (severidad, estado, fuente); tarjeta de incidencia; tarjeta de
sesión de historial; tarjeta de dispositivo; tarjeta de métrica; encabezado con marca y avatar; barra inferior
con acción central; panel de vidrio; control flotante de cámara; panel de detecciones expandible; onda de audio;
hoja inferior; diálogo de confirmación; estado vacío, de carga (esqueleto), de error y de desconexión; indicador
sin conexión; indicador "Datos simulados"; campo de texto y selector segmentado (tema, fuente).

### Inconsistencias y vacíos detectados en la maqueta

| Id | Hallazgo | Tratamiento |
|---|---|---|
| M-01 (resuelto en F2, D-027) | Incidencias: el chip "Todas (3)" y los contadores 2 / 4 / 11 no coinciden con las 3 tarjetas. Inicio dice "Detectadas 7, Resueltas 5". Perfil: 48 inspecciones y 124 hallazgos al mes; Inicio: 4 inspecciones hoy; Historial: 12 sesiones y 2 hoy. | Una semilla única; las cifras se calculan (D-011). |
| M-02 (resuelto en F2, D-027) | Informe "#042" con "3 hallazgos" (1 crítico, 2 advertencias) pero muestra 2 fotos; la incidencia resuelta del tablero es de otro día. Historial lo llama "#42". | Semilla coherente con 3 hallazgos y evidencia para cada uno. Formato `INS-0042`. |
| M-03 | Pantalla en vivo muestra "Cámara del casco / celular" pero no hay contrato de cómo entrega video el celular. | D-020 (aceptada). |
| M-04 | "Andamio sin baranda · IA 96%" y "Tablero eléctrico": el backend solo detecta casco y chaleco. | D-018 (aceptada). |
| M-05 | "Cumpl. EPP 92%" y "Cumplimiento 94%" contradecían la regla de no certificar cumplimiento. | D-017 (aceptada). |
| M-06 (resuelto en F2) | Dispositivos muestra solo el casco (ESP32-CAM). El kit pedido incluye ESP32-S3, que según `contracts/telemetry-event.schema.json` entrega `distanceMm`; la maqueta dice "Óptico · Mic · IMU". | El kit tendrá dos dispositivos; los sensores salen del contrato de telemetría (T-F2-03). |
| M-07 | Agente: "Casco XR-04 · Audio activo" (audio desde el casco) frente a la petición de grabar con el micrófono del teléfono. | Se usa el micrófono del teléfono (D-021). |
| M-08 | Faltan pantallas del flujo: crear inspección, escáner QR, detalle de incidencia, observaciones y fotos, procesamiento del informe, edición del borrador, aprobación, URL de stream. Hay un solo tema visible. | D-019 (aceptada). |
| M-09 | Informe sin estados (procesando, borrador, aprobado). Solo tiene "Compartir" y "Exportar PDF". | Se diseñan los estados (F7); exportar es D-022 (aceptada: se ocultan). |
| M-10 | "Cerrar sesión" sin autenticación en el alcance. | D-016. |
| M-11 | Los enlaces de navegación de los HTML apuntan a rutas que no existen en el export (`../home/HomePanel.html`). | Irrelevante; sirven como mapa de navegación. |
| M-12 | Indicador "5G" en Inicio y toggles de "Alertas críticas inmediatas" y "Sincronización sin conexión" sin definición de comportamiento. | Estado de red real con `connectivity_plus`; los toggles guardan preferencia local. Notificaciones push fuera de alcance (ver F8). |
| M-13 | Las 5 imágenes únicas de la maqueta pueden mostrar personas. `CLAUDE.md` prohíbe versionar fotos de personas. | Revisar antes de copiarlas; si hay personas identificables, no se versionan (R-03). |

## 2. Estructura propuesta de `apps/mobile`

```
apps/mobile/
  pubspec.yaml
  analysis_options.yaml
  assets/{fonts,mock}/
  docs/{TAREAS.md,DECISIONES.md}
  lib/
    main.dart
    app/                    app.dart, router.dart, shell (barra inferior), providers de arranque
    core/
      config/               app_config.dart (origen de datos, URLs)
      theme/                colores, tipografía, ThemeData, ThemeExtension, estilo de vidrio
      widgets/              componentes compartidos (sección 1)
      services/             permissions, camera, qr_scanner, audio_recorder, audio_player,
                            file_storage, connectivity, app_lifecycle
      streaming/            live_video_source.dart, mjpeg_video_source.dart,
                            simulated_video_source.dart, live_video_view.dart
      persistence/          local_store.dart, preferences
      network/              (vacío hasta que exista el backend)
      utils/                formateo de fecha y duración
    features/
      home/            presentation/ data/ models/
      inspection/      presentation/ (crear, en vivo, resumen) data/ models/
      assistant/       presentation/ data/ models/
      incidents/       ...
      devices/         (vinculación, QR, estado de conexión)
      history/         ...
      reports/         (procesamiento, borrador, edición, aprobación)
      settings/        (ajustes, perfil)
    data_mock/         mock_seed.dart, repositorios Mock
  test/                espejo de lib/ (viewmodels, repositorios, widgets, navegación)
```

**Paquetes previstos** (instalados hoy: `flutter_riverpod` 3.5, `go_router` 18.2, `lucide_icons_flutter` 4.0 y `material_ui`; los demás se agregan en su fase, D-024): `flutter_riverpod`, `go_router`,
`lucide_icons_flutter`, `camera`, `mobile_scanner`, `record`, `just_audio`, `permission_handler`, `path_provider`,
`shared_preferences`, `connectivity_plus`, `http`, `intl`. Solo para pruebas: `mocktail`. Opcional (D-022):
`pdf`, `share_plus`. Sin `freezed` ni `build_runner` (D-008).

Riesgo conocido: `camera` y `mobile_scanner` usan la cámara a la vez; una sola pantalla la ocupa y la libera en
`dispose` y al pasar a segundo plano (T-F6-04).

## 3. Fases, tareas y criterios de aceptación

### F0 — Fundamentos

| Id | Tarea | Prior. | Depende | Estado | Criterio de aceptación |
|---|---|---|---|---|---|
| T-F0-01 | Crear proyecto Flutter en `apps/mobile` (`--project-name obravision_mobile --platforms android`) y `.gitignore` propio | P0 | – | DONE | `flutter analyze` sin avisos; `flutter run` abre la app base |
| T-F0-02 | `analysis_options.yaml` con `flutter_lints` y reglas del repo; `dart format` | P0 | T-F0-01 | DONE | Sin avisos de formato ni lint |
| T-F0-03 | Dependencias de la sección 2 y `pubspec.lock` versionado | P0 | T-F0-01 | DONE | `flutter pub get` limpio; ninguna dependencia sin uso (solo las que usa la fase; el resto se agrega en la fase que las necesita, D-024) |
| T-F0-04 | Fuentes Manrope e IBM Plex Mono en `assets/fonts` | P0 | T-F0-03 | DONE | Se ven en el tema; licencia OFL anotada (Manrope descargada con permiso; falta verificar el peso variable en pantalla en F1) |
| T-F0-05 | Imágenes simuladas: revisar, convertir y copiar a `assets/mock` | P1 | T-F0-01 | DONE | Menos de 250 KB cada una; sin personas identificables (R-03) (5 imágenes, 33 a 186 KB; criterio de rostros resuelto en D-014) |
| T-F0-06 | `AppConfig` y providers raíz (origen de datos, URLs) | P0 | T-F0-03 | DONE | Cambiar `dataSource` cambia la implementación sin tocar pantallas (falta la selección de repositorios: llega con F2) (`repository_providers.dart` elige Mock o remoto; remoto se rechaza hasta tener contrato) |
| T-F0-07 | Tema Material 3 con paleta, tipografía, radios y `ThemeExtension` | P0 | T-F0-04 | DONE | Prueba de widget compara colores con el sistema de diseño (con fuente del sistema hasta T-F0-04) |
| T-F0-08 | GoRouter con las 5 pestañas (`StatefulShellRoute`) y rutas completas vacías | P0 | T-F0-03 | DONE | Prueba de navegación entre las 5 pestañas y a las rutas de fuera de la barra |

### F1 — Kit de componentes

| Id | Tarea | Prior. | Depende | Estado | Criterio de aceptación |
|---|---|---|---|---|---|
| T-F1-01 | Botones (primario, secundario, icono), chips de estado, tarjetas base | P0 | F0 | DONE | Objetivo táctil de 48 px; estados deshabilitado y foco |
| T-F1-02 | Barra inferior con acción central y `GlassPanel` (`BackdropFilter`) | P0 | F0 | DONE | Coincide con la maqueta en 360 y 412 px de ancho (el desenfoque del vidrio solo se ve sobre contenido real; revisar en dispositivo) |
| T-F1-03 | Estados vacío, carga (esqueleto), error, sin conexión | P0 | F0 | DONE | Un widget `AsyncValueView` los resuelve para cualquier `AsyncValue` |
| T-F1-04 | Hoja inferior y diálogo de confirmación | P1 | F0 | DONE | Cierre con gesto y botón atrás |
| T-F1-05 | `AudioWaveform` (`CustomPainter`), insignias "Simulado" | P1 | F0 | DONE | Anima solo mientras graba; se libera al salir |
| T-F1-06 | Galería interna de componentes (solo debug) | P2 | T-F1-01..05 | DONE | Permite revisar todos los estados sin navegar (ruta `/debug/components`, solo en modo debug; todavía sin enlace desde Ajustes) |

### F2 — Modelos, repositorios y datos simulados

| Id | Tarea | Prior. | Depende | Estado | Criterio de aceptación |
|---|---|---|---|---|---|
| T-F2-01 | Modelos inmutables: `Project`, `Inspection`, `Incident`, `Evidence`, `Observation`, `Report`, `Finding`, `KitDevice`, `Supervisor` | P0 | F0 | DONE | Ida y vuelta JSON probada; campos compatibles con `contracts/detection-event` (`INCIDENT_DETECTED`, `confidence`, `requiresHumanReview`) (modelos por funcionalidad en `features/*/models`) |
| T-F2-02 | Interfaces de repositorio (inspecciones, incidencias, informes, dispositivos, perfil, ajustes) | P0 | T-F2-01 | DONE | Las pantallas solo importan interfaces |
| T-F2-03 | `mock_seed.dart` coherente (resuelve M-01, M-02, M-06) | P0 | T-F2-01 | DONE | Las cifras de Inicio, Incidencias, Historial, Informe y Perfil se calculan y coinciden (cifras de la semilla distintas a las de la maqueta pero coherentes; ver D-027) |
| T-F2-04 | `LocalStore` JSON + repositorios Mock con crear, modificar y consultar | P0 | T-F2-02 | DONE | Un cambio sobrevive al reinicio; pruebas unitarias de cada repositorio |
| T-F2-05 | Simulación de latencia, error y desconexión inyectable | P1 | T-F2-04 | DONE | Las pruebas pueden forzar `loading`, `error`, `empty` y `offline` (`MockSimulation`: latencia, error y sin conexión; aún sin interruptor en la interfaz) |
| T-F2-06 | Restablecer datos simulados | P1 | T-F2-04 | DONE | Vuelve a la semilla con confirmación (servicio, botón con confirmación en Perfil y pruebas; conserva las preferencias) |

### F3 — Pantallas de lectura

| Id | Tarea | Prior. | Depende | Estado | Criterio de aceptación |
|---|---|---|---|---|---|
| T-F3-01 | Inicio con datos del repositorio y accesos reales | P0 | F1, F2 | DONE | Todos los botones navegan o ejecutan; estados vacío, carga y error (El saludo, el estado del kit, "Iniciar/Continuar inspección", el resumen del día y los accesos navegan; el icono de campana abre Incidencias.) |
| T-F3-02 | Incidencias: lista, filtros, detalle, "Marcar resuelta" persistente | P0 | F1, F2, D-018 | DONE | Al resolver, Inicio e Informe se actualizan (Detalle con "Marcar en curso", "Marcar resuelta" con confirmación y "Reabrir". Inicio, Historial y Perfil se recalculan.) |
| T-F3-03 | Historial: lista agrupada por día, filtros, detalle de sesión | P0 | F1, F2 | DONE | "Ver informe" abre el informe de esa sesión (No hay pantalla de detalle de sesión aparte: "Ver informe" abre el informe de solo lectura (D-028). Sin informe, ofrece "Generar borrador".) |
| T-F3-04 | Ajustes y Perfil (preferencias persistentes) | P1 | F1, F2 | DONE | Tema, fuente por defecto, transcripción y alertas se guardan; "Restablecer datos" funciona (Tema, fuente, superposición, transcripción, alertas, sincronización y URL del video se guardan. "Restablecer datos simulados" está en Perfil, solo en modo simulado.) |

### F4 — Dispositivos y vinculación

| Id | Tarea | Prior. | Depende | Estado | Criterio de aceptación |
|---|---|---|---|---|---|
| T-F4-01 | Formato del QR del kit y validación (esquema, versión, ids del kit) | P0 | F2 | BLOCKED (definir el contenido del QR con quien lleva firmware) | Un QR inválido muestra un error claro y no vincula |
| T-F4-02 | `QrScannerService` con `mobile_scanner` y pantalla de escaneo | P0 | T-F4-01, T-F6-01 | PENDING | Lee un QR real en un teléfono físico; libera la cámara al salir |
| T-F4-03 | Estado de conexión por dispositivo: conectando, conectado, desconectado, reconectar, desvincular | P0 | F2 | PENDING | Pruebas del ViewModel con todas las transiciones |
| T-F4-04 | Verificación de estado del kit (simulada, tras interfaz `HardwareStatusSource`) | P1 | T-F4-03 | PENDING | "Probar conexión" cambia el estado; marcado `SIMULADO` |
| T-F4-05 | Pantalla de Dispositivos completa | P0 | T-F4-02..04 | PENDING | Casco, ESP32-S3 y cámara del celular visibles |

### F5 — Inspección y monitoreo

| Id | Tarea | Prior. | Depende | Estado | Criterio de aceptación |
|---|---|---|---|---|---|
| T-F5-01 | Crear inspección (proyecto, sector, fuente, nombre) | P0 | F2, D-019 | DONE | Crea `INS-xxxx` activa y navega a la vista en vivo (Formulario con nombre, proyecto, sector, nivel y fuente; si ya hay una inspección en curso ofrece continuarla.) |
| T-F5-02 | `LiveVideoSource` + `MjpegVideoSource` (`http`, marcadores JPEG) | P0 | F0 | DONE | Prueba unitaria con un flujo multipart sintético; `stalled` si no llegan fotogramas (Parser de marcadores JPEG y cliente con `http`; pruebas con un flujo multipart sintético.) |
| T-F5-03 | `LiveVideoView` sin reconstruir la pantalla por fotograma | P0 | T-F5-02 | DONE | Prueba de widget cuenta las reconstrucciones del padre (0 por fotograma) (Solo el fotograma y la capa de estado escuchan a la fuente; prueba cuenta 0 reconstrucciones del padre.) |
| T-F5-04 | `SimulatedVideoSource` con insignia "SIMULADO" y cajas con `CustomPainter` | P0 | T-F5-02 | DONE | Visible solo cuando no hay URL (Insignia "SIMULADO" fija; cajas con `CustomPainter` solo con esta fuente.) |
| T-F5-05 | URL de stream configurable y reconexión con espera creciente | P0 | T-F5-02 | IN_PROGRESS | Probado contra `http://<ip>:8001/streams/<id>/processed` con el worker real (URL desde Ajustes o `STREAM_URL`; reconexión con espera 1, 2, 4… hasta 16 s. FALTA probar contra el worker real.) |
| T-F5-06 | Pantalla en vivo (cronómetro, estado, panel de detecciones, pausar, finalizar) | P0 | T-F5-03, F2 | DONE | Pausar detiene el cronómetro; finalizar pide confirmación y crea el informe (Cronómetro, estados de video y kit, panel de detección, pausar/reanudar, hallazgo manual y finalizar con confirmación que prepara el borrador.) |
| T-F5-07 | Métricas y detecciones en un provider separado del video | P0 | T-F5-06 | DONE | Cambiar métricas no repinta el video; fuente simulada hasta tener canal de eventos (`liveDetectionsProvider` aparte del video; simulado y marcado, y con URL real avisa que el worker no entrega contadores.) |
| T-F5-08 | Liberar recursos al salir o pasar a segundo plano | P0 | T-F5-02 | DONE | Prueba: tras `dispose` el cliente HTTP queda cerrado (Se detiene al pausar o pasar a segundo plano y se cierra al salir. Falta verificar en teléfono.) |

### F6 — Funciones nativas

| Id | Tarea | Prior. | Depende | Estado | Criterio de aceptación |
|---|---|---|---|---|---|
| T-F6-01 | `PermissionService`: cámara y micrófono con estados concedido, denegado, denegado permanente | P0 | F0 | DONE | Un diálogo explica y lleva a Ajustes cuando es permanente (`PermissionService` con diálogo que explica y lleva a Ajustes si es permanente. Falta verlo en un teléfono.) |
| T-F6-02 | Captura de foto con `camera`, guardada en `inspections/<id>/media/` | P0 | T-F6-01, F2 | DONE | La foto aparece en la sesión y el informe; sin cámara muestra error claro (Guardada en `inspections/<id>/media/`; aparece en la vista en vivo y en el informe. Sin cámara muestra el error. Falta verlo en un teléfono.) |
| T-F6-03 | Grabación de audio explícita (iniciar y detener, indicador visible, sin grabación ambiental) | P0 | T-F6-01 | DONE | El indicador está activo solo mientras graba; el archivo existe y dura lo esperado (Indicador y forma de onda solo mientras graba; descartar borra. Falta medir en un teléfono la duración real.) |
| T-F6-04 | Ciclo de vida: liberar cámara y audio al pausar la app | P0 | T-F6-02, T-F6-03 | DONE | Prueba con `WidgetsBindingObserver`; verificado en dispositivo (Cámara y micrófono se liberan al pasar a segundo plano y al salir; probado con el ciclo de vida simulado. Falta verificar en dispositivo.) |
| T-F6-05 | Reproducción de grabaciones locales | P1 | T-F6-03 | DONE | Reproduce, pausa y libera el reproductor (Botón de reproducir y pausar en cada observación; libera el reproductor.) |
| T-F6-07 | Video de evidencia con `camera`: aviso de consentimiento, indicador de grabación, inicio y fin, etiqueta "Sin protección de rostros", archivo solo local (D-020) | P1 | T-F6-02 | DONE | El video se graba y reproduce; no entra a git ni a informes; la cámara se libera al salir (Aviso de consentimiento, REC con tiempo, etiqueta "Sin protección de rostros", solo local y fuera del informe. Falta verlo en un teléfono.) |
| T-F6-06 | Pantalla del asistente: observación por voz, texto, foto adjunta, respuesta y acciones simuladas con confirmación | P0 | T-F6-02, T-F6-03, D-021 | DONE | Confirmar crea la acción correctiva en el informe; etiqueta "Simulado" visible (Dictado o texto, foto adjunta, respuesta y acciones simuladas; "Confirmar" crea el hallazgo manual y la acción, que van al informe.) |

### F7 — Informe

| Id | Tarea | Prior. | Depende | Estado | Criterio de aceptación |
|---|---|---|---|---|---|
| T-F7-01 | Máquina de estado `ReportGeneration` y procesamiento simulado | P0 | F2 | DONE | Procesando, borrador y error alcanzables; independiente de la inspección (Procesamiento simulado con indicador de carga y error con reintento al generar; la generación es independiente de la inspección.) |
| T-F7-02 | Borrador generado a partir de incidencias, observaciones y fotos | P0 | T-F7-01 | DONE | Marcado "Borrador generado por IA (simulado)"; "Requiere revisión humana" (Borrador con incidencias, observaciones y acciones confirmadas; chips "Resumen simulado" y "Requiere revisión humana".) |
| T-F7-03 | Edición del resumen y observaciones; confirmar o descartar hallazgos | P0 | T-F7-02 | DONE | Los hallazgos descartados no cuentan en las cifras (Hoja "Editar" para resumen y observaciones; confirmar, descartar y deshacer por hallazgo; los descartados salen de las cifras. Al reescribir el resumen se quita "Resumen simulado".) |
| T-F7-04 | Aprobar el informe (con confirmación) y bloquear edición | P0 | T-F7-03 | DONE | Aparece en el Historial como aprobado (Diálogo de confirmación; con hallazgos por revisar el botón queda deshabilitado y explica por qué; aprobado queda bloqueado; el Historial dice "Informe aprobado" o "Informe en borrador".) |
| T-F7-05 | Pantalla de informe con la maqueta (tarjetas, evidencia, acciones) | P0 | T-F7-02 | DONE | Coincide con la maqueta a 360 px (Tarjetas, evidencia fotográfica y acciones; falta la comparación visual a 360 px, que va en T-F8-03.) |
| T-F7-06 | Exportar PDF y compartir (los botones se ocultan hasta entonces, D-022) | P2 | T-F7-04 | PENDING | PDF local abre y se comparte |

### F8 — Calidad y cierre

| Id | Tarea | Prior. | Depende | Estado | Criterio de aceptación |
|---|---|---|---|---|---|
| T-F8-01 | Prueba de flujo completo (los 13 pasos) con widgets | P0 | F3..F7 | DONE | Pasa en `flutter test` (`test/app/full_flow_test.dart`: de inicio a informe aprobado e Historial en 13 pasos, interpretados desde el flujo real de la app.) |
| T-F8-02 | Tema claro y selector funcional | P1 | F1 | DONE | Ninguna pantalla con contraste insuficiente (Contraste de la paleta verificado por pares en ambos temas; se oscurecieron los semánticos y el dorado del tema claro, D-032. Falta revisión visual en teléfono.) |
| T-F8-03 | Adaptación a 320, 360, 412 px y a fuente grande; sin desbordes | P0 | F3..F7 | DONE | Revisión visual y pruebas de golden/`tester.takeException` (Barrido de 9 pantallas más inspección activa y asistente a 320, 360 y 412 px, fuente x1,6, ambos temas, sin desbordes; se corrigieron la barra inferior y los chips. Falta mirarlo con ojos en un teléfono.) |
| T-F8-04 | Auditoría de botones sin acción y de recursos activos | P0 | F3..F7 | DONE | Lista vacía de botones decorativos (Sin botones vacíos fuera de la galería de depuración; pruebas de área táctil de 48 px y etiquetas en 7 rutas y 2 temas. `/devices` y `/devices/scan` siguen como pantallas en construcción, sin acceso desde la interfaz, hasta la F4.) |
| T-F8-05 | Validación en dispositivo físico: cámara, micrófono, QR, stream real | P0 | F4..F6 | PENDING | Resultados anotados en la sección 5 |
| T-F8-06 | Permisos y metadatos de iOS | P2 | D-004 | PENDING | `Info.plist` con descripciones en español |
| T-F8-07 | Actualizar `apps/mobile/README.md` (PR aparte si toca compartidos) | P1 | F7 | DONE | Instrucciones de ejecución y de cambio de origen de datos (README de `apps/mobile` con ejecución, STREAM_URL, verificación y cambio de origen de datos.) |

### F9 — Reportes del Historial (diario, semanal, patrones, recomendaciones, grabaciones)

Maquetas nuevas de Stitch. Decisiones: D-036 a D-038. Contratos pendientes con backend: `propuesta-endpoints-backend.md`.

| Id | Tarea | Prior. | Depende | Estado | Criterio de aceptación |
|---|---|---|---|---|---|
| T-F9-01 | Modelos de resumen y patrones con la forma de `GET /api/summaries` y `/api/patterns`, calculador con las reglas del servidor y datos de ejemplo coherentes | P0 | D-036, D-038 | DONE | Leen respuestas reales del servidor y el calculador reproduce las cifras de la maqueta (24 pruebas nuevas) |
| T-F9-02 | Repositorio de análisis: simulado y remoto, y providers | P0 | T-F9-01 | DONE | Remoto pide proyecto, período, fecha y filtros como la guía; proyecto desconocido da "no encontrado" |
| T-F9-03 | Pestañas Inspecciones, Día y Semana en Historial; reporte diario y semanal con gráficos | P0 | T-F9-02 | DONE | Hecho: pestañas, rutas `/history/day/:date` y `/history/week/:date` dentro del shell, barras por hora y por día, comparativa, cumplimiento, sectores y focos. Quedan para la fase de recomendaciones: evidencia EPP con imágenes y bloques de IA de la maqueta |
| T-F9-04 | Patrones de seguridad: filtros por fecha, sector y EPP, y mapa de calor interactivo | P0 | T-F9-02 | DONE | Tocar una celda muestra el detalle; sin ranking personal |
| T-F9-05 | Recomendaciones con IA: contrato, detalle, editar, validar y descartar, y navegación a fuentes | P0 | D-037 | DONE | Simuladas y marcadas; cada fuente abre su inspección, incidencia o foto  Hecho con datos simulados; falta la integración real cuando el backend publique los endpoints |
| T-F9-06 | Grabaciones y transcripciones: reproducción con velocidad y extracción de observaciones simulada | P1 | D-037, D-041 | DONE | Audio real con búsqueda y velocidad; extracción simulada y marcada, nunca presentada como YOLO |
| T-F9-07a | Observaciones (crear, listar, corregir, reintentar transcripción) y fotos por la API | P1 | `develop`, D-042 | DONE | Probado con respuestas simuladas (HTTP falso); falta probar contra el servidor real |
| T-F9-07b | Corregir y aprobar el informe por la API (`PUT`, `approve`) | P1 | `develop`, D-043 | DONE | Probado con HTTP falso; falta elegir la gravedad por hallazgo en pantalla y probar contra el servidor real |

## 4. Matriz real, simulado y pendiente

| Funcionalidad | Estado previsto al final del MVP |
|---|---|
| Lector QR | REAL |
| Cámara, fotos y video de evidencia (solo local) | REAL |
| Grabación y reproducción de audio | REAL |
| Permisos y ciclo de vida | REAL |
| Almacenamiento local de archivos | REAL |
| Video MJPEG del Vision Worker | REAL si hay worker; si no, SIMULADO |
| Estado y salud del kit (batería, señal, latencia) | SIMULADO (sin canal definido) |
| Incidencias y métricas en vivo | SIMULADO (el backend no define aún el canal hacia la app) |
| Transcripción, respuestas del asistente y borrador del informe | SIMULADO |
| Historial, informes, perfil y ajustes | SIMULADO con persistencia local |
| Cliente HTTP al backend | PENDIENTE |
| WebRTC | PENDIENTE |
| Notificaciones push | FUERA DE ALCANCE |

## 5. Dependencias externas y riesgos

| Id | Descripción | Responsable | Estado |
|---|---|---|---|
| R-01 | Contenido del código QR del kit (ids, versión, URL) | Firmware y API | Sin definir; bloquea T-F4-01 |
| R-02 | Canal de eventos de incidencias hacia la app (WebSocket o REST) y su contrato en `contracts/` | API y Visión | Sin definir; se simula |
| R-03 | Las imágenes de la maqueta muestran personas sintéticas (generadas por IA) | Luis | Resuelto: Luis aprobó versionarlas (D-014) |
| R-04 | Descarga de la fuente Manrope | Luis | Resuelto: autorizada y descargada |
| R-05 | Una rama larga contradice la guía de `CLAUDE.md` (horas) | Leandro | Avisar |
| R-06 | Teléfono físico Android para validar cámara, micrófono y QR | Luis | No confirmado |
| R-07 | Faltan en la API las recomendaciones con IA y la extracción de observaciones; resúmenes y patrones ya existen (`docs/propuesta-endpoints-backend.md`, versión 2) | API y Agentes | Pendiente de respuesta; mientras tanto la app los simula con las mismas formas |

## 6. Funcionalidades pendientes

Todo lo que figura como PENDING, BLOCKED o IN_PROGRESS arriba. Fase 0 completa salvo la mitad de T-F0-06 (selección de repositorios, llega con F2).

## 7. Errores detectados

Ninguno abierto. Resuelto en F1: el desborde de 8 px de la barra inferior (y otros en la galería) era un artefacto de la fuente de prueba de `flutter test`, cuyos glifos son mucho más anchos. Los tests ahora cargan las fuentes reales (`test/helpers/load_fonts.dart`). Resuelto: `MetricCard` desbordaba a 320 px; ahora reduce el texto. Los problemas de la maqueta están en la sección 1 (M-01 a M-13).

## 8. Resultados de validación

| Fecha | Qué se probó | Resultado |
|---|---|---|
| 2026-12-19 | `dart format`, `flutter analyze` (sin avisos), `flutter test` (7 pruebas: tema, config, navegación a las 5 pestañas y a 7 rutas fuera de la barra) y `flutter build apk --debug` | OK. No se ejecutó en un teléfono ni emulador. |
| 2026-12-19 | F9, fase 1 (T-F9-01 y T-F9-02): modelos, calculador, datos de ejemplo y repositorios de resúmenes y patrones. 323 pruebas en verde y `flutter analyze` sin avisos. Se leyeron en solo lectura `/api/summaries` y `/api/patterns` del servidor del compañero (`10.59.186.44`, proyecto de demostración) para validar los modelos | OK. Sin pantallas todavía; el repositorio remoto se probó con respuestas guardadas, no en el teléfono |
| 2026-12-19 | Integrado `origin/develop` (PR #14 a #22): observaciones, audio, fotos, edición y aprobación del informe, `GET /api/summaries`, `GET /api/patterns` y datos de demostración. Se validó `backend/API.md` contra el código y se redujo `docs/propuesta-endpoints-backend.md` a lo que falta. El servidor del compañero (`10.42.0.243`) no respondió | Solo documentación; la app no cambió
| 2026-12-19 | Recorrido en el teléfono (Motorola Edge 70) con `DATA_SOURCE=remote` contra un **servidor falso propio** por `adb reverse`: crear e iniciar, ver incidencias (casco crítica, chaleco advertencia), marcar en curso (`PATCH`), finalizar y recibir el borrador del informe tras el sondeo. Se corrigió que Alertas no recargaba al crear la inspección | No es el servidor real. Pendientes: fila "Inspección" del detalle muestra el UUID; video en vivo sigue simulado (sin `streamUrl`); la prueba contra el servidor real escribe datos en esa base y requiere confirmación. |
| 2026-12-19 | Integración con la API (`DATA_SOURCE=remote`): cliente HTTP, inspecciones, incidencias de visión y borrador del informe, con base local separada para lo que no tiene endpoint (D-035). 296 pruebas pasan | Probado con un servidor falso. **No** probado contra el servidor real (no alcanzable) ni en el teléfono. Faltan: fotos de incidencias, video grabado, `streamUrl`, endpoint de aprobar/editar informe. |
| 2026-12-19 | Revisión del backend: se integró `origin/develop` (PR #12, agente de informes con Claude: `POST` y `GET /api/inspections/{id}/report`) y se listaron los 13 endpoints. Se creó `docs/arquitectura/` con 22 diagramas Mermaid y 8 documentos (visión, capas, navegación, flujos, datos y estados, integración con el backend, seguridad, preguntas frecuentes) y las decisiones D-033 y D-034 | El servidor del compañero (`10.59.186.44`) no respondió: el PC cambió de red. La lista sale del código de `develop`. Los 22 diagramas se escribieron contra el código y se validaron dibujándolos con Mermaid 11.15 (0 errores). |
| 2026-12-19 | Estado vacío del Asistente: título, explicación y 4 frases de ejemplo que se tocan. Tocar una frase solo llena el campo de texto; la persona la edita y la envía. 270 pruebas en verde, con prueba nueva | Verificado en Motorola Edge 70: se ven los ejemplos, el espaciado queda bien y al tocar uno el campo se llena sin enviar. Las respuestas del agente siguen simuladas. |
| 2026-12-19 | Reproductor de video de evidencia (`video_player`): al tocar la miniatura de un video se abre una pantalla con reproducir, pausar, barra de progreso y aviso "Sin protección de rostros". 269 pruebas en verde con una plataforma de video falsa (abrir, reproducir y pausar, liberar al salir, error con reintento) | Verificado en Motorola Edge 70 con el video grabado en el teléfono: abre, reproduce, avanza el contador y pausa. No verificado: el audio del video por el altavoz. |
| 2026-12-19 | Prueba de servicios nativos en Motorola Edge 70 (Android, build debug arm64): vista previa de cámara, foto, video con aviso de consentimiento, nota de voz con micrófono y reproducción de audio | OK en teléfono: la vista previa se ve (el negro anterior era la cámara contra una mesa oscura), la foto y el video se guardan en el teléfono con la etiqueta "Sin protección de rostros", el micrófono graba (onda y contador) y el audio se reproduce y vuelve a estado de espera al terminar. No verificado: que el sonido se oiga por el altavoz (no se puede comprobar por adb). Hallazgos: el video de evidencia solo se guarda, no hay reproductor ni miniatura (muestra un ícono) y la transcripción sigue simulada. QR y stream real siguen pendientes (T-F8-05). |
| 2026-12-19 | Ajuste visual en Motorola Edge 70: las pestañas dejaban el final del contenido bajo la barra inferior (faltaba contar la barra del sistema, 128 dp en total), la cabecera se teñía de gris al desplazar y el filtro de Alertas partía un chip a otra línea. Se usa el margen real que entrega el shell, filtros en una fila con scroll lateral y cabecera sin tinte. 266 pruebas en verde, con prueba nueva de espacio inferior en 5 pestañas y fuente 1.0 y 1.6 | Verificado en teléfono en las 5 pestañas y en vista en vivo, captura, asistente, detalle de incidencia, informe y perfil: ninguna queda bajo la barra del sistema. La vista previa de la cámara se vio negra; falta confirmar con la cámara apuntando a una escena iluminada (T-F8-05). |
| 2026-12-19 | Primera prueba en teléfono (Motorola Edge 70, Android con barra de navegación de 3 botones): la app abre, las pestañas respetan la barra y en la inspección en vivo los botones Pausar y Finalizar quedaban tapados. Se corrigió con `SafeArea(top: false)` en las pantallas a pantalla completa. 256 pruebas en verde | Corregido y verificado en la vista en vivo. Pendiente revisar en teléfono informe, detalle de incidencia, perfil y evidencia, además de cámara, micrófono y permisos (T-F8-05). |
| 2026-12-19 | F8: 256 pruebas en verde y `flutter analyze` sin avisos. Recorrido completo, barrido de diseño (3 anchos, fuente grande, 2 temas), contraste de paleta y áreas táctiles | OK en pruebas automáticas. Pendiente en teléfono: T-F8-05. T-F8-06 (iOS) no aplica por D-004. |
| 2026-12-19 | F7: 195 pruebas en verde y `flutter analyze` sin avisos. Borrador, edición, confirmar/descartar/deshacer, aprobar con confirmación, bloqueo, error de guardado y estado en el Historial | OK en pruebas automáticas. T-F7-06 (PDF) sigue pendiente por D-022. |
| 2026-12-19 | F6: 187 pruebas en verde, `flutter analyze` sin avisos y `flutter build apk --debug` OK (requirió compilar contra la API 37). Los servicios nativos se prueban con dobles; flujo de permisos (concedido, denegado, denegado permanente), foto, video con consentimiento, audio, segundo plano, salida y acciones al informe | OK en pruebas automáticas. NO probado con cámara, micrófono ni reproductor reales: queda para T-F8-05 en un teléfono. |
| 2026-12-19 | F5: 164 pruebas en verde y `flutter analyze` sin avisos. Cubren el parser MJPEG (cortes dentro de un marcador, trama sin fin), el cliente (en vivo, sin señal, reconexión, error HTTP, parar y cerrar), el widget de video (0 reconstrucciones por fotograma, sin fotograma viejo) y el flujo crear, pausar, segundo plano, hallazgo manual y finalizar | OK en pruebas automáticas. NO probado con el Vision Worker real ni en teléfono. |
| 2026-12-19 | F3: 135 pruebas en verde, `flutter analyze` sin avisos y `flutter build apk --debug` OK. Pruebas de widgets con la app completa sobre la base en memoria: Inicio, Incidencias (filtros, resolver y reabrir, estados vacío, error y sin conexión), Historial, informe, Ajustes y Perfil, a 412 y 320 px de ancho | OK en pruebas automáticas. No se vio en un teléfono ni en emulador: el aspecto frente a la maqueta y el desenfoque de la barra siguen sin verificar. |
| 2026-12-19 | F2: 104 pruebas en verde y `flutter build apk --debug` OK. Cubren ida y vuelta JSON, tiempos de inspección con pausas, estado del kit, coherencia de la semilla (referencias, ventanas de tiempo, informe #42, cifras de Inicio), persistencia en memoria y en disco, reinicio, reglas de los repositorios (una inspección activa, aprobar exige hallazgos revisados, informe aprobado no se edita) y fallos forzados | OK en pruebas automáticas. La base se abre en `main()` con `path_provider`, no probado en un teléfono. |
| 2026-12-19 | F1: 49 pruebas en verde. Galería sin desbordes en tema oscuro y claro, a 320, 360 y 412 px, con texto a 1x y 1.5x; peso variable de Manrope aplicado; cifras de IBM Plex Mono de ancho fijo; temporizadores de onda y esqueleto se detienen cuando no están activos | OK en pruebas automáticas. Sin revisión visual en pantalla ni en dispositivo. |
| 2026-12-19 | Fuentes e imágenes en `assets/`; `flutter analyze` y `flutter test` siguen en verde | OK. No se verificó el peso variable de Manrope en pantalla. |
| 2026-12-19 | `flutter doctor`: Flutter 3.50.3, Android SDK 36, Linux y Chrome | Sin problemas; hay dos binarios de `adb` (advertencia). No hay teléfono ni emulador conectado. |
| 2026-12-19 | F9 fase 2: pestañas Día y Semana y pantallas de reporte; 331 pruebas en verde, `flutter analyze` limpio | OK en pruebas. Probado en un Motorola Edge 70 (modo simulado, build debug): pestañas, gráficos, comparativa y cumplimiento se ven como la maqueta. No probado contra el servidor real ni a 320 px en dispositivo (sí en prueba de widgets). |
| 2026-12-19 | F9 fase 3: pantalla Patrones con filtros de EPP, sector y período, mapa de calor interactivo y lista de patrones; 338 pruebas en verde, `flutter analyze` limpio | OK en pruebas. Probado en el Motorola Edge 70 en modo simulado (mapa, selección de cuadro, patrones +18% y -24%). No probado contra el servidor real. |
| 2026-12-19 | F9 fase 4: contrato de recomendaciones, repositorio simulado, detalle con fuentes, edición, validación y descarte, y enlaces desde reporte diario, semanal y patrones; 351 pruebas en verde, `flutter analyze` limpio | OK en pruebas. Probado en el Motorola Edge 70 en modo simulado (lista del día, detalle con fotos, origen, inspecciones, audio simulado). Las fechas de las inspecciones de la semilla (hoy) no coinciden con las del reporte (último viernes). No hay endpoint real todavía. |
| 2026-12-19 | F9 fase 5: grabaciones y transcripciones (lista, detalle, reproductor con velocidad, edición de texto, extracción simulada, enlaces desde Historial, agente y recomendaciones); 363 pruebas en verde, `flutter analyze` limpio | OK en pruebas. Probado en el Motorola Edge 70 en modo simulado (lista, detalle, extracción, acciones). No se probó la reproducción de un audio real ni grabar en el teléfono; el audio de ejemplo no tiene archivo. |
| 2026-12-19 | F9 fase 6a: observaciones y fotos por la API, estado de transcripción en pantalla; 374 pruebas en verde, `flutter analyze` limpio | OK en pruebas con HTTP falso. No se escribió en el servidor real ni se probó en el teléfono. |
| 2026-12-19 | F9 fase 6b: corregir y aprobar el informe por la API (revisión de hallazgos, `PUT` y `approve` con versión); `flutter analyze` limpio y pruebas en verde | OK en pruebas con HTTP falso. No se escribió en el servidor real ni se probó en el teléfono. |
| 2026-12-19 | F9 prueba en el teléfono contra el servidor (`10.59.186.44`): lectura de inspecciones e incidencias; observación de texto, foto, corrección de texto y generación de informe probadas con `curl` sobre una inspección de prueba | Se encontraron y corrigieron dos fallos: Android bloqueaba HTTP en claro (solo debug) y las escrituras simultáneas a la base local se pisaban (`FileJsonStore`). Con eso el Historial carga 64 sesiones reales. No se probaron `PUT` ni `approve` del informe: la inspección de prueba quedó FAILED (el servidor no abre el video del kit) y aprobar un informe de las inspecciones de demostración es irreversible. Audio y transcripción no se probaron. |
| 2026-12-19 | Cambios pedidos por backend: fotos de la incidencia en grande con zoom y deslizamiento, "Ver en el video" (3 s antes), confirmar/descartar antes del informe, informe solo después de revisar, aviso de informe desactualizado con regenerar, notas del supervisor sin observaciones (D-046); 398 pruebas en verde, `flutter analyze` limpio | OK en pruebas. No probado todavía en el teléfono contra el servidor real. |
| 2026-12-19 | Contrato nuevo de develop (puntos 7 y 8): sin contador de personas, aviso de incidencia sin fotos, hallazgos del informe abren el detalle (D-047); 400 pruebas en verde, `flutter analyze` limpio | OK en pruebas. Probado en el teléfono solo lo anterior a este cambio. |
| 2026-12-19 | Informe de observación preventiva: transcripciones a la vista, datos del recorrido, hora y estado de cada hallazgo, lenguaje de posible falta (D-048); 403 pruebas en verde, `flutter analyze` limpio | OK en pruebas. Pendiente probarlo en el teléfono con una inspección real. |
| 2026-12-19 | Cambios de la API de develop (D-049): tipo casco y chaleco, texto escrito más transcripción, relectura antes de editar, timeout de 25 s y aviso de audio sin enviar; 405 pruebas en verde, `flutter analyze` limpio | OK en pruebas. Pendiente probarlo en el teléfono con una inspección real. |
| 2026-12-20 | Zoom con gestos en el video en vivo (vista a pantalla completa: pellizcar, arrastrar, doble toque); 408 pruebas en verde | OK en pruebas. Sin probar con imagen real: la inspección activa del servidor había quedado sin sesión de video. |
| 2026-12-20 | Elegir la cámara y el servidor sin recompilar (D-050): `source` en `/start`, plan B con el celular, cámara como texto en vivo, dirección del servidor en Ajustes; 425 pruebas en verde, `flutter analyze` limpio | OK en pruebas con HTTP falso. Falta probarlo en el teléfono y con el backend `feature/api-camera-source` integrado. |
| 2026-12-20 | Corregido el botón "Iniciar inspección" que quedaba girando para siempre tras finalizar una inspección (esperaba el cierre de la pantalla en vivo, que se reemplaza por el informe); excepción de `Ref` ya liberada en el panel de detección; 429 pruebas en verde, `flutter analyze` limpio | Reproducido en el teléfono con el monitor del servidor (el servidor cerró bien la inspección y no recibió ninguna nueva) y en una prueba. Falta repetirlo en el teléfono con el arreglo. Probablemente es también la causa del "queda cargando al finalizar" de antes. |
