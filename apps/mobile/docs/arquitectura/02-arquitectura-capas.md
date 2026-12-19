# 2. Arquitectura en capas

La app sigue **Feature-First con MVVM simplificada** (D-001): el código se agrupa por funcionalidad, no por tipo de
archivo, y cada pantalla solo conoce interfaces.

## Estructura de carpetas

```
apps/mobile/lib/
├── app/            Arranque, rutas, navegación y selección de implementaciones
├── core/           Lo compartido: tema, widgets, servicios nativos, video, persistencia, errores
│   ├── config/     AppConfig (origen de datos, URL de API y de stream)
│   ├── native/     Cámara, grabadora, reproductor, permisos y almacenamiento de archivos
│   ├── streaming/  Fuente de video en vivo (MJPEG y simulada)
│   ├── persistence/ JsonStore: guarda y lee JSON local
│   ├── theme/      Colores, tipografías y medidas
│   └── widgets/    Componentes reutilizables (botones, tarjetas, chips, estados vacíos...)
├── data_mock/      Implementaciones simuladas de todos los repositorios + semilla de datos
└── features/       Una carpeta por funcionalidad
    ├── home/  history/  incidents/  inspection/  reports/  settings/  devices/
    └── cada una: models/ · data/ (interfaz del repositorio) · providers/ · screens/ · widgets/
```

## Las capas y quién depende de quién

```mermaid
flowchart TD
    subgraph UI["Presentación"]
        Pantallas["Pantallas y widgets<br/>features/*/screens, widgets"]
    end
    subgraph Estado["Estado (ViewModels)"]
        Providers["Providers de Riverpod<br/>features/*/providers"]
    end
    subgraph Contratos["Contratos"]
        Interfaces["Interfaces de repositorio<br/>features/*/data"]
        Modelos["Modelos inmutables<br/>features/*/models"]
    end
    subgraph Datos["Implementaciones"]
        Mock["data_mock/<br/>Mock*Repository + MockDatabase"]
        Remoto["Http*Repository<br/>(pendiente)"]
    end
    subgraph Nativo["Dispositivo"]
        Servicios["core/native<br/>cámara, audio, permisos, archivos"]
        Video["core/streaming<br/>MJPEG"]
        Store["core/persistence<br/>JsonStore"]
    end

    Pantallas --> Providers
    Providers --> Interfaces
    Interfaces --- Modelos
    Mock -. implementa .-> Interfaces
    Remoto -. implementará .-> Interfaces
    Mock --> Store
    Pantallas --> Servicios
    Pantallas --> Video
```

**Reglas de dependencia**

1. Las pantallas **solo leen estado** y llaman métodos de providers. No contienen lógica de negocio.
2. Los providers dependen de **interfaces**, nunca de clases concretas.
3. Solo `app/repository_providers.dart` decide qué implementación se usa.
4. `core/` no importa de `features/`.

## Cómo se elige entre datos simulados y reales

Es un único punto de decisión (D-010):

```mermaid
flowchart LR
    Env["--dart-define<br/>DATA_SOURCE, API_BASE_URL, STREAM_URL"] --> Cfg["AppConfig.fromEnvironment"]
    Cfg --> Sel["repository_providers.dart<br/>(por modo de datos)"]
    Sel -- "mock (por defecto)" --> M["Mock*Repository<br/>MockDatabase + semilla"]
    Sel -- "remote" --> R["Remote*Repository<br/>(API + copia local de lo que no tiene endpoint)"]
    M --> Pant["Pantallas"]
    R --> Pant
```

| Variable | Valor por defecto | Para qué sirve |
|---|---|---|
| `DATA_SOURCE` | `mock` | `mock` usa datos locales; `remote` usará el backend |
| `API_BASE_URL` | `http://localhost:8000` | Dirección de la API |
| `STREAM_URL` | vacío | URL MJPEG del worker; sin ella se usa video simulado |

**Por qué así:** cuando llegue el backend solo hay que escribir las clases `Http…Repository` y cambiar un valor;
ninguna pantalla se toca. Además permite demostrar la app sin servidor.

## Datos simulados

`data_mock/` contiene la base de datos en memoria con persistencia JSON y una **semilla coherente** (D-011, D-027):
6 inspecciones, 5 incidencias, 5 evidencias, 5 informes y el kit ESP32-CAM + ESP32-S3.

- Los identificadores son estables (`INS-0042`, `INC-0101`, `DEV-XR04`).
- Las fechas son relativas al momento actual.
- Las cifras de Inicio, Alertas, Historial, Informe y Perfil **se calculan** desde las entidades, no se escriben a
  mano (la maqueta tenía números que no cuadraban entre pantallas).
- Una insignia "Datos simulados" está visible mientras `DATA_SOURCE=mock`.
- "Restablecer datos simulados" (en Perfil) vuelve a la semilla y conserva las preferencias (D-016, D-026).

## Servicios nativos detrás de interfaces

Permisos, cámara, grabadora, reproductor y almacenamiento se acceden por interfaces en `core/native` (D-030).

```mermaid
flowchart LR
    P["Pantalla de captura / asistente"] --> I["Interfaces<br/>CameraGateway, AudioRecorderService,<br/>AudioPlayerService, PermissionService, MediaStorage"]
    I --> Real["Plugins reales<br/>camera, record, just_audio,<br/>permission_handler, path_provider"]
    I --> Fake["Dobles de prueba<br/>test/helpers/fake_native.dart"]
```

**Por qué:** las pruebas automáticas no tienen cámara ni micrófono. Con interfaces se prueba toda la lógica
(permisos concedidos, denegados, denegados para siempre, grabar, cancelar, pasar a segundo plano) y la prueba en
teléfono solo confirma el hardware.

## Video en vivo

```mermaid
flowchart LR
    W["Vision Worker<br/>/streams/{id}/processed"] -- "MJPEG por HTTP" --> S["MjpegVideoSource<br/>(analiza marcadores JPEG)"]
    Sim["SimulatedVideoSource<br/>imágenes de la maqueta + insignia SIMULADO"] --> L
    S --> L["LiveVideoSource<br/>interfaz: connecting, live,<br/>stalled, disconnected, error"]
    L --> V["LiveVideoView<br/>ValueListenableBuilder + RepaintBoundary"]
```

- La interfaz `LiveVideoSource` aísla al reproductor: un futuro `WebRtcVideoSource` la implementaría igual (D-012).
- Un fotograma nuevo **solo repinta el video**, no reconstruye la pantalla.
- Si pasan N segundos sin fotograma el estado es `stalled` y se muestra "Sin señal": nunca se deja el último
  cuadro como si fuera video en vivo.
- Las cajas de detección las dibuja el backend dentro del video. La app solo las dibuja en modo simulado.

## Calidad y pruebas

| Qué | Cómo |
|---|---|
| Análisis estático | `flutter analyze` (reglas de `flutter_lints` y `always_use_package_imports`) |
| Pruebas | `flutter test`: 270 pruebas (modelos, repositorios simulados, pantallas, flujos completos, diseño) |
| Diseño | Barrido en 3 anchos, fuente grande 1.6, tema oscuro y claro, espacio sobre la barra inferior |
| Fuentes | Las pruebas cargan las fuentes reales para no tener falsos desbordes (D-025) |
| Teléfono | Validación manual en Motorola Edge 70; resultados en la bitácora de `TAREAS.md` |
