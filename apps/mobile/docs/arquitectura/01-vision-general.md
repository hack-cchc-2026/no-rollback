# 1. Visión general

## Qué es ObraVision

ObraVision ayuda al supervisor a revisar la seguridad en obra: detecta en video posibles faltas de casco y chaleco,
guarda evidencia y genera un borrador de informe que **una persona corrige y aprueba**. Es un MVP de hackathon
(HACK CChC 2026, track "Agentes para la obra"), así que se prefiere lo simple que funcione de punta a punta.

La app móvil es la herramienta del supervisor en terreno. **No procesa video**: eso lo hace el Vision Worker del
backend. La app muestra el video ya procesado, registra lo que el supervisor ve y gestiona el informe.

## Los actores del sistema

```mermaid
flowchart LR
    subgraph Obra["En la obra"]
        Casco["Casco con cámara<br/>ESP32-CAM + sensores ESP32-S3"]
        Tel["Teléfono del supervisor<br/>App ObraVision (Flutter)"]
    end
    subgraph Servidor["Servidor local"]
        API["API FastAPI<br/>puerto 8000"]
        Worker["Vision Worker<br/>puerto 8001<br/>detecta casco y chaleco"]
        Agente["Agente de informes<br/>(Claude)"]
        BD[("Base de datos<br/>y archivos")]
    end
    Casco -- "video" --> Worker
    Worker -- "eventos de incidencia" --> API
    API --- BD
    API -- "datos del informe" --> Agente
    Agente -- "borrador" --> API
    Tel -- "HTTP: inspecciones, incidencias, informe" --> API
    Tel -- "MJPEG: video procesado" --> Worker
```

**Idea clave:** la app habla con la API (datos) y con el Vision Worker (video). Nunca envía video al servidor y nunca
decide por su cuenta si hay una infracción: toda incidencia necesita revisión humana.

## Qué puede hacer el supervisor

```mermaid
flowchart TD
    A["Abrir la app"] --> B["Ver resumen del día<br/>y estado del casco"]
    B --> C["Iniciar una inspección"]
    C --> D["Ver video en vivo<br/>con detecciones"]
    D --> E["Registrar hallazgos a mano,<br/>dictar o escribir al agente,<br/>tomar fotos y video"]
    D --> F["Revisar alertas<br/>y resolver incidencias"]
    E --> G["Finalizar la inspección"]
    F --> G
    G --> H["Generar borrador de informe"]
    H --> I["Revisar cada hallazgo:<br/>confirmar o descartar"]
    I --> J["Editar el resumen"]
    J --> K["Aprobar el informe"]
    K --> L["Consultar en el historial"]
```

## Qué incluye hoy y qué no

| Área | Estado | Nota |
|---|---|---|
| Interfaz fiel a la maqueta de Stitch (5 pestañas + pantallas completas) | Hecho | Tema oscuro y claro |
| Flujo completo con datos simulados | Hecho | Se puede demostrar sin backend |
| Cámara, foto, video de evidencia | Hecho y probado en teléfono | Video: solo local, "Sin protección de rostros" |
| Grabación de voz y reproducción | Hecho y probado en teléfono | La transcripción es simulada |
| Reproductor del video de evidencia | Hecho y probado en teléfono | Sonido por altavoz sin verificar |
| Video en vivo del Vision Worker (MJPEG) | Hecho, probado con dobles | Falta probar con el worker real |
| Conexión HTTP con el backend | **Pendiente** | Ver documento 06 |
| Escáner QR y vinculación de kit | **Pendiente** | El QR contiene el código del kit |
| Exportar el informe a PDF | Oculto (D-022) | Prioridad baja |
| iOS | Fuera de alcance (D-004) | Solo Android por ahora |

## Tecnología

| Pieza | Elección | Por qué |
|---|---|---|
| Framework | Flutter 3.50 / Dart | Una base de código, ya elegido por el equipo |
| Estado e inyección | Riverpod 3 (`Notifier`) | Simple, probable, sin generación de código (D-001) |
| Navegación | go_router | Rutas declarativas, pestañas con estado propio |
| Interfaz | `material_ui` | Es la importación vigente en Flutter 3.50 (D-023) |
| Iconos | `lucide_icons_flutter` | La maqueta usa Lucide (D-007) |
| Video en vivo | Cliente MJPEG propio con `http` | Sin paquetes de terceros (D-012) |
| Cámara, audio, permisos | `camera`, `record`, `just_audio`, `permission_handler` | Detrás de interfaces para poder probarlos (D-030) |
| Reproductor de video | `video_player` | El único oficial para video (D-033) |
| Datos | JSON local (`JsonStore`) | Suficiente para el MVP (D-009, D-026) |
