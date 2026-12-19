# 3. Navegación y pantallas

## Mapa de navegación

La app tiene **5 pestañas** con una barra inferior translúcida y varias **pantallas a pantalla completa** que se
abren encima (sin barra inferior). Las rutas están en `lib/app/routes.dart` y se declaran en `lib/app/router.dart`.

```mermaid
flowchart TD
    subgraph Pestañas["Barra inferior (StatefulShellRoute)"]
        Inicio["Inicio  /"]
        Historial["Historial  /history"]
        Insp["Inspección  /inspection<br/>(nueva inspección)"]
        Alertas["Alertas  /incidents"]
        Ajustes["Ajustes  /settings"]
    end
    subgraph Completa["Pantallas completas (navegador raíz)"]
        Vivo["Inspección en vivo<br/>/inspection/live"]
        Asist["Agente inteligente<br/>/inspection/assistant"]
        Captura["Evidencia: foto y video<br/>/inspection/capture"]
        Reproductor["Video de evidencia<br/>/inspection/video"]
        Detalle["Detalle de incidencia<br/>/incidents/:id"]
        Informe["Informe de inspección<br/>/reports/:id"]
        Perfil["Perfil del supervisor<br/>/settings/profile"]
        Disp["Dispositivos /devices<br/>Vincular kit /devices/scan<br/>(en construcción)"]
    end

    Inicio -- "Continuar" --> Vivo
    Inicio -- "tarjeta de incidencia" --> Detalle
    Inicio -- "avatar" --> Perfil
    Inicio -- "tarjeta del casco" --> Disp
    Insp -- "Iniciar inspección" --> Vivo
    Vivo --> Asist
    Vivo --> Captura
    Vivo -- "toca un video" --> Reproductor
    Vivo -- "Finalizar" --> Informe
    Asist --> Captura
    Alertas --> Detalle
    Historial -- "Ver informe" --> Informe
    Ajustes --> Perfil
```

**Por qué dos niveles:** las pestañas son destinos que se visitan una y otra vez y conservan su posición al cambiar
de pestaña. Las pantallas completas son tareas con un principio y un fin (capturar una foto, revisar un informe) y
necesitan toda la pantalla. Las hojas inferiores también se abren sobre el navegador raíz; si no, quedarían debajo
de la barra (D-028).

## Qué hace cada pantalla

| Pantalla | Qué muestra y qué permite | Datos que usa |
|---|---|---|
| **Inicio** | Saludo, estado del casco, inspección en curso con "Continuar", resumen de hoy (inspecciones, detectadas, resueltas) e incidencias abiertas | Inspecciones, incidencias, kit |
| **Historial** | Sesiones agrupadas por día; filtros Todas / Con hallazgos / Sin hallazgos; "Ver informe" | Inspecciones, informes |
| **Nueva inspección** | Formulario (nombre, proyecto, sector, nivel, fuente de cámara) o, si ya hay una activa, "Continuar inspección" | Inspección activa |
| **Alertas** | Incidencias con filtros (Todas, Críticas, Advertencias, Resueltas) | Incidencias |
| **Ajustes** | Preferencias (tema, alertas, transcripción, URL del stream), datos simulados, acceso al perfil | Preferencias |
| **Inspección en vivo** | Video con cronómetro, estado del casco, panel de detección, fuente de cámara, hallazgos de la sesión, evidencia, agente, Pausar y Finalizar | Inspección activa, stream |
| **Agente inteligente** | Dictar o escribir observaciones, adjuntar fotos, ver las acciones que propone el agente y confirmarlas | Observaciones, acciones |
| **Evidencia** | Vista previa de la cámara; modo Foto y modo Video; lista de lo capturado en esta visita | Evidencia |
| **Video de evidencia** | Reproducir, pausar, mover la barra y ver el aviso de rostros | Archivo local |
| **Detalle de incidencia** | Foto, severidad, estado, origen (visión o manual), ubicación, descripción, acción correctiva y "Marcar resuelta" | Incidencia, evidencia |
| **Informe** | Resumen editable, cifras, hallazgos con Confirmar / Descartar, fotos, "Aprobar informe" | Informe, incidencias |
| **Perfil** | Datos del supervisor, estadísticas del mes, "Restablecer datos simulados" | Inspecciones, incidencias |

## Pantallas que la maqueta no tenía

La maqueta de Google Stitch no incluía todo el flujo. Se crearon pantallas nuevas **componiéndolas con los mismos
componentes, colores y patrones** (D-019): crear inspección, detalle de incidencia, evidencia, asistente con
confirmación, edición del informe y aprobación. No se introdujeron elementos visuales nuevos.

## Barra inferior y bordes del sistema

La barra inferior es translúcida y la pantalla se extiende detrás de ella (`extendBody: true`). Por eso:

- Las listas de las pestañas dejan al final un espacio igual a la altura real de la barra
  (`AppSpacing.bottomBarSpace`), que ya incluye la barra de navegación del sistema.
- Las pantallas completas usan `SafeArea(top: false)` para que sus botones inferiores no queden bajo los 3 botones
  de Android.
- Hay una prueba automática (`test/app/bottom_clearance_test.dart`) que simula la barra del sistema y falla si el
  último elemento queda pegado a la barra.
