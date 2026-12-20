# App móvil de ObraVision (Flutter, Android)

Aplicación del supervisor: inicia una inspección, ve el video con las detecciones, adjunta evidencia y observaciones
de voz, y revisa y aprueba el informe. Fiel a la maqueta de Stitch, en tema oscuro y claro.

Por ahora funciona con **datos simulados** que se guardan en el teléfono. Qué es real y qué es simulado está en la
sección 4 de [`docs/TAREAS.md`](docs/TAREAS.md); las decisiones de diseño, en [`docs/DECISIONES.md`](docs/DECISIONES.md).

## Requisitos

- Flutter 3.50 o superior (Dart 3.14) y Android SDK con la plataforma 37 (`compileSdk = 37`).
- Un teléfono Android o un emulador. La cámara y el micrófono solo se prueban bien en un teléfono real.

## Ejecutar

```bash
cd apps/mobile
flutter pub get
flutter run
```

Para el video en vivo del Vision Worker, el teléfono y el notebook deben estar en la misma red y se usa la IP del
notebook, no `localhost`:

```bash
flutter run --dart-define=STREAM_URL=http://<ip-del-notebook>:8001/stream
```

Sin `STREAM_URL`, la vista en vivo usa una fuente de video simulada, marcada como "Simulado".

## Verificar

```bash
flutter analyze
flutter test
flutter build apk --debug
```

Las pruebas usan dobles de cámara, micrófono, permisos y reproductor, así que no tocan el hardware.

## Cambiar el origen de los datos

Todos los repositorios se eligen en un solo lugar, `lib/app/repository_providers.dart`, según
`--dart-define=DATA_SOURCE=mock|remote` (`mock` por defecto). Las pantallas solo conocen las interfaces
(`features/*/data/`). El modo `remote` aún lanza `UnsupportedError` porque el contrato del backend no define estos
endpoints; cuando existan, se agrega la implementación remota de cada interfaz y se enchufa en ese archivo.

Los datos simulados parten de `lib/data_mock/mock_seed.dart`. En Ajustes, "Perfil" tiene "Restablecer datos
simulados" para volver a ese punto de partida.

## Estructura

```
lib/
  app/          rutas, tema, proveedores de repositorios y servicios nativos
  core/         tema, widgets compartidos, streaming MJPEG, servicios nativos
  data_mock/    base simulada, semilla y repositorios simulados
  features/     inicio, historial, inspección, incidencias, informes, dispositivos, ajustes
test/           pruebas de unidad, de widgets y el recorrido completo (`test/app/full_flow_test.dart`)
docs/           tareas, matriz real/simulado y decisiones
```

## Privacidad

- El video de evidencia grabado con el teléfono no tiene protección de rostros: queda solo en el teléfono, marcado
  "Sin protección de rostros", y nunca se sube ni entra a un informe.
- No hay reconocimiento facial ni sanciones automáticas: toda incidencia pasa por una persona.
- Fotos, audios y videos se guardan en la carpeta privada de la app y no se versionan.

## Pendiente

Vincular el kit por QR (falta el formato del código), exportar el informe en PDF, cliente HTTP al backend y las
pruebas en teléfono real. Ver [`docs/TAREAS.md`](docs/TAREAS.md).
