# ESP32-CAM

Placa Arduino: `AI Thinker ESP32-CAM`. Las credenciales Wi-Fi no se versionan.

## Versiones del firmware

La arquitectura vigente es **sin UART entre placas** (ver `ARQUITECTURA.md` del equipo). El repositorio conserva ambas versiones.

| Versión | Carpeta | Estado | Descripción |
|---|---|---|---|
| v2, Wi-Fi | [`cam_test/`](cam_test/cam_test.ino) | Vigente | Se conecta al Wi-Fi 2.4 GHz y entrega video MJPEG por HTTP. Si no hay red, crea el AP `CAM-TEST` (192.168.4.1). |
| v1, UART | [`deprecated/esp32-camera.ino`](deprecated/esp32-camera.ino) + [`deprecated/link_protocol.h`](deprecated/link_protocol.h) | Descartada, solo referencia | Sin Wi-Fi: obedece al ESP32-S3 por UART (`SNAP`, `SET`, `PING`) y devuelve frames JPEG. |

## v2, Wi-Fi (`cam_test`)

- `http://<ip>/` panel · `http://<ip>:81/stream` MJPEG · `http://<ip>/jpg` foto · `http://<ip>/pins` estado de pines (JSON) · `http://<ip>/beep?ms=200&n=2&gap=100` pitido del buzzer.
- Buzzer activo en `IO13` (`+` a `IO13`, `-` a `GND`; si consume más de 10 mA, usar NPN con 1 kΩ en la base). `ms` 20-2000, `n` 1-10, `gap` 20-2000. Suena dos veces al arrancar.
- Prueba hasta tres redes (`WIFI1_*`..`WIFI3_*` en `config.h`) y reintenta cada 20 s; si ninguna conecta, crea el AP `CAM-TEST`.
- El puerto 81 admite un solo cliente: que lo abra solo el script de la PC.
- Punto de partida estable: XCLK 10 MHz, SVGA o menor, 1 búfer, calidad 12-14.
- Cada parte del multipart debe incluir `Content-Length`.
- IP fija o reservada en el router.
- Para compilar: copiar `cam_test/config.example.h` como `cam_test/config.h` y completar los datos (`config.h` no se versiona).
- Alimentación: fuente 5 V >= 2 A al pin `5V` (no `VCC`) y condensador de 470-1000 uF entre `5V` y `GND`. `IO0` a `GND` solo para flashear.

## v1, UART (referencia)

Cableado: `CAM TX (GPIO1)` -> `S3 GPIO17`, `CAM RX (GPIO3)` <- `S3 GPIO18`. Para flashear hay que desconectar TX/RX del S3 (comparten UART0). El protocolo binario está en `deprecated/link_protocol.h`, idéntico al de `esp32-sensors/deprecated`.
