# 8. Preguntas frecuentes

Respuestas breves con enlace a la decisión o al documento que las explica.

## Producto

**¿Qué hace la app en una frase?**
Es el panel del supervisor: ve el video procesado de la obra, revisa las posibles faltas de casco y chaleco, deja
evidencia y obtiene un borrador de informe que él corrige y aprueba. → [01](01-vision-general.md)

**¿La app detecta infracciones?**
No. Detecta el **Vision Worker** del backend y solo marca **posibles** faltas. La app las muestra y exige que una
persona las confirme o descarte. → D-017, [07](07-seguridad-privacidad.md)

**¿Puede sancionar o identificar personas?**
No. No hay reconocimiento facial ni sanciones automáticas, y ninguna pantalla lo permite. → [07](07-seguridad-privacidad.md)

**¿Por qué el resumen no dice "Cumplimiento 92 %"?**
Porque la app no certifica cumplimiento y `UNKNOWN` nunca cuenta como cumplimiento. Dice "Detecciones sin hallazgo". → D-017

**¿Por qué solo casco y chaleco vienen de visión?**
Porque es lo único que define el contrato del backend. Baranda, tablero y otros se registran a mano como hallazgos
manuales y no llevan la etiqueta "IA". → D-018

**¿Se puede generar el informe en PDF?**
Está oculto a propósito hasta que se decida el alcance. Los botones no están visibles para no mostrar acciones que no
hacen nada. → D-022

## Datos simulados y reales

**¿Qué es real y qué es simulado hoy?**

| Real (probado en el teléfono) | Simulado |
|---|---|
| Cámara, foto, video de evidencia | Todos los datos de inspecciones, incidencias e informes |
| Grabación de voz y reproducción | La transcripción de la voz |
| Reproductor del video de evidencia | Las respuestas del agente del asistente |
| Interfaz y navegación | El video en vivo (si no hay URL del worker) y sus detecciones |

**¿Cómo se sabe en pantalla que algo es simulado?**
Con insignias visibles: "Simulado", "SIMULADO" sobre el video, "Transcripción simulada", "Resumen simulado" y "Datos
simulados" en Ajustes e Inicio. → D-011, D-013

**¿Cómo conecto la app al backend?**
Aún no se puede: falta escribir los repositorios HTTP. Cuando existan, se arranca con
`--dart-define=DATA_SOURCE=remote --dart-define=API_BASE_URL=http://<ip>:8000`. → [06](06-integracion-backend.md), D-010

**¿Por qué existe "Restablecer datos simulados"?**
Reemplaza al "Cerrar sesión" de la maqueta, que no tenía sentido sin autenticación, y sirve para repetir la demo. No
borra las preferencias. → D-016, D-026

## Técnica

**¿Por qué Riverpod y no BLoC o Provider?**
Es simple, se prueba bien, permite inyectar dobles en las pruebas y evita la ceremonia de Clean Architecture
completa para un MVP de tres personas. → D-001

**¿Por qué no hay `freezed` ni `json_serializable`?**
Para evitar dependencias y un paso de generación de código en un hackathon. Los modelos se escriben a mano y se prueban
con ida y vuelta JSON. → D-008

**¿Por qué los repositorios son interfaces?**
Para poder cambiar los datos simulados por el backend sin tocar pantallas, y para probar sin servidor. → D-010, [02](02-arquitectura-capas.md)

**¿Por qué el video en vivo usa un cliente MJPEG propio?**
El worker entrega MJPEG por HTTP; un parser de marcadores JPEG con `http` evita paquetes de terceros y deja el
reproductor detrás de una interfaz para cambiarlo por WebRTC después. → D-012

**¿Por qué el video no se muestra "congelado" si se pierde la señal?**
Porque un cuadro viejo parecería video en vivo. Ante un fallo la app descarta el cuadro, muestra "Sin señal" y
reintenta sola con espera creciente. → D-012, [05](05-datos-y-estados.md)

**¿Por qué solo Android?**
El equipo desarrolla en Linux y no se puede compilar iOS. El código evita lo específico de plataforma para poder
agregarlo después. → D-004

**¿Por qué el tema oscuro primero?**
La maqueta de Stitch es oscura y la app se usa en obra. El tema claro existe desde la paleta y se ajustó para cumplir
contraste (mínimo 4,5:1). → D-005, D-032

**¿Por qué las tipografías están dentro de la app?**
Se usa en obra, a veces sin internet; no se descargan en ejecución. → D-006

**¿Por qué `material_ui` y no `flutter/material.dart`?**
Flutter 3.50 genera proyectos con `material_ui` y marca el otro como obsoleto. → D-023

**¿Qué pruebas hay?**
270 pruebas automáticas más validación manual en un Motorola Edge 70. Lo que no se puede probar en automático
(cámara, micrófono, altavoz) se registra en la bitácora de `TAREAS.md` con lo probado y lo no probado.

**¿Cómo se evita que los botones queden bajo la barra de Android?**
Hay un helper de espacio inferior y `SafeArea`, con una prueba que simula la barra del sistema. → [03](03-navegacion-pantallas.md)

## Flujos

**¿Qué pasa si el casco se desconecta durante una inspección?**
La inspección sigue activa: la sesión, el hardware y el informe son estados independientes. → D-015

**¿Puede haber dos inspecciones a la vez?**
No. Solo una activa o pausada; crear otra falla con un mensaje. → D-027

**¿Qué pasa con un hallazgo descartado?**
Se tacha, deja de contar en las cifras del informe y no se borra del historial. Se puede deshacer mientras el informe
sea borrador. → D-031

**¿Puedo editar un informe aprobado?**
No. Aprobar es irreversible y deja el informe de solo lectura. → D-031

**¿Qué hace el asistente de voz?**
Graba la voz (real), muestra un texto de ejemplo marcado como simulado que se puede editar, y propone hallazgos y
acciones (simulado). Solo al confirmar se crea un hallazgo manual. → D-021, D-030, [04](04-flujos.md)

**¿Por qué el video grabado por el teléfono no entra a los informes?**
Porque no se le pueden tapar los rostros. Queda solo en el teléfono, marcado, hasta que el backend lo procese. → D-020

## Proceso

**¿Cómo se trabaja en el repo?**
Una rama larga (`feature/mobile-app`), commits pequeños con Conventional Commits en inglés, sin atribuciones a
herramientas, y PR hacia `develop` que revisa Leandro. Antes de un PR: `flutter analyze` y `flutter test`. → D-003

**¿Dónde veo qué falta?**
En [`../TAREAS.md`](../TAREAS.md): fases, estado de cada tarea y la bitácora de validaciones.

**¿Cómo se registra una decisión nueva?**
En [`../DECISIONES.md`](../DECISIONES.md). Una decisión aceptada no se edita: si cambia, se agrega otra que la reemplaza.
