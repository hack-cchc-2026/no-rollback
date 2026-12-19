# ESP32-CAM

Entrega video MJPEG por HTTP en `http://<ip>:81/stream`.

- Punto de partida: 640×480 a 10–15 FPS.
- Cada parte del multipart debe incluir `Content-Length`.
- IP fija o reservada en el router. Las credenciales Wi-Fi no se versionan.
