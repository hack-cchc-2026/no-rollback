# Decisiones de la app móvil

Registro de decisiones técnicas y de producto de `apps/mobile`.

**Reglas del registro**

- Una decisión aceptada no se edita. Si cambia, se agrega una decisión nueva que indica a cuál reemplaza, y la
  anterior pasa a `REEMPLAZADA POR D-xxx` (es el único cambio permitido sobre ella).
- Estados: `ACEPTADA`, `PROPUESTA` (espera aprobación de Luis), `REEMPLAZADA`.
- Las decisiones menores y reversibles las toma el agente y las deja registradas. Las que cambian la maqueta o el
  alcance quedan `PROPUESTA` hasta que se aprueben.

---

## D-001 — Arquitectura Feature-First con MVVM simplificada

- **Fecha:** 2026-12-19 · **Estado:** ACEPTADA (indicada por Luis)
- **Contexto:** MVP de hackathon con tres personas en el repo; debe ser modular pero simple.
- **Decisión:** carpetas por funcionalidad (`features/<nombre>`) con `presentation`, `data` y `models`, más
  `core` para lo compartido. Riverpod para estado e inyección, GoRouter para navegación. El ViewModel es un
  `Notifier`/`AsyncNotifier` de Riverpod; los widgets solo leen estado y llaman métodos.
- **Motivo:** separa interfaz, estado y acceso a datos sin el costo de Clean Architecture estricta.
- **Alternativas:** Clean Architecture completa, BLoC, Provider. Descartadas por exceso de ceremonia o por no
  haber sido elegidas.
- **Consecuencias:** sin capa de casos de uso. La lógica de negocio vive en ViewModels y repositorios, nunca en
  widgets.

## D-002 — Los documentos viven en `apps/mobile/docs/`

- **Fecha:** 2026-12-19 · **Estado:** ACEPTADA
- **Contexto:** se pidió `docs/TAREAS.md` y `docs/DECISIONES.md`. `CLAUDE.md` del repo limita cada área a sus
  carpetas y trata la raíz como compartida.
- **Decisión:** ubicarlos en `apps/mobile/docs/`.
- **Motivo:** no tocar la raíz compartida y mantenerlos en el scope `mobile`.
- **Alternativas:** `docs/` en la raíz (exige PR aparte y aviso al equipo).
- **Consecuencias:** si el equipo prefiere una raíz común, basta moverlos.

## D-003 — Una sola rama larga para la app móvil

- **Fecha:** 2026-12-19 · **Estado:** ACEPTADA (indicada por Luis)
- **Contexto:** `CLAUDE.md` pide ramas de horas, no días. Son tres personas con un área cada una.
- **Decisión:** trabajar en `feature/mobile-app`, un commit por funcionalidad, con PR hacia `develop` por entregas.
- **Motivo:** evitar decenas de ramas con una sola persona por área.
- **Consecuencias:** hay que hacer `git merge origin/develop` al menos una vez al día y mantener los PR cerca de
  300 líneas. Conviene avisar a Leandro, que es quien aprueba.

## D-004 — Android primero, sin carpeta iOS por ahora

- **Fecha:** 2026-12-19 · **Estado:** ACEPTADA
- **Contexto:** el sistema de diseño habla de Android e iOS; el `README` de `apps/mobile` dice "Android primero"
  y el equipo desarrolla en Linux (no se puede compilar iOS).
- **Decisión:** `flutter create --platforms android`. Se evita código específico de plataforma para que iOS se
  pueda agregar después.
- **Consecuencias:** los permisos iOS (`Info.plist`) quedan pendientes (T-F8-06).

## D-005 — Tema oscuro primero; tema claro en la fase final

- **Fecha:** 2026-12-19 · **Estado:** ACEPTADA
- **Contexto:** la maqueta está en oscuro; el sistema de diseño define también una paleta clara y `Configuración`
  tiene un selector Oscuro/Claro.
- **Decisión:** todos los colores salen de un `ThemeExtension` con ambas paletas desde el inicio, pero solo se
  valida visualmente el oscuro hasta la fase 8. El selector de tema funciona de punta a punta cuando llegue el claro.
- **Consecuencias:** el selector aparece desde la fase 3 y se marca como pendiente mientras no exista el claro.

## D-006 — Tipografías empaquetadas como assets

- **Fecha:** 2026-12-19 · **Estado:** ACEPTADA, con un paso que requiere permiso
- **Contexto:** Manrope e IBM Plex Mono. La app se usa en obra, a veces sin internet.
- **Decisión:** empaquetar los archivos de fuente en `assets/fonts/` y no usar `google_fonts` en tiempo de
  ejecución.
- **Consecuencias:** Manrope (`Manrope-Variable.ttf`, 165 KB) se descargó de `github.com/google/fonts` con permiso de Luis el
  2026-12-19; IBM Plex Mono (Medium y SemiBold) se copió del paquete `fonts-ibm-plex` ya instalado. Ambas licencias OFL
  están en `assets/fonts/`. Manrope es una fuente variable declarada para los pesos 400 a 700; falta comprobar en pantalla que
  cada peso se aplique (T-F1).

## D-007 — Iconos Lucide

- **Fecha:** 2026-12-19 · **Estado:** ACEPTADA
- **Contexto:** el diseño exige iconos estilo Lucide y los HTML usan `data-lucide` (`hard-hat`, `shield-alert`,
  `scan-face`, etc.).
- **Decisión:** usar el paquete `lucide_icons_flutter` con los mismos nombres de la maqueta.
- **Consecuencias:** si un icono no existe en el paquete, se registra y se elige el más cercano.

## D-008 — Modelos inmutables escritos a mano, sin generación de código

- **Fecha:** 2026-12-19 · **Estado:** ACEPTADA
- **Decisión:** clases `final` con `copyWith`, `fromJson` y `toJson` manuales. Sin `freezed`, `json_serializable`
  ni `build_runner`.
- **Motivo:** menos dependencias y sin paso de generación para tres personas en un hackathon.
- **Consecuencias:** más texto repetitivo en los modelos; se compensa con pruebas de ida y vuelta JSON.

## D-009 — Persistencia local

- **Fecha:** 2026-12-19 · **Estado:** ACEPTADA
- **Decisión:** entidades (inspecciones, incidencias, informes, dispositivos) como JSON en el directorio de
  documentos de la app, detrás de un `LocalStore`; preferencias en `shared_preferences`; fotos y audios como
  archivos en `inspections/<id>/media/`, referenciados por ruta relativa.
- **Alternativas:** SQLite/Drift, Hive, Isar. Descartadas: exceden la necesidad actual.
- **Consecuencias:** los repositorios Mock cargan una semilla la primera vez y luego leen el estado guardado.
  Hay un "restablecer datos simulados".

## D-010 — Origen de datos centralizado en `AppConfig`

- **Fecha:** 2026-12-19 · **Estado:** ACEPTADA
- **Decisión:** `AppConfig.dataSource` (`mock` | `remote`), `apiBaseUrl` y `streamBaseUrl`. Un solo archivo de
  providers elige la implementación de cada repositorio. Las pantallas dependen solo de interfaces.
- **Consecuencias:** al llegar el backend se agregan clases `Http…Repository` y se cambia un valor. No se definen
  endpoints nuevos: solo existen hoy `GET /health` (API, puerto 8000) y el MJPEG del Vision Worker
  `http://<ip>:8001/streams/<sessionId>/processed` (puerto 8001).

## D-011 — Datos simulados identificados y coherentes

- **Fecha:** 2026-12-19 · **Estado:** ACEPTADA
- **Decisión:** una única semilla (`mock_seed.dart`) con identificadores estables (`INS-0042`, `INC-0101`,
  `DEV-XR04`), fuera de los widgets. Un indicador "Datos simulados" visible en Ajustes y en la cabecera de Inicio
  mientras `dataSource == mock`. Los números de los resúmenes se **calculan** desde las entidades, no se escriben
  a mano.
- **Motivo:** la maqueta tiene cifras que no cuadran entre pantallas (ver inconsistencias en `TAREAS.md`).

## D-012 — Contrato de video independiente del reproductor

- **Fecha:** 2026-12-19 · **Estado:** ACEPTADA
- **Decisión:** `LiveVideoSource` (interfaz) con estados `connecting`, `live`, `stalled`, `disconnected`, `error`
  y un `ValueListenable` de fotograma. `MjpegVideoSource` propia con `http` y análisis de marcadores JPEG
  (sin paquetes MJPEG de terceros). Una `SimulatedVideoSource` para pruebas. Un futuro `WebRtcVideoSource`
  implementa la misma interfaz.
- **Reglas:** el fotograma se repinta con `ValueListenableBuilder` + `RepaintBoundary` (no reconstruye la
  pantalla); si pasan N segundos sin fotograma el estado pasa a `stalled` y se muestra "Sin señal", nunca el
  último cuadro como si fuera video; `dispose` cierra el cliente HTTP. Las métricas llegan por otro provider.
- **Consecuencias:** el backend ya dibuja las cajas de detección dentro del video (`frame_renderer.py`), así que
  la app no las pinta en el stream real.

## D-013 — Fuente de video simulada claramente marcada

- **Fecha:** 2026-12-19 · **Estado:** ACEPTADA
- **Decisión:** cuando no hay URL de stream, la `SimulatedVideoSource` rota fotogramas de las imágenes de la
  maqueta con la insignia fija "SIMULADO" y cajas de detección dibujadas con `CustomPainter` solo en este modo.
- **Alternativas:** `video_player` con un clip local (no hay clip disponible).

## D-014 — Imágenes de Stitch como evidencia simulada

- **Fecha:** 2026-12-19 · **Estado:** ACEPTADA
- **Contexto:** la maqueta trae 14 PNG (25 MB) que son 5 imágenes únicas repetidas.
- **Decisión:** copiar las 5 únicas, convertidas a JPEG/WebP de menos de 250 KB, a `assets/mock/`. Los originales de
  `/home/naikodev/Desktop/Maqueta app no rollback/` no se modifican y no se versionan completos.
- **Consecuencias:** requiere una herramienta de conversión local (`cwebp` o ImageMagick); se verifica en T-F0-05.
  `CLAUDE.md` prohíbe versionar fotos de personas: antes de copiarlas se revisa si muestran personas
  identificables (R-03). Resultado: son imágenes sintéticas (generadas por IA, no personas reales) y 3 muestran rostros
  claros. Luis decidió el 2026-12-19 versionar las 5 (`assets/mock/`, 33 a 186 KB). Si el equipo lo objeta, se reemplazan.

## D-015 — Estados independientes

- **Fecha:** 2026-12-19 · **Estado:** ACEPTADA (requisito de Luis)
- **Decisión:** tres máquinas de estado separadas y sin dependencias entre sí: `InspectionSession`
  (borrador, activa, pausada, finalizada), `HardwareConnection` (desvinculado, conectando, conectado,
  desconectado, error) y `ReportGeneration` (sin informe, procesando, borrador, aprobado, error). Una
  inspección puede seguir activa si el hardware se desconecta.

## D-016 — "Cerrar sesión" se reemplaza por "Restablecer datos simulados"

- **Fecha:** 2026-12-19 · **Estado:** ACEPTADA
- **Contexto:** `Perfil` muestra "Cerrar sesión", pero no hay autenticación en el alcance ni pantalla de acceso.
- **Decisión:** el botón pasa a "Restablecer datos simulados" (con confirmación). Es un cambio de texto menor.
- **Motivo:** evitar un botón decorativo.

## D-017 — El resumen "Cumpl. EPP 92%" cambia de texto

- **Fecha:** 2026-12-19 · **Estado:** ACEPTADA (aprobada por Luis, 2026-12-19)
- **Contexto:** `CLAUDE.md` dice que la app no certifica cumplimiento y que `UNKNOWN` nunca cuenta como
  cumplimiento. La maqueta muestra "Cumpl. EPP 92%" en el informe y "Cumplimiento 94%" en el perfil.
- **Propuesta:** renombrar a "Detecciones sin hallazgo" (porcentaje de detecciones EPP sin incidencia revisada) y
  mostrar siempre "Requiere revisión humana" en incidencias y borradores.
- **Alternativa:** dejar el texto de la maqueta (contradice la regla del repo).

## D-018 — Categorías de incidencia fuera del contrato de visión

- **Fecha:** 2026-12-19 · **Estado:** ACEPTADA (aprobada por Luis, 2026-12-19)
- **Contexto:** `contracts/detection-event.schema.json` solo define `POSSIBLE_MISSING_HELMET` y
  `POSSIBLE_MISSING_VEST`. La maqueta además muestra "Andamio sin baranda" (crítico, "IA · 96%") y "Tablero
  eléctrico abierto".
- **Propuesta:** el modelo tiene `IncidentSource` (`vision` o `manual`) y `IncidentType` abierto. Casco y
  chaleco vienen de visión; baranda, tablero y similares se muestran como hallazgos **manuales** (registrados por
  voz o texto del supervisor) y la etiqueta "IA · 96%" solo aparece en los de visión. Se marcan como simulados.
- **Alternativa:** mantener "IA" en todos (presenta como detectado algo que el backend no detecta hoy).

## D-019 — Pantallas que no existen en la maqueta

- **Fecha:** 2026-12-19 · **Estado:** ACEPTADA (aprobada por Luis, 2026-12-19)
- **Contexto:** el flujo pedido necesita pantallas que Stitch no generó: crear inspección, escáner QR, detalle de
  incidencia, observaciones y fotos de la sesión, procesamiento del informe, edición del borrador (resumen,
  hallazgos confirmar/descartar), aprobación, configuración de URL de stream y detalle de sesión del historial.
- **Propuesta:** componerlas con los mismos componentes, colores y patrones de Stitch (hojas inferiores,
  tarjetas, chips), sin introducir elementos visuales nuevos. Se muestran a Luis como capturas antes de pulirlas.
- **Alternativa:** pedir las pantallas faltantes a Stitch primero.

## D-020 — Video en vivo del backend; cámara del teléfono para fotos, QR y video de evidencia

- **Fecha:** 2026-12-19 · **Estado:** ACEPTADA (aprobada por Luis, con ampliación: video de evidencia)
- **Contexto:** la pantalla en vivo permite elegir "Cámara del casco" o "Cámara del celular", y la app no procesa ni
  retransmite video (`CLAUDE.md`). `FRAME_SOURCE` del worker admite `esp32` y `phone`, pero no hay contrato de cómo
  el teléfono entrega su video. Luis pidió además poder grabar video de evidencia, fotos y leer QR con el teléfono.
- **Decisión:** el video mostrado en la inspección es siempre el MJPEG procesado del Vision Worker; el selector
  solo informa la fuente configurada y la app no envía video. La cámara del teléfono (`camera`) se usa para fotos,
  video de evidencia y QR. En modo simulado, la "cámara del celular" muestra la vista previa real sin detecciones.
- **Video de evidencia y privacidad:** `CLAUDE.md` exige que todo video guardado lleve los rostros tapados y la
  app no puede tapar rostros. Por eso el video de evidencia: pide aviso de consentimiento antes de grabar, queda
  marcado "Sin protección de rostros", se guarda solo en el teléfono (fuera de git), no se sube y no se usa en
  informes hasta que el backend lo procese. Tiene indicador visible mientras graba, y inicio y fin explícitos.
- **Pendiente con quien lleva visión:** cómo se cambia la fuente del worker y cómo se procesaría el video subido.

## D-021 — Voz: grabación real, transcripción simulada

- **Fecha:** 2026-12-19 · **Estado:** ACEPTADA (aprobada por Luis, 2026-12-19)
- **Contexto:** la maqueta muestra transcripción en vivo y respuestas de IA. El teléfono no ejecuta IA y no hay
  endpoint de transcripción. Se pidió grabación y reproducción reales.
- **Propuesta:** grabar audio real (m4a) a archivo local, con indicador visible y botón de inicio y fin.
  El texto de la observación es editable; la "transcripción" y las respuestas de la IA son simuladas y llevan la
  etiqueta "Simulado" hasta que exista el backend. No hay grabación continua.
- **Alternativa:** transcripción en el dispositivo con `speech_to_text` (usa el motor de Google, funciona mal
  sin conexión y no coincide con el flujo de backend).

## D-022 — Exportar y compartir el informe

- **Fecha:** 2026-12-19 · **Estado:** ACEPTADA (aprobada por Luis, 2026-12-19)
- **Contexto:** la maqueta muestra "Compartir" y "Exportar PDF". El flujo de Luis termina en aprobar y consultar
  el historial.
- **Propuesta:** prioridad baja (P2). Si se aprueba, generar un PDF local con `pdf` y compartirlo con
  `share_plus`. Hasta entonces los botones permanecen ocultos en el informe, no como botones sin acción.

## D-023 — Importar Material desde `material_ui`

- **Fecha:** 2026-12-19 · **Estado:** ACEPTADA
- **Contexto:** Flutter 3.50 genera proyectos con `package:material_ui/material_ui.dart`; `package:flutter/material.dart`
  sigue existiendo pero está marcado como obsoleto.
- **Decisión:** usar `material_ui` en todo el código de la app.
- **Consecuencias:** `material_ui` es una dependencia directa. Algunos paquetes de terceros aún importan
  `flutter/material.dart`, lo que es compatible.

## D-024 — Las dependencias se agregan en la fase que las usa

- **Fecha:** 2026-12-19 · **Estado:** ACEPTADA
- **Contexto:** `CLAUDE.md` prohíbe dependencias "por si acaso". `TAREAS.md` listaba todos los paquetes desde F0.
- **Decisión:** en F0 solo se instalan `flutter_riverpod`, `go_router`, `lucide_icons_flutter` y `material_ui`.
  `camera`, `mobile_scanner`, `record`, `just_audio`, `permission_handler`, `path_provider`,
  `shared_preferences`, `connectivity_plus`, `http`, `intl` y `mocktail` se agregan cuando una tarea los necesita.
- **Consecuencias:** cada fase puede tocar `pubspec.yaml` y `pubspec.lock`.

## D-025 — Las pruebas de widgets cargan las fuentes reales

- **Fecha:** 2026-12-19 · **Estado:** ACEPTADA
- **Contexto:** `flutter test` usa una fuente de prueba con glifos muy anchos y produce falsos desbordes.
- **Decisión:** `test/helpers/load_fonts.dart` carga Manrope e IBM Plex Mono desde `assets/fonts/`; las pruebas de
  layout lo llaman en `setUpAll`.
- **Consecuencias:** las pruebas de desborde reflejan los anchos reales. Siguen sin reemplazar la revisión en un
  dispositivo (T-F8-05).

## D-026 — Las preferencias se guardan en el `JsonStore`, no en `shared_preferences`

- **Fecha:** 2026-12-19 · **Estado:** ACEPTADA · **Reemplaza parcialmente a D-009** (solo la parte de preferencias)
- **Contexto:** D-009 indicaba `shared_preferences` para los ajustes. Con el `JsonStore` ya existente, una segunda
  dependencia no aporta nada.
- **Decisión:** las preferencias son el documento `preferences` del mismo `JsonStore`. "Restablecer datos simulados" no
  las borra (el tema o la URL del stream no deben perderse al reiniciar la demo).
- **Consecuencias:** no se agrega `shared_preferences`. El resto de D-009 sigue vigente.

## D-027 — Semilla coherente y cifras derivadas

- **Fecha:** 2026-12-19 · **Estado:** ACEPTADA · **Precisa a D-011**
- **Decisión:** la semilla (`mock_seed.dart`) define 6 inspecciones (4 hoy, 2 ayer), 5 incidencias, 5 evidencias, 1
  observación, 2 acciones, 5 informes y el kit ESP32-CAM + ESP32-S3. Las fechas son relativas a "ahora". Las cifras de
  Inicio, Incidencias, Historial, Informe y Perfil se calculan desde estas entidades.
- **Cambios frente a la maqueta:** las horas de las incidencias se movieron dentro de la ventana de su inspección
  (la maqueta ponía una incidencia a las 10:42 en una inspección de 08:30 a 08:54). Los números del resumen son los
  que salen de la semilla (hoy: 4 inspecciones, 4 detectadas, 1 resuelta), no 4, 7 y 5; los contadores de Incidencias
  (2 críticas, 4 advertencias, 11 resueltas) tampoco se reproducen. El informe #42 sí cuadra: 3 hallazgos, 1 crítico y 2
  advertencias de EPP. El borrador del #42 queda sin revisar para poder mostrar la edición y la aprobación.
- **Reglas de datos:** una sola inspección activa a la vez; un informe solo se genera para una inspección finalizada;
  aprobar exige que ningún hallazgo esté pendiente; un informe aprobado no se edita; la evidencia de video del teléfono
  lleva `unprotectedFaces`.

## D-028 — Pantallas de lectura: alcance del informe, restablecer datos y hojas inferiores

- **Fecha:** 2026-12-19 · **Estado:** ACEPTADA
- **Informe:** la ruta `/reports/:id` recibe el id de la **inspección**. En la fase 3 es de solo lectura: resumen,
  hallazgos con su decisión, observaciones y acciones. Si no existe, ofrece "Generar borrador" (simulado y etiquetado).
  La edición y la aprobación llegan en F7. No se crea una pantalla de detalle de sesión aparte: "Ver informe" la cubre.
- **Restablecer datos simulados:** vive en Perfil (donde la maqueta tenía "Cerrar sesión", D-016) y solo aparece con
  datos simulados. Las preferencias se conservan (D-026).
- **Alertas y sincronización:** los interruptores guardan la preferencia y su texto dice qué hacen hoy: las alertas son
  solo dentro de la app, sin notificaciones push, y la sincronización aún no existe (M-12).
- **Hojas inferiores:** se abren sobre el navegador raíz; desde una pestaña quedaban debajo de la barra inferior.
- **Cifras del día y del mes:** se calculan desde inspecciones e incidencias (D-011). "Cumplimiento" del Perfil se
  reemplaza por "Resueltos" (D-017). No se muestra la versión de la app: aún no hay una fuente única para el número.

## D-029 — Vista en vivo: hallazgos manuales, tráfico HTTP y recursos

- **Fecha:** 2026-12-19 · **Estado:** ACEPTADA · **Aplica D-012, D-013 y D-020**
- **Fuente de video:** la URL de Ajustes manda sobre `STREAM_URL`; sin ninguna, se usa la fuente simulada con la insignia
  "SIMULADO". Con URL, la app no dibuja cajas (el worker ya las pone en el video) y el panel de detección avisa que el
  worker aún no entrega contadores. Elegir "Cámara del celular" solo cambia la fuente informada, no el video mostrado.
- **Detecciones simuladas:** no crean incidencias. Solo se dibujan y cuentan en pantalla, marcadas como simuladas, para
  no meter datos falsos en el historial ni en los informes.
- **Hallazgos manuales:** botón "Registrar" en la vista en vivo. Solo ofrece tipos manuales (baranda, tablero, otro);
  casco y chaleco siguen siendo exclusivos de visión (D-018). Así una sesión nueva puede tener hallazgos y informe.
- **Recursos:** el video se detiene al pausar la inspección o al pasar la app a segundo plano, y se cierra al salir de
  la pantalla. Mientras otra pantalla se apila encima (por ejemplo un detalle de incidencia) el video sigue activo.
- **Android:** se declara `INTERNET` y `usesCleartextTraffic`, porque el worker y las placas se sirven por `http://` en la
  red local y Android 9+ lo bloquea por defecto. Es un riesgo aceptado para el MVP: no usar redes no confiables.

## D-030 — Funciones nativas: asistente, evidencia y permisos

- **Fecha:** 2026-12-19 · **Estado:** ACEPTADA · **Aplica D-020 y D-021**
- **Servicios:** permisos, cámara, grabadora, reproductor y almacenamiento van detrás de interfaces
  (`core/native`) y se sustituyen en las pruebas. Los archivos quedan en `Documentos/obravision/inspections/<id>/media/`,
  fuera de git y sin subirse.
- **Permisos:** se piden al usar la función, no al abrir la app. Si el sistema ya no vuelve a preguntar, el diálogo lleva
  a los ajustes del teléfono. El micrófono es opcional para video: sin permiso, se graba sin audio y se avisa.
- **Asistente:** la grabación de voz es real; la transcripción que aparece en el cuadro de texto es un texto de
  ejemplo marcado "Transcripción simulada", editable (al editarlo la marca desaparece) y desactivable con la preferencia
  de transcripción automática. La respuesta del agente son reglas por palabras clave, marcada "Simulado".
- **Confirmación humana:** el agente solo propone. "Confirmar" crea un hallazgo manual (nunca de visión) y una acción
  correctiva confirmada, ligados entre sí, que entran al informe. Las fotos adjuntas quedan ligadas al hallazgo.
- **Fotos y rostros:** las fotos no llevan la marca de rostros (son imágenes fijas de riesgos); el video sí y nunca va al
  informe. Si el equipo decide que las fotos de personas también deben marcarse, es un cambio de una línea.
- **Compilación:** `permission_handler_android` exige compilar contra la API 37, por eso `compileSdk = 37`.
- **Límite conocido:** las respuestas del agente de esta pantalla no se guardan; al salir quedan solo la observación y lo
  que se haya confirmado.

## D-031 — Revisión y aprobación del informe

- **Fecha:** 2026-12-19 · **Estado:** ACEPTADA · **Aplica D-022**
- **Revisión obligatoria:** no se puede aprobar mientras haya hallazgos "Por revisar". El botón queda deshabilitado y la
  pantalla dice cuántos faltan. Toda incidencia requiere decisión humana.
- **Descartar:** un hallazgo descartado se tacha y deja de contar en las cifras del informe, pero no se borra del
  historial de incidencias. Se puede deshacer mientras el informe sea borrador.
- **Texto:** al editar el resumen desaparece la etiqueta "Resumen simulado", porque ya lo escribió una persona.
- **Aprobar:** pide confirmación, es irreversible y deja el informe de solo lectura. El Historial muestra "Informe
  aprobado" o "Informe en borrador".
- **Pendiente:** exportar y compartir PDF siguen ocultos (D-022).

## D-032 — Contraste de la paleta y tema claro

- **Fecha:** 2026-12-19 · **Estado:** ACEPTADA · **Completa D-005: tema claro y en dos colores del oscuro**
- **Problema:** una prueba de contraste de la paleta (mínimo 4,5:1) falló: el amarillo de marca sobre superficies claras daba
  1,6:1 y los colores semánticos como texto daban entre 2,0 y 3,3:1.
- **Tema claro:** el color primario pasa a un dorado oscuro `#7A5900` con contenido blanco; seguro, advertencia, peligro,
  información y error usan tonos más oscuros con contenido blanco.
- **Tema oscuro:** el peligro sube a `#FA8C8C` y la información a `#7DB8FF`, que antes quedaban justo bajo el mínimo como
  texto sobre fondo teñido. El resto no cambia.
- **Barra inferior y chips:** crecen con la fuente grande en vez de recortarse, y sus áreas táctiles miden al menos 48 px.
- **Límite:** el contraste se comprueba sobre la paleta; falta verlo en un teléfono, sobre todo la barra translúcida.

## D-033 — Reproductor del video de evidencia con `video_player`

- **Fecha:** 2026-12-19 · **Estado:** ACEPTADA (pedida por Luis) · **Aplica D-020 y D-024**
- **Contexto:** el video que graba el teléfono solo se guardaba; al tocar su miniatura no pasaba nada y no había forma
  de comprobar lo grabado.
- **Decisión:** pantalla `/inspection/video` con reproducir, pausar, barra para mover y contador. Usa el paquete
  oficial `video_player` (única dependencia nueva). Se pausa al pasar la app a segundo plano y libera el reproductor al
  salir. Si el archivo no existe muestra "No se pudo reproducir" con "Reintentar". El aviso "Sin protección de
  rostros" se mantiene visible.
- **Alternativas:** `just_audio` (no dibuja video), `chewie` (agrega controles que no se necesitan), abrir el archivo
  con otra app (el video saldría del control de la app, contra D-020).
- **Consecuencias:** la reproducción sigue siendo local; el video no se sube ni entra a informes. Las pruebas
  usan una plataforma de video falsa (`video_player_platform_interface` como dependencia de desarrollo). El sonido por
  el altavoz no se pudo verificar por `adb`.

## D-034 — Estado vacío del asistente con frases de ejemplo

- **Fecha:** 2026-12-19 · **Estado:** ACEPTADA (aprobada por Luis) · **Aplica D-021**
- **Contexto:** la pantalla del agente sin conversación era un bloque vacío con una línea de texto, y quien la usaba por
  primera vez no sabía qué escribir o dictar.
- **Decisión:** mientras no haya mensajes se muestra un título, la explicación y 4 frases de ejemplo tocables. Tocar una
  frase solo **llena el campo de texto**: la persona la edita y la envía. Las frases son texto fijo, no sugerencias
  calculadas.
- **Motivo:** mantiene la regla de que el agente solo propone y una persona confirma, y sirve para mostrar el flujo en
  una demostración.
- **Consecuencias:** las respuestas del agente siguen simuladas y marcadas como tal.

## D-035 — Integración con la API detrás de las interfaces actuales

- **Fecha:** 2026-12-19 · **Estado:** ACEPTADA (pedida por Luis) · **Aplica D-010**
- **Contexto:** el backend ya expone inspecciones, incidencias y el borrador del informe, pero no cubre pausa,
  observaciones, evidencia del teléfono, hallazgos manuales, resolución ni aprobación.
- **Decisión:** con `DATA_SOURCE=remote` hay repositorios `Remote*` para inspecciones, incidencias e informes. Todo lo
  que no tiene endpoint sigue en una base local **separada** (`local_db`, sin los datos de demostración), donde se
  copia cada inspección e incidencia leída de la API para que esos registros se asocien a ella. Perfil, kit y asistente
  siguen locales en los dos modos. La latencia artificial solo se aplica al modo simulado.
- **Mapeos acordados (reversibles):** severidad por tipo (sin casco crítica, sin chaleco advertencia); `CONFIRMED` es
  "en curso" y `DISMISSED` "resuelta"; resolver confirma en el servidor y cierra en el teléfono; el informe del
  servidor llega sin decisiones, y revisar, editar y aprobar ocurren en el teléfono hasta que haya endpoint.
- **Alternativas:** modelos distintos para la API (obligaba a cambiar pantallas); cliente sin base local (los
  registros del teléfono no tendrían dónde colgarse).
- **Consecuencias:** la aprobación del informe **no llega al servidor** y no se debe presentar como tal. El kit se
  toma de `KIT_ID` hasta tener el QR. Probado solo con un servidor falso; falta una prueba contra el servidor real.


## D-036 — Reportes por período y patrones: por hora, sector y tipo de EPP, nunca por persona

- **Fecha:** 2026-12-19 · **Estado:** ACEPTADA (plan aprobado por Luis) · **Aplica D-035**
- **Contexto:** la maqueta agrega Reporte diario, Reporte semanal y Patrones de seguridad. `develop` ya expone
  `GET /api/summaries` y `GET /api/patterns` (`backend/API.md`), calculados sin IA.
- **Decisión:** los modelos de la app (`features/analytics`) tienen la misma forma que esas respuestas. Los
  agrupan hora, día, sector y tipo de EPP; ningún modelo, pantalla ni texto agrupa o clasifica por persona
  (`trackId` no se usa). El cumplimiento solo se muestra si llega `ppeTime`; `unknownMs` se muestra aparte como
  "sin evidencia" y nunca suma como cumplimiento. La semana va de lunes a domingo, igual que el backend.
- **Modo simulado:** `MockAnalyticsRepository` calcula resumen y patrones con las mismas reglas del backend (mínimo
  5 casos, 3 días y ventana de 90 minutos) sobre una lista de casos de ejemplo. Con `DATA_SOURCE=remote` se usará
  la API (fase siguiente).
- **Alternativas:** cifras fijas escritas a mano para cada pantalla (no se mantienen coherentes entre diario,
  semanal y patrones y no respetan los filtros).

## D-037 — Recomendaciones con IA y extracción de observaciones: las genera el backend

- **Fecha:** 2026-12-19 · **Estado:** ACEPTADA (plan aprobado por Luis)
- **Contexto:** la maqueta muestra recomendaciones por día y semana, un detalle editable con fuentes y una
  transcripción de la que se extraen observaciones. No hay endpoint (`docs/propuesta-endpoints-backend.md`).
- **Decisión:** Flutter nunca llama a Claude ni a GPT y no guarda claves. La app define contratos tipados
  (`Recommendation` con `sources`: inspección, incidencia, foto, momento de video, fragmento de transcripción y
  patrón; extracción de observaciones) y los implementa con datos de ejemplo marcados "Simulado" hasta que backend
  acuerde la forma. Una recomendación se edita, valida o descarta en el teléfono y nunca se aplica sola. Lo
  extraído del audio es una observación del supervisor, nunca una detección de YOLO.
- **Consecuencias:** cuando backend publique los endpoints se agrega la implementación remota sin tocar pantallas.
  La parte de D-021 sobre la transcripción simulada se reemplazará al integrar las observaciones por API.

## D-038 — Datos de ejemplo de los reportes: coherentes y corregidos respecto de la maqueta

- **Fecha:** 2026-12-19 · **Estado:** ACEPTADA (decisión menor del agente, reversible)
- **Contexto:** la maqueta se hizo sin cruzar cifras. La semana "12–18 DIC" era de sábado a viernes con un gráfico
  de lunes a sábado; "‑14%" no coincidía con 24 casos contra 26; el diario decía "12 inspecciones" y listaba 2.
- **Decisión:** una sola lista de casos de ejemplo alimenta las tres pantallas. Conserva las cifras de la maqueta
  (día: 2 sin casco y 4 sin chaleco en 12 inspecciones y 4 h 12 min; semana: 17 sin chaleco y 7 sin casco contra 15
  y 11, 48 inspecciones y 16 h 40 min; foco de chaleco en Sector B · Acopio de 14:00 a 15:30 con 9 casos y 53%;
  casco en Nivel 3 de 9:30 a 11:00). Se corrige la semana (lunes a viernes) y la variación total, que se calcula
  (‑8%). Las fechas se ubican respecto del último viernes anterior a hoy.
- **Consecuencias:** los datos de ejemplo no incluyen el proyecto "Obra Demo" del servidor ni se mezclan con la
  semilla de inspecciones; se unirán cuando las recomendaciones apunten a inspecciones reales (fase 4).

## D-039 — Reportes diario y semanal dentro del Historial

- **Fecha:** 2026-12-19 · **Estado:** ACEPTADA (decisión menor del agente, reversible)
- **Decisión:** Historial pasa a tener tres pestañas (Inspecciones, Día, Semana) y los reportes completos se abren en
  rutas hijas de `/history`, así la barra inferior sigue visible como en la maqueta. El día de apertura es el último
  viernes de los datos de ejemplo (modo simulado) u hoy (modo remoto). El nombre del proyecto que se pide al servidor
  puede fijarse con `--dart-define=ANALYTICS_PROJECT=...` porque el servidor de demostración usa "Obra Demo (datos
  simulados)" y no el proyecto activo de la app. Los textos de resumen de las pantallas se calculan con los conteos
  (no son IA). El bloque de recomendaciones y la evidencia con imágenes llegan en la fase 4.

## D-040 — Recomendaciones IA: contrato en la app, implementación simulada

- **Fecha:** 2026-12-19 · **Estado:** ACEPTADA (decisión menor del agente, reversible)
- **Decisión:** `features/recommendations` define el contrato (`Recommendation`, `SourceRef` con incidencias, fotos,
  momentos de video, fragmentos de transcripción, patrones e inspecciones) y `RecommendationRepository`. Mientras el
  backend no publique los endpoints (D-037) se usa `MockRecommendationRepository` en memoria, en modo simulado y remoto,
  y todo texto se marca "Simulado". La app solo edita, valida o descarta; nunca llama a un proveedor de IA. Editar un
  texto lo pasa a origen humano y conserva el original. Se reemplaza "Aprobar" de la maqueta por "Validar" (coincide con
  el estado `VALIDATED` propuesto al backend); el plan semanal se aprueba con el mismo botón.
- **Consecuencias:** las fuentes de ejemplo apuntan a inspecciones e incidencias de la semilla, así los enlaces abren
  algo real. Las fechas de la semilla son relativas a hoy y las del reporte al último viernes, por eso difieren hasta
  que ambos conjuntos se unan. Los fragmentos de audio y video llevan a la fase 5.

## D-041 — Grabaciones: reproductor real, extracción de observaciones simulada

- **Fecha:** 2026-12-19 · **Estado:** ACEPTADA (decisión menor del agente, reversible)
- **Decisión:** `features/recordings` lista las observaciones de voz de todas las inspecciones y abre su detalle
  (reproductor, transcripción editable, observaciones extraídas, acciones sugeridas y enlace a la recomendación que
  cita ese audio). La reproducción es real (`just_audio`) con búsqueda y velocidad (0.75x a 2.0x). La extracción de
  hallazgos pasa por `ObservationInsightsService`; hasta que el backend la ofrezca (D-037) la implementa
  `RuleBasedInsightsService` con reglas simples en español y todo se marca "Extracción simulada". Lo extraído es
  siempre una observación del supervisor: casco en azul, chaleco en amarillo y el resto como "Nota manual (sin
  detección YOLO)". Corregir la transcripción vuelve a leer las observaciones. Las acciones sugeridas se marcan solo
  en pantalla.
- **Consecuencias:** la semilla suma `OBS-0002` (audio de ejemplo sin archivo: el reproductor lo dice y no falla). Como
  no se subió `seedVersion`, los teléfonos con datos guardados no la ven hasta borrar los datos de la app. La app no
  llama a ningún proveedor de IA ni guarda claves. La grabación nueva sigue haciéndose en el agente inteligente.

## D-042 — Observaciones y fotos por la API en modo remoto

- **Fecha:** 2026-12-19 · **Estado:** ACEPTADA (decisión menor del agente, reversible)
- **Decisión:** con `DATA_SOURCE=remote`, las observaciones de una inspección del servidor se crean con
  `POST /observations` (multipart), se listan con `GET`, se corrigen con `PATCH` y se reintenta la transcripción con
  `POST /transcription`. Si la observación trae audio, se sube solo el audio: el texto de relleno del teléfono nunca se
  envía como si lo hubiera escrito el supervisor. Mientras el servidor transcribe, `text` queda vacío y la pantalla
  muestra "Transcribiendo". Las fotos del teléfono suben con `POST /photos` (el servidor tapa los rostros); si falla,
  la foto queda en el teléfono y se reintenta en la siguiente lectura (`Evidence.uploaded`). El video del teléfono no
  se sube. Sin conexión, la lista muestra lo que ya hay guardado. Las inspecciones locales (`INS-`) no usan la red.
- **Consecuencias:** `Observation` suma `transcription` y `transcriptionError`; el informe ignora observaciones sin
  texto. Falta corregir y aprobar el informe (`PUT` y `approve`): el informe local no guarda gravedad por hallazgo ni
  la versión del servidor, y eso se resuelve en T-F9-07b. No se probó contra el servidor real porque escribir en él
  necesita tu visto bueno.

## D-043 — Informe: corregir y aprobar por la API

- **Fecha:** 2026-12-19 · **Estado:** ACEPTADA (decisión menor del agente, reversible)
- **Decisión:** un informe escrito por la API guarda la versión, el título y los hallazgos del servidor (`Report.remote`).
  Al guardar, la app primero envía la revisión de cada hallazgo (`PATCH /incidents`: confirmado, descartado o por
  revisar) y luego el `PUT /report` con la lista completa: los hallazgos descartados no van, así el servidor los quita.
  Al aprobar, guarda primero y envía `POST /report/approve` con la versión que devolvió el `PUT`. La gravedad sigue la
  regla de la app (sin casco crítico, sin chaleco advertencia) hasta que la pantalla permita elegirla. Un 409 explica
  que el informe cambió en el servidor. Los informes sin datos del servidor se siguen guardando solo en el teléfono.
- **Consecuencias:** quitar una acción sugerida del informe envía esa recomendación en `null`. El texto del informe
  que escribe el supervisor se envía como `supervisorNotes`. Pendiente: elegir la gravedad por hallazgo en la pantalla
  y probar todo contra el servidor real, que necesita tu visto bueno porque escribe datos.

## D-044 — HTTP en claro solo en compilaciones debug

- **Fecha:** 2026-12-19 · **Estado:** PROPUESTA (necesita acuerdo con el equipo)
- **Contexto:** el servidor y el kit responden por HTTP en la red local y Android lo bloquea desde la versión 9; en el
  teléfono la app decía "Sin conexión" aunque el servidor respondía.
- **Decisión tomada ahora:** `usesCleartextTraffic` solo en el manifiesto de debug. Una compilación de release seguirá
  bloqueando HTTP hasta que se decida: permitirlo solo para direcciones privadas con una configuración de red
  (`network_security_config`) o poner HTTPS en el servidor.

## D-045 — Con el servidor real no se muestra nada simulado

- **Fecha:** 2026-12-19 · **Estado:** ACEPTADA (decisión menor del agente, reversible)
- **Decisión:** con `DATA_SOURCE=remote` la app solo muestra lo que viene de la API. Sin endpoint, la función queda
  vacía u oculta: recomendaciones (repositorio vacío), sugerencias del agente, extracción de observaciones desde el
  audio, estado del kit y dispositivos, proyecto activo en el inicio, y el video simulado (aparece "Video detenido").
  La transcripción de relleno del teléfono tampoco se genera: un audio se sube solo y el servidor lo transcribe.
- **Consecuencias:** el modo simulado no cambia. Siguen siendo locales, sin endpoint: el perfil del supervisor, la lista
  de proyectos que se usa al crear una inspección, las preferencias y las acciones correctivas.


## D-046 — Con el servidor real, primero se revisa y después se genera el informe

- **Fecha:** 2026-12-19 · **Estado:** ACEPTADA (acordada con quien mantiene el backend)
- **Decisión:** al finalizar una inspección con `DATA_SOURCE=remote` ya no se pide el informe. La pantalla del informe
  lista las incidencias para confirmarlas o descartarlas (detalle de la incidencia) y solo permite generar el borrador
  cuando no queda ninguna pendiente. Si después se cambia una revisión, el informe avisa que quedó desactualizado y
  ofrece generarlo de nuevo, advirtiendo que se pierden las correcciones (`POST /report` otra vez). El modo simulado
  sigue preparando el borrador al finalizar.
- **Otros cambios:** el detalle de la incidencia muestra todas las `photoUrls` (recorte y fotograma completo) con zoom
  y deslizamiento, y "Ver en el video" abre `videoUrl` 3 segundos antes de `startedMs`. Las observaciones ya no se copian
  en `supervisorNotes`: llegan como hallazgos y ese campo queda para lo que escribe el supervisor. La transcripción se
  corrige desde el detalle de la grabación (`PATCH /api/observations/{id}`), antes de generar el informe.
- **Consecuencias:** los informes guardados antes de este cambio pueden traer observaciones en las notas; se arreglan
  generándolos de nuevo. `trackId` no se usa ni se muestra.

## D-047 — La app no cuenta personas, solo posibles faltas

- **Fecha:** 2026-12-19 · **Estado:** ACEPTADA (sigue el contrato de `backend/API.md`)
- **Decisión:** el panel de detección de la inspección en vivo ya no muestra "Personas" ni "Sin hallazgo": solo
  "Posibles faltas". `trackId` no se lee. Una incidencia de visión sin fotos avisa que no las tiene y deja decidir con el
  video. `photoUrls` se muestra en el orden del servidor: primero el recorte de la persona y luego la escena completa.
- **Consecuencias:** el video en vivo ya usaba el `streamUrl` de `/start` (D-045). Una falta repetida en menos de 30 s
  llega como una sola incidencia; la app no la agrupa por su cuenta.

## D-048 — El informe sigue el modelo de observación preventiva

- **Fecha:** 2026-12-19 · **Estado:** ACEPTADA (a partir de lo conversado con una prevencionista de riesgos)
- **Decisión:** el documento se llama "Informe de observación preventiva". Muestra los datos del recorrido (obra, sector,
  profesional, fecha y horario), las observaciones del recorrido con su transcripción a la vista (se actualiza sola
  mientras el servidor transcribe y cada nota se puede corregir antes de aprobar), y cada hallazgo con su hora y su
  estado ("Pendiente de revisión", confirmado o descartado). Las notas escritas por la persona se llaman "Observaciones
  del profesional".
- **Criterio de lenguaje:** los hallazgos son "posibles faltas" observadas; la app no atribuye causas ni
  responsabilidades. El informe aclara que la causa y las medidas preventivas las determina el profesional.
- **Pendiente (no hecho todavía):** causa por hallazgo (no quiere, no puede, no sabe), responsable y plazo de cada
  medida, estado de seguimiento y sugerencias de charlas de cinco minutos. Necesitan campos nuevos en la API del informe;
  la decisión de cómo guardarlos es del backend.

## D-049 — Una incidencia por persona y texto escrito más transcripción

- **Fecha:** 2026-12-19 · **Estado:** ACEPTADA (sigue el contrato de `backend/API.md`)
- **Decisión:** `POSSIBLE_MISSING_HELMET_AND_VEST` es un tipo nuevo ("Posible falta de casco y chaleco", crítica). El
  título sale de `typeName` del servidor, así que un tipo futuro se muestra bien. El tipo se actualiza al volver a
  consultar mientras la incidencia no esté revisada. Con audio, el servidor deja el texto escrito y agrega la
  transcripción al final; la app muestra el texto escrito también mientras transcribe o si falló.
- **Seguridad de la edición:** antes de corregir una nota se vuelve a leer del servidor, porque guardar reemplaza todo
  el texto y podría borrar la transcripción que llegó después.
- **Otros:** el tiempo de espera de la API sube de 10 a 25 segundos (iniciar y detener pueden tardar). Al salir del
  asistente con una nota de voz grabada y sin enviar, la app avisa antes de perderla. No avisa si se cambia de pestaña.

## D-050 — Elegir la cámara y el servidor desde la app

- **Fecha:** 2026-12-20 · **Estado:** ACEPTADA (sigue el plan de backend `feature/api-camera-source`, aún por integrar)
- **Decisión:** al iniciar, la app envía `{"source": "esp32"}` (casco) o `{"source": "push"}` (segundo celular) a
  `POST /api/inspections/{id}/start`. La API no devuelve la cámara, así que la elegida se guarda al crear y se conserva
  en cada lectura posterior (también en el listado).
- **Plan B:** si el inicio falla con el servidor de visión (503), la inspección queda `FAILED` en el servidor y la app
  ofrece "Usar cámara del celular". Repite `start` con el mismo id (`NewInspection.retryOf`), sin crear otra inspección ni
  volver a llenar el formulario. Si se cambia el proyecto o el sector antes de reintentar, se descarta ese id. Una caída
  de la conexión no se culpa a la cámara.
- **En vivo:** con el servidor real la cámara se muestra como texto, porque el servidor no cambia de cámara con la
  inspección en curso. Con datos simulados sigue el selector.
- **Dirección del servidor:** se puede cambiar en Ajustes (solo con datos reales) sin recompilar y se lee en `main()`
  antes de la primera consulta. Se prueba con `GET /api/inspections?limit=1`; si no responde, se guarda con una segunda
  pulsación, porque justo después de cambiar de red el servidor suele tardar en aparecer. No se permite con una
  inspección en curso, salvo que el servidor anterior no responda (el caso normal al cambiar de red). Vacía vuelve a
  `API_BASE_URL`.
- **Decisión menor del agente:** reintentar con otra cámara solo se ofrece tras un fallo del casco, y el aviso con la
  dirección de `/camera` solo aparece con datos reales.
