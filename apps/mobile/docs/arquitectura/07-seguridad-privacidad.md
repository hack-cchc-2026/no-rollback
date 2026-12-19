# 7. Seguridad y privacidad

Estas son las reglas del repositorio (`CLAUDE.md` raíz) y **cómo las cumple la app**. Si alguien pregunta "¿cómo
protegen a las personas que aparecen en video?", la respuesta está aquí.

## Reglas y su cumplimiento

| Regla | Cómo se cumple en la app | Dónde |
|---|---|---|
| Todo video mostrado o guardado lleva los rostros tapados | La app **no procesa video**: muestra el MJPEG ya procesado por el Vision Worker. El video que graba el teléfono no puede taparse, así que se trata aparte (ver abajo) | D-012, D-020 |
| Sin reconocimiento facial | La app no identifica personas: sus modelos no guardan datos biométricos ni identificadores de personas | D-018 |
| Sin sanciones automáticas | Ninguna pantalla sanciona. Los textos dicen "posible falta", "requiere revisión de una persona" y "no es una sanción automática" | D-017 |
| Toda incidencia requiere revisión humana | El informe no se puede aprobar mientras haya hallazgos "Por revisar". Las detecciones simuladas no crean incidencias | D-029, D-031 |
| `UNKNOWN` nunca cuenta como cumplimiento | El resumen no dice "Cumplimiento 92 %"; dice "Detecciones sin hallazgo" | D-017 |
| No presentar datos simulados como reales | Insignias "Simulado", "SIMULADO", "Transcripción simulada", "Resumen simulado" y "Datos simulados" visibles donde corresponde | D-011, D-013, D-021 |
| Nunca versionar secretos, grabaciones ni fotos de personas | La evidencia del teléfono vive en el directorio privado de la app, fuera de git. Las 5 imágenes de ejemplo son sintéticas (generadas por IA) | D-014, D-030 |

## El video del teléfono: por qué es un caso especial

```mermaid
flowchart TD
    A["El supervisor graba un video con el teléfono"] --> B{"¿Puede la app tapar rostros?"}
    B -- "No" --> C["Entonces el video NO sale del teléfono"]
    C --> D["Aviso de consentimiento antes de grabar"]
    C --> E["Etiqueta permanente 'Sin protección de rostros'"]
    C --> F["Guardado solo en el almacenamiento privado de la app"]
    C --> G["No se usa en informes<br/>ni se sube al servidor"]
    C --> H["Indicador visible mientras graba,<br/>inicio y fin explícitos"]
```

El video solo podría usarse en un informe cuando el backend lo procese y tape los rostros.

## Permisos del teléfono

| Permiso | Para qué | Cuándo se pide |
|---|---|---|
| Cámara | Fotos, video de evidencia, QR | Al abrir la pantalla de captura |
| Micrófono | Notas de voz y audio del video | Al tocar el micrófono; para video es opcional (sin permiso se graba sin audio y se avisa) |
| Internet | Video en vivo y, más adelante, la API | Declarado en el manifiesto |

Se piden **al usar la función**, no al abrir la app. Si el sistema ya no vuelve a preguntar, se explica y se lleva a
los ajustes del teléfono.

## Riesgos aceptados para el MVP

| Riesgo | Por qué se acepta | Mitigación |
|---|---|---|
| Tráfico HTTP sin cifrar (`usesCleartextTraffic`) | El Vision Worker y la API se sirven por `http://` en la red local, y Android 9 o superior lo bloquea por defecto | Usar solo redes de confianza (D-029) |
| Sin autenticación en la API | Así está el backend hoy | Pendiente de definir con el equipo de API |
| Datos en JSON sin cifrar en el teléfono | MVP, sin datos personales sensibles | El video del teléfono no se sube |
| Fotos de personas sin la marca de rostros | Son imágenes fijas de riesgos | Si el equipo decide marcarlas, es un cambio de una línea (D-030) |

## Qué no hace la app (a propósito)

- No guarda ni envía contraseñas, claves ni credenciales. No hay inicio de sesión (D-016).
- No sincroniza con la nube.
- No manda notificaciones push (D-028).
- No exporta el informe hasta que se decida (D-022).
