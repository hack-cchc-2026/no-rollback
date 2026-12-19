# Gateway de la ESP32-CAM

Programa del PC que lee el video de la cámara una sola vez (la CAM admite un solo cliente) y lo reparte a
todos los consumidores: la app, el visor del navegador y el agente de visión. También reenvía el pitido al
buzzer de la cámara. Solo usa la biblioteca estándar de Python 3.

## Uso

```bash
python3 gateway.py --cam 10.42.0.137 --port 8080 --out captures
```

- `--cam`: IP de la cámara (usa `http://IP:81/stream`) o una URL MJPEG completa.
- `--host`: por defecto `0.0.0.0`, accesible desde otros equipos de la red. No tiene autenticación: usarlo
  solo en una red de confianza.
- `--out`: carpeta de capturas (ignorada por git).

## Endpoints

| Ruta | Descripción |
|---|---|
| `GET /streaming` | MJPEG continuo, admite varios clientes. |
| `GET /frame` | Último JPEG, con la cabecera `X-Frame-Age-Ms`. |
| `GET\|POST /beep?ms=200&n=1&gap=100` | Hace sonar el buzzer de la CAM (reenvía a `/beep` de la cámara). |
| `GET /status` | Estado de la cámara (`ok`, `fps`, `frameAgeMs`), sensores y capturas. |
| `GET /sensors`, `GET /sensors/history?n=50` | Última telemetría y su historial. |
| `POST /sensors`, `POST /meta` | Recepción de telemetría de la ESP32-S3 (`/meta` siempre guarda captura). |
| `GET /captures`, `GET /captures/<id>.jpg\|.json` | Capturas guardadas. |

Respuestas de `/beep`: `200` si la cámara lo ejecutó, `503` si el gateway no tiene cámara configurada y
`502` si la cámara no responde. Los límites de `ms`, `n` y `gap` los aplica el firmware.

## Desde otro equipo

Usar la IP del PC que corre el gateway en lugar de `127.0.0.1`, por ejemplo
`http://<IP_PC>:8080/frame`. El navegador integrado de VS Code no muestra MJPEG: usar Firefox o Chrome.
