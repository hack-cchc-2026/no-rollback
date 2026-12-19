# 5. Datos y estados

## Modelo de datos de la app

Los modelos son **clases inmutables escritas a mano** (con `copyWith`, `fromJson` y `toJson`), sin generación de
código (D-008). Se guardan como JSON en el directorio de documentos del teléfono (D-009); las fotos, videos y audios
son archivos en `inspections/<id>/media/`.

```mermaid
erDiagram
    HARDWARE_KIT ||--|{ KIT_DEVICE : "tiene"
    INSPECTION ||--o{ INCIDENT : "genera"
    INSPECTION ||--o{ OBSERVATION : "tiene"
    INSPECTION ||--o{ EVIDENCE : "tiene"
    INSPECTION ||--o{ CORRECTIVE_ACTION : "tiene"
    INSPECTION ||--o| REPORT : "produce"
    INCIDENT }o--o{ EVIDENCE : "se respalda con"
    REPORT ||--o{ FINDING : "contiene"
    FINDING }o--|| INCIDENT : "decide sobre"
    REPORT ||--o{ CORRECTIVE_ACTION : "incluye"

    INSPECTION {
        string id
        string name
        string projectName
        string sector
        string level
        CameraSource source
        InspectionStatus status
        datetime startedAt
        datetime endedAt
        duration pausedTotal
    }
    INCIDENT {
        string id
        IncidentType type
        IncidentSeverity severity
        IncidentStatus status
        IncidentSource source
        string location
        double confidence
        string correctiveAction
    }
    EVIDENCE {
        string id
        EvidenceKind kind
        EvidenceStorage storage
        string path
        bool unprotectedFaces
    }
    OBSERVATION {
        string id
        string text
        string audioPath
        bool transcriptSimulated
    }
    REPORT {
        string id
        ReportStatus status
        string summary
        bool simulated
        datetime approvedAt
    }
    FINDING {
        string incidentId
        FindingDecision decision
    }
    KIT_DEVICE {
        string id
        DeviceRole role
        ConnectionState state
        int batteryPercent
    }
```

## Máquinas de estado

Tres cosas se mueven de forma **independiente** (D-015): la sesión de inspección, la conexión del hardware y la
generación del informe. Una inspección puede seguir activa si el casco se desconecta.

### Inspección

```mermaid
stateDiagram-v2
    [*] --> active: iniciar
    active --> paused: pausar
    paused --> active: reanudar
    active --> finished: finalizar
    paused --> finished: finalizar
    finished --> [*]
```

Solo puede existir **una** inspección activa o pausada a la vez; crear otra falla con un error de la app.

### Incidencia

```mermaid
stateDiagram-v2
    [*] --> pending: detectada o registrada
    pending --> inProgress: "Marcar en curso"
    pending --> resolved: "Marcar resuelta"
    inProgress --> resolved: "Marcar resuelta"
    resolved --> pending: "Reabrir incidencia"
```

### Hallazgo dentro del informe

```mermaid
stateDiagram-v2
    [*] --> pending: borrador generado ("Por revisar")
    pending --> confirmed: Confirmar
    pending --> discarded: Descartar
    confirmed --> discarded: Descartar
    discarded --> confirmed: Confirmar
    confirmed --> pending: Deshacer
    discarded --> pending: Deshacer
```

Solo se pueden cambiar mientras el informe sea borrador. Con el informe aprobado quedan fijos.

### Informe

```mermaid
stateDiagram-v2
    [*] --> draft: Generar borrador
    draft --> draft: editar resumen, decidir hallazgos
    draft --> approved: Aprobar (ningún hallazgo pendiente)
    approved --> [*]
```

### Video en vivo

```mermaid
stateDiagram-v2
    [*] --> disconnected
    disconnected --> connecting: iniciar
    connecting --> live: llega un fotograma
    live --> live: nuevo fotograma
    connecting --> error: respuesta no 200 o fallo de red
    live --> error: fallo de lectura
    live --> disconnected: el servidor cierra la conexión
    connecting --> stalled: pasan N segundos sin fotograma
    live --> stalled: pasan N segundos sin fotograma
    error --> connecting: reintento automático
    disconnected --> connecting: reintento automático
    stalled --> connecting: reintento automático
    live --> disconnected: detener (pausar, segundo plano, salir)
```

Ante cualquier fallo la fuente **descarta el último fotograma** y reintenta sola con una espera creciente
(retroceso exponencial con tope). `stalled` muestra "Sin señal": nunca se deja el último cuadro como si fuera video
en vivo.

### Conexión del hardware

`disconnected → connecting → connected`, con `error` como salida desde `connecting` o `connected`. Es independiente
de la inspección.

## Tipos y enumeraciones

| Enumeración | Valores | Notas |
|---|---|---|
| `IncidentType` | casco, chaleco, andamio sin baranda, tablero abierto, otro | Casco y chaleco son los únicos que vienen de visión |
| `IncidentSeverity` | crítica, advertencia | |
| `IncidentSource` | visión, manual | Decide si se muestra "IA · %" |
| `EvidenceKind` | foto, video, audio | |
| `EvidenceStorage` | asset (semilla), file (archivo local) | |
| `CameraSource` | casco, celular | Informa la fuente del worker; no cambia el video mostrado |
| `DataSourceMode` | mock, remote | |

## Reglas de coherencia de la semilla (D-027)

- Una sola inspección activa a la vez.
- Un informe solo se genera para una inspección finalizada.
- Aprobar exige que ningún hallazgo esté pendiente; un informe aprobado no se edita.
- La evidencia de video del teléfono siempre lleva `unprotectedFaces = true`.
- Las horas de las incidencias caen dentro de la ventana de su inspección (la maqueta tenía incidencias a las 10:42
  en una inspección de 08:30 a 08:54).
