# Casco inteligente — Arquitectura (sin UART)

Dos sistemas **independientes**. No hay cables de datos entre ellos: se unen solo por Wi-Fi y en la PC.
Esquema visual interactivo: [conexiones.html](conexiones.html).

```mermaid
flowchart LR
  subgraph A["Sistema A — ESP32-CAM (fuente 5V propia)"]
    CAM["OV2640<br/>MJPEG :81/stream"]
  end
  subgraph B["Sistema B — ESP32-S3 N16R8 (USB-C propio)"]
    S3["MPU6050 + VL53L1X<br/>buzzer · pulsador · RGB"]
  end
  AP(("Wi-Fi 2.4 GHz<br/>logan-ssd → Awakened → J1404"))
  PC["PC · Python/Flask<br/>127.0.0.1/streaming"]
  IA["IA EPP (YOLO) + reconstructor 3D"]
  CAM -- MJPEG --> AP
  S3 -- "POST JSON" --> AP
  AP --> PC --> IA
```

## 1. Wi-Fi (igual en ambas placas)

| Prioridad | Red 2.4 GHz | Cuándo |
|---|---|---|
| 1 | `logan-ssd` | Hotspot PC (2.4 GHz) |
| 2 | `Awakened` | Hotspot móvil (2.4 GHz) |
| 3 | `J1404` | Respaldo (la "J1404 5G" no sirve: es 5 GHz) |
| 4 | CAM: AP propio `CAM-TEST` (192.168.4.1) · S3: reintenta y RGB naranja | Sin ninguna red |

Las claves no se versionan: van en `config.h` de cada firmware.

La PC debe estar en la misma red. Las IP cambian con la red: cada placa imprime la suya por Serial (S3 también como `esp32s3.local`).

## 2. Sistema A — ESP32-CAM (solo Wi-Fi)

| Origen | → | Pin CAM | Nota |
|---|---|---|---|
| Fuente 5V ≥ 2 A (powerbank/buck) +5V | → | `5V` (fila derecha, abajo) | No usar `VCC` |
| Fuente GND | → | `GND` | |
| Condensador 470–1000 µF ≥ 10 V | → | entre `5V` y `GND` | Pegado a la CAM; evita reinicios al arrancar Wi-Fi |
| Buzzer activo `+` | → | `IO13` | Directo si consume < 10 mA; si no, 1 kΩ + NPN |
| Buzzer `−` | → | `GND` | |

- `U0T`/`U0R` quedan **libres**. Nada va al S3.
- Alimentar siempre desde su fuente propia de 5V.
- `IO0` a GND solo para flashear; después quitarlo y pulsar RST.
- Endpoints: `http://IP/` panel · `http://IP:81/stream` MJPEG · `http://IP/jpg` foto · `http://IP/beep?ms=200&n=2&gap=100` pitido (ms 20–2000, n 1–10, gap 20–2000).
- El puerto 81 admite **un solo cliente**: que lo abra solo el script de la PC.

## 3. Sistema B — ESP32-S3 N16R8

Alimentación: USB-C del chip CH343 desde powerbank (independiente de la CAM).

| Componente | Pin componente | → | Pin S3 |
|---|---|---|---|
| MPU6050 (GY-521) | VCC | → | `3v3` |
| | GND | → | `GND` |
| | SDA | → | `8` |
| | SCL | → | `9` (el que sigue al `46`) |
| | AD0 | → | `GND` (dir. `0x68`) |
| VL53L1X (TOF400C) | VIN | → | `3v3` |
| | GND | → | `GND` |
| | SDA | → | `8` (compartido) |
| | SCL | → | `9` (compartido) |
| | XSHUT | → | `12` |
| Buzzer activo | + (vía 1 kΩ y NPN) | → | `10` |
| Pulsador | un extremo | → | `14` (el otro a `GND`, pull-up interna) |
| LED de estado | RGB integrado | → | `48` (o `38` según versión de placa) |

I2C sin conflicto: MPU6050 `0x68`, VL53L1X `0x29`, ambos en `8/9` a 400 kHz.

**Reservado / evitar:** `35–37` PSRAM · `26–32` flash · `19/20` USB-JTAG · `43/44` UART0 · `0/3/45/46` strapping.
**Libres a futuro:** `11` (LED externo + 220 Ω), `13` (proximidad PIR).

> **A verificar con tester:** la fila J1 tiene dos "9" en la serigrafía. Se usa el que va **después del `46`** como GPIO9 (SCL). El primero (entre `15` y `17`) sería probablemente GPIO16. El pulsador está en `14` (el resumen original decía GPIO4: confirmar cuál se usa).

## 4. Lógica de captura (S3)

Dispara solo si se cumple todo a la vez:

- `|gyro| < 15 °/s`
- `| |accel| − 1 g | < 0.08 g`
- sostenido ~300 ms (≈15 muestras a 50 Hz)
- VL53L1X válido y estable (sin saturación, dentro de rango)
- cooldown de 2 s desde la última captura

Se activa/desactiva con el pulsador o por Serial (`CAPTURE_ON` / `CAPTURE_OFF`). Umbrales ajustables (gyro 15–25 °/s, accel 0.05–0.08 g, cooldown 1–2 s) según vibración de la obra.

## 5. Datos hacia la PC

El S3 envía por HTTP POST (`/meta`):

```json
{"frame_id":1,"ts_ms":12345,"ang_x":1.23,"ang_y":-0.45,"ang_z":90.12,
 "gx":0.5,"gy":-0.3,"gz":0.1,"ax":0.01,"ay":-0.02,"az":0.99,"dist_mm":1842.0}
```

La PC mantiene un hilo leyendo el stream de la CAM con un buffer circular (frame + hora de llegada). Al recibir el POST guarda `frame_XXXXXX.jpg` y `frame_XXXXXX.json`. La IA de EPP corre en paralelo sobre el mismo stream. Salida local: `127.0.0.1/streaming` (MJPEG reenviado).

La latencia del stream desfasa el frame emparejado unos cientos de ms; sincronizar relojes por NTP es opcional.

## 6. Limitaciones y notas físicas

- **VL53L1X es de un punto**: una distancia por captura, sirve de ancla de escala para COLMAP/OpenCV/ORB-SLAM. No da mapa de profundidad por píxel.
- Alinear su haz (~27°) con el eje óptico y poner una barrera opaca para que el IR no rebote hacia el lente.
- MPU6050 rígido al casco, cerca del centro de rotación, con orientación conocida respecto a la cámara.
- OV2640 de foco fijo: ajustar girando el lente a mano.
- Wi-Fi en espacio reducido: separar placas, no enfrentar antenas, no pegarlas a metal/batería; si hay interferencia bajar `WiFi.setTxPower` o fps/resolución. En obra sin router, usar hotspot móvil o mini-router.
- CAM estable con XCLK 10 MHz, SVGA o menor, 1 búfer, calidad 12–14.

## 7. Estado

| | |
|---|---|
| Stream CAM por Wi-Fi | funciona (firmware `cam_test`) |
| UART entre placas | descartado |
| Firmware CAM con Wi-Fi de respaldo | pendiente (tras aprobar conexiones) |
| Firmware S3 sin UART (sensores + POST) | pendiente |
| Script PC (Flask: stream, buffer, `/meta`) | pendiente |
| Integración IA EPP y 3D | pendiente |

## 8. Endpoints para el otro grupo (`esp32-camera/gateway/gateway.py`)

Un solo proceso en la PC lee la CAM (el puerto 81 admite un único cliente) y lo reparte a todos. Sin dependencias (solo librería estándar), CORS abierto.

```bash
python3 esp32-camera/gateway/gateway.py --cam 192.168.1.100 --port 8080      # --cam acepta IP o URL MJPEG (webcam, archivo, otro worker)
```

| Método | Ruta | Respuesta |
|---|---|---|
| GET | `/streaming` | MJPEG continuo, varios clientes a la vez |
| GET | `/frame` | último JPEG (`X-Frame-Age-Ms` indica su antigüedad) |
| GET | `/sensors` | última telemetría + `ageMs` (404 si aún no llegó nada) |
| GET | `/sensors/history?n=50` | últimas N lecturas |
| POST | `/sensors` | el S3 envía aquí. `data.capture=true` guarda `frame_XXXXXX.jpg/.json` |
| POST | `/meta` | igual, pero siempre guarda captura |
| GET | `/captures`, `/captures/<id>.jpg\|.json` | capturas guardadas |
| GET/POST | `/beep?ms=200&n=2&gap=100` | reenvía el pitido a la CAM (503 sin CAM, 502 si no responde) |
| GET | `/status` | `camera{ok,fps,frameAgeMs}`, `sensors{ok,ageMs}`, `captures` |

Formato de telemetría = `contracts/telemetry-event.schema.json` (`schemaVersion 1.0`). Campos dentro de `data`: `distanceMm`, `angX/Y/Z`, `gx/gy/gz`, `ax/ay/az`, `stable`, `capture`. También se aceptan las claves planas antiguas (`dist_mm`, `ts_ms`, `frame_id`...), que se normalizan.

```json
{"schemaVersion":"1.0","sessionId":"s1","deviceId":"esp32s3","sequence":1,"elapsedMs":1000,
 "data":{"distanceMm":1842,"angX":1.2,"gx":0.5,"ax":0.01,"az":0.99,"capture":true}}
```

Integración con el diagrama del otro grupo:

- **Vision Worker :8001**: leer `http://<PC>:8080/streaming` en lugar de la CAM directa (si lee la CAM a la vez, uno de los dos se queda sin video).
- **Sensores**: hoy llegan por HTTP POST (`/sensors`). El diagrama del equipo usa MQTT hacia la API :8000: cuando exista el broker se cambia el transporte del S3, el JSON es el mismo contrato.
- Si la API quiere los datos ahora, puede consultar `GET /sensors` o `/status`.
