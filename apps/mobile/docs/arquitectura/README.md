# Arquitectura y funcionalidad de la app móvil

Esta carpeta explica **cómo está hecha** la app de ObraVision, **qué hace** y **por qué se hizo así**. Sirve para
responder preguntas del equipo, del jurado o de quien reciba el código.

Los diagramas están escritos en [Mermaid](https://mermaid.js.org/): GitHub, GitLab y VS Code (con la extensión
"Markdown Preview Mermaid Support") los dibujan solos. No hay imágenes que mantener: si cambia el código, se edita
el texto del diagrama.

## Cómo leer esta carpeta

| Si quieres saber… | Lee |
|---|---|
| Qué es la app, qué problema resuelve y qué incluye | [01-vision-general.md](01-vision-general.md) |
| Cómo está organizado el código y por qué | [02-arquitectura-capas.md](02-arquitectura-capas.md) |
| Qué pantallas hay y cómo se navega | [03-navegacion-pantallas.md](03-navegacion-pantallas.md) |
| Cómo funciona cada flujo (inspección, asistente, evidencia, informe) | [04-flujos.md](04-flujos.md) |
| Qué datos maneja y qué estados tienen | [05-datos-y-estados.md](05-datos-y-estados.md) |
| Qué endpoints del backend existen y qué falta conectar | [06-integracion-backend.md](06-integracion-backend.md) |
| Qué reglas de seguridad y privacidad se cumplen y dónde | [07-seguridad-privacidad.md](07-seguridad-privacidad.md) |
| Respuestas rápidas a preguntas habituales | [08-preguntas-frecuentes.md](08-preguntas-frecuentes.md) |

## Documentos relacionados

- [`../DECISIONES.md`](../DECISIONES.md): cada decisión técnica o de producto, con su contexto, motivo y alternativas
  (D-001 a D-034). Cuando este documento dice "ver D-020", se refiere a ahí.
- [`../TAREAS.md`](../TAREAS.md): plan por fases, estado de cada tarea y bitácora de validaciones (qué se probó, dónde
  y qué no se probó).
- [`../../README.md`](../../README.md): cómo instalar y ejecutar la app.

## Estado de la app en una línea

La app funciona de punta a punta con **datos simulados** (`DATA_SOURCE=mock`). La cámara, el micrófono, el
reproductor, las fotos y el video de evidencia son **reales** y están probados en un Motorola Edge 70. Con `DATA_SOURCE=remote` las
inspecciones, las incidencias de visión y el borrador del informe vienen de la API (probado con un servidor falso, no
contra el servidor real): ver [06-integracion-backend.md](06-integracion-backend.md).

## Cómo mantener esta carpeta

1. Si cambia una pantalla, un flujo o un estado, actualiza el diagrama correspondiente en el mismo commit.
2. Si tomas una decisión nueva, regístrala en `DECISIONES.md` y enlázala desde aquí.
3. Nunca presentes datos simulados como reales: si algo es simulado, el documento y la pantalla deben decirlo.
