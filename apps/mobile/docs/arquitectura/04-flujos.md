# 4. Flujos principales

Cada flujo muestra **qué ve la persona**, **qué hace la app** y **qué hoy es simulado**.

## 4.1 Inspección de punta a punta

```mermaid
sequenceDiagram
    actor S as Supervisor
    participant UI as Pantallas
    participant VM as Providers (Riverpod)
    participant Repo as InspectionRepository
    participant Video as LiveVideoSource

    S->>UI: Completa el formulario y pulsa "Iniciar inspección"
    UI->>VM: create(NewInspection)
    VM->>Repo: create()
    Repo-->>VM: Inspection (status: active)
    Note over Repo: Solo puede haber una activa o pausada.<br/>Si ya existe, falla con AppFailure.
    VM-->>UI: abre /inspection/live
    UI->>Video: conecta al stream (URL de Ajustes o STREAM_URL)
    Video-->>UI: fotogramas o estado "Sin señal"
    S->>UI: Pausar
    UI->>VM: pause()
    VM->>Repo: pause()
    Note over Video: El video se detiene al pausar,<br/>al ir a segundo plano o al salir.
    S->>UI: Finalizar (con confirmación)
    UI->>VM: finish()
    VM->>Repo: finish()
    Repo-->>UI: Inspection (status: finished)
    UI-->>S: ofrece generar el informe
```

**Detalles que importan**

- El video mostrado es **siempre** el MJPEG procesado del worker; el selector "Cámara del casco / del celular" solo
  informa qué fuente tiene configurada el worker (D-020).
- Las detecciones **simuladas** (sin backend) solo se dibujan y se cuentan en pantalla, marcadas como simuladas.
  **No crean incidencias**, para no ensuciar el historial ni los informes con datos falsos (D-029).
- Las tres cosas que pueden fallar son independientes: la sesión de inspección, la conexión del casco y la
  generación del informe tienen cada una su propio estado (D-015). Una inspección puede seguir activa aunque el
  casco se desconecte.

## 4.2 Hallazgos: de dónde vienen

```mermaid
flowchart TD
    V["Visión artificial<br/>casco y chaleco"] -->|"IncidentSource.vision"| I[("Incidencia")]
    M["Supervisor registra a mano<br/>(baranda, tablero, otro)"] -->|"IncidentSource.manual"| I
    A["Agente: el supervisor confirma<br/>una acción propuesta"] -->|"manual"| I
    I --> R["Revisión humana obligatoria"]
    R --> E["Confirmar o descartar en el informe<br/>Marcar resuelta en Alertas"]
```

- Solo casco y chaleco vienen de visión, porque es lo único que define el contrato del backend (D-018).
- La etiqueta "IA · 96 %" aparece **solo** en incidencias de visión. Lo manual no se presenta como detectado por IA.
- Toda incidencia requiere revisión humana. No hay sanciones automáticas ni reconocimiento facial.

## 4.3 Asistente de voz y texto

```mermaid
sequenceDiagram
    actor S as Supervisor
    participant UI as Pantalla del agente
    participant Mic as AudioRecorderService
    participant Ag as AssistantService (simulado)
    participant Repo as Repositorios

    Note over UI: Estado vacío: frases de ejemplo.<br/>Tocar una solo llena el campo de texto.
    S->>UI: Toca el micrófono
    UI->>Mic: pide permiso y empieza a grabar (m4a local)
    Mic-->>UI: onda y contador
    S->>UI: Detiene la grabación
    UI-->>S: Texto de ejemplo "Transcripción simulada" (editable)
    S->>UI: Edita si quiere y pulsa enviar
    UI->>Repo: guarda la observación (con audio)
    UI->>Ag: propone hallazgos y acciones
    Ag-->>UI: respuesta "Simulado" (reglas por palabras clave)
    S->>UI: Confirmar una acción
    UI->>Repo: crea hallazgo manual + acción correctiva confirmada
    Note over Repo: Nada se crea hasta que la persona confirma.
```

- La **grabación y la reproducción de audio son reales**. La **transcripción y las respuestas del agente son
  simuladas** y llevan la etiqueta "Simulado" hasta que exista un endpoint (D-021).
- El agente **solo propone**; "Confirmar" crea el hallazgo. Las fotos adjuntas quedan ligadas al hallazgo (D-030).
- Las respuestas del agente no se guardan: al salir quedan la observación y lo confirmado.

## 4.4 Evidencia: foto y video

```mermaid
flowchart TD
    Cap["Pantalla Evidencia"] --> Perm{"¿Permiso de cámara?"}
    Perm -- "denegado" --> Exp["Explica y ofrece reintentar"]
    Perm -- "denegado para siempre" --> Aj["Lleva a los ajustes del teléfono"]
    Perm -- "concedido" --> Modo{"Modo"}
    Modo -- "Foto" --> Foto["Toma foto → archivo local<br/>(inspections/&lt;id&gt;/media/)"]
    Modo -- "Video" --> Aviso["Aviso de consentimiento:<br/>avisa a las personas que puedan aparecer"]
    Aviso --> Mic{"¿Permiso de micrófono?"}
    Mic -- "no" --> SinAudio["Graba sin audio y avisa"]
    Mic -- "sí" --> ConAudio["Graba con audio"]
    SinAudio --> Vid["Video local marcado<br/>'Sin protección de rostros'"]
    ConAudio --> Vid
    Foto --> Lista["Evidencia de la inspección"]
    Vid --> Lista
    Lista -- "toca el video" --> Play["Reproductor: play, pausa, barra"]
```

**Por qué el video es distinto de la foto (D-020, D-030):** el repositorio exige que todo video guardado o mostrado
lleve los rostros tapados, y la app no puede taparlos. Por eso el video del teléfono:

1. pide un aviso de consentimiento antes de grabar,
2. queda marcado "Sin protección de rostros",
3. se guarda **solo en el teléfono**, fuera de git y sin subirse,
4. **no entra a ningún informe** hasta que el backend lo procese.

Las fotos son imágenes fijas de riesgos y no llevan esa marca. Si el equipo decide que también deben llevarla, es un
cambio pequeño.

Los permisos se piden **al usar la función**, no al abrir la app.

## 4.5 Informe: generar, revisar, aprobar

```mermaid
stateDiagram-v2
    [*] --> SinInforme: inspección finalizada
    SinInforme --> Procesando: "Generar borrador"
    Procesando --> Borrador: borrador listo
    Procesando --> Error: falla la generación
    Error --> Procesando: reintentar
    Borrador --> Borrador: confirmar o descartar hallazgos<br/>editar el resumen
    Borrador --> Aprobado: "Aprobar" (sin hallazgos pendientes)
    Aprobado --> [*]: solo lectura
```

Reglas (D-027, D-031):

- Solo se genera informe para una inspección **finalizada**.
- **No se puede aprobar** mientras haya hallazgos "Por revisar"; el botón queda deshabilitado y dice cuántos faltan.
- Un hallazgo descartado se tacha y deja de contar en las cifras, pero **no se borra** del historial de incidencias.
  Se puede deshacer mientras sea borrador.
- Al editar el resumen desaparece la etiqueta "Resumen simulado", porque ya lo escribió una persona.
- Aprobar pide confirmación y es irreversible: el informe queda de solo lectura.
- El resumen no dice "Cumplimiento 92 %": dice **"Detecciones sin hallazgo"**. La app no certifica cumplimiento y
  `UNKNOWN` nunca cuenta como cumplimiento (D-017).
- Exportar o compartir PDF está oculto hasta que se apruebe (D-022).

## 4.6 Alertas e incidencias

```mermaid
flowchart LR
    Lista["Alertas<br/>filtros: Todas · Críticas · Advertencias · Resueltas"] --> Det["Detalle de incidencia"]
    Det --> Res["Marcar resuelta"]
    Res --> Lista
```

Las alertas son **solo dentro de la app**: no hay notificaciones push (D-028).
