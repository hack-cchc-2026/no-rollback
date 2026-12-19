# CLAUDE.md

Guía para todas las personas y agentes que trabajan en este repositorio.

## Proyecto

ObraVision ayuda al supervisor a revisar la seguridad en obra: detecta en video posibles faltas de casco y
chaleco, guarda evidencia y genera un borrador de informe que una persona corrige y aprueba.
Es un MVP de hackathon: preferir lo simple que funcione de punta a punta.

La estructura de carpetas y la instalación están en `README.md`.

## Áreas de trabajo

| Área | Carpetas | Scope de commit |
|---|---|---|
| App móvil | `apps/mobile` | `mobile` |
| API | `backend`, excepto visión y agente | `api` |
| Visión artificial | `backend/src/obravision/computer_vision`, `backend/configs/vision` | `vision` |
| Agente de informes | `backend/src/obravision/agents` | `agents` |
| ESP32-CAM | `firmware/esp32-camera` | `camera` |
| ESP32-S3 | `firmware/esp32-sensors` | `sensors` |
| Contratos | `contracts` | `contracts` |
| Infraestructura | `infrastructure` | `infra` |

- Modificar solo el área de la tarea. Si hace falta tocar otra, avisar antes a quien la lleva.
- `contracts/`, `README.md`, `CLAUDE.md`, `.gitignore` y `.env.example` son compartidos: cambiarlos en un
  PR pequeño y aparte, y avisar al equipo.
- No reformatear, renombrar ni mover archivos ajenos a la tarea.

## Ramas (Git Flow)

| Rama | Sale de | Vuelve a | Uso |
|---|---|---|---|
| `main` | – | – | Versión estable para la demo |
| `develop` | `main` | – | Integración del equipo |
| `feature/<scope>-<tema>` | `develop` | `develop` | Trabajo normal, incluidas las correcciones |
| `release/<versión>` | `develop` | `main` y `develop` | Preparar una entrega |
| `hotfix/<tema>` | `main` | `main` y `develop` | Corregir algo urgente de la entrega |

Ejemplo: `feature/mobile-active-inspection`.

- No hacer commits directos ni `push --force` en `main` o `develop`. Todo entra por PR.
- Una rama tiene un objetivo y una sola persona a cargo. Debería durar horas, no días.

Empezar una tarea:

```bash
git switch develop
git pull --ff-only
git switch -c feature/<scope>-<tema>
```

Antes de abrir el PR, y al menos una vez al día:

```bash
git fetch origin
git merge origin/develop
```

Si hay conflictos, resolverlos en la rama propia y volver a probar. Si el conflicto está en código de otra
persona, preguntarle: no descartar sus cambios.

## Commits

[Conventional Commits](https://www.conventionalcommits.org/en/), en inglés y en imperativo:

```
<type>(<scope>): <description>
```

Tipos: `feat`, `fix`, `docs`, `refactor`, `perf`, `test`, `build`, `ci`, `chore`, `revert`.

```
feat(mobile): add active inspection screen
fix(camera): reconnect stream after Wi-Fi loss
feat(contracts)!: rename elapsedMs to elapsedTimeMs
```

- Primera línea de hasta 72 caracteres, sin punto final. El cuerpo explica el porqué cuando no es evidente.
- Un commit contiene un solo cambio lógico y deja el proyecto funcionando.
- `!` marca un cambio incompatible: explicar en el cuerpo qué deben ajustar los demás.
- Sin emojis.
- Sin atribución a herramientas de IA en commits ni PR: nada de `Co-Authored-By: Claude`, "Generated with" o similares.
- Agregar archivos por nombre y revisar `git diff --staged`. Evitar `git add .`.

## Lotes pequeños

- Dividir el trabajo en partes que se puedan integrar por separado. Referencia: hasta unas 300 líneas por PR,
  sin contar archivos generados.
- Integrar aunque la función no esté completa, siempre que no rompa `develop` y lo pendiente quede indicado.
- El PR dice qué cambia, cómo se probó y qué falta.
- Por ahora, solo Leandro aprueba e integra los PR. Se usa merge commit y se borra la rama al terminar.

### Qué debe hacer el agente

- Al empezar, revisar la rama y `git status`. Si está en `main` o `develop`, proponer una rama antes de editar.
- Proponer el lote más pequeño que sirva y avisar si la tarea crece más allá de él.
- Cuando un lote funciona y está probado, **sugerir cerrarlo**: commit, PR e integración, antes de seguir con otro.
- Dejar el PR listo para integrar: rama al día con `develop`, conflictos resueltos, pruebas en verde, base `develop`
  y descripción completa. Avisar si conviene integrar otro PR antes.
- Pedir una sola confirmación por lote para commit, push y PR. No integrar PR.
- No borrar ni sobrescribir cambios que no hizo.
- Informar qué probó y qué no. No presentar datos simulados como reales.

## Estilo de código

- En inglés: código, comentarios, docstrings, mensajes de error, logs, ramas y commits. En español: la
  documentación y los textos que ve el usuario.
- Comentar solo lo funcional: una restricción, una unidad o un motivo que el código no muestra. No describir lo
  que ya se lee, ni dejar código comentado, separadores decorativos o notas del proceso.
- Sin emojis en código, logs, commits ni documentación.
- Sin archivos, abstracciones ni dependencias "por si acaso".

## Reglas técnicas

- **Contratos primero:** si cambia un mensaje entre áreas, se actualiza antes `contracts/`.
- **Video:** la API no procesa ni retransmite video; eso es del Vision Worker.
- **Visión:** `core/` no importa de `adapters/` ni SDK como Ultralytics. Cada adaptador implementa un puerto de
  `core/contracts/ports.py`.
- **Estados de EPP:** `UNKNOWN` nunca cuenta como cumplimiento.
- **Dependencias:** agregar solo las necesarias, con el gestor del área (`uv`, `pub`), y versionar su lockfile.

## Verificación antes de un PR

- **Backend:** `uv run pytest`, desde `backend/`.
- **Móvil:** `flutter analyze` y `flutter test`, desde `apps/mobile/`.
- **Firmware:** compilar y probar en la placa; indicar en el PR qué placa se usó.

## Seguridad y privacidad

- Nunca versionar `.env`, claves, credenciales Wi-Fi o MQTT, pesos de modelos, grabaciones ni fotos de personas.
- Todo video que se muestre o guarde lleva los rostros tapados. `RECORDING_MODE=raw` es solo para pruebas
  con personas que dieron su autorización.
- Sin reconocimiento facial ni sanciones automáticas. Toda incidencia requiere revisión humana.
- Si se sube un secreto, avisar de inmediato y cambiarlo: borrarlo en otro commit no basta.
