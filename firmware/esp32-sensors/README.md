# ESP32-S3 (sensores)

Placa Arduino: `ESP32S3 Dev Module`, USB CDC On Boot habilitado, PSRAM OPI, flash 16 MB. Librería: `VL53L1X` (Pololu). El MPU6050 se lee por registros.

Las credenciales Wi-Fi no se versionan: en `deprecated/`, copiar `config.example.h` como `config.h` y completar los datos (`config.h` no se versiona).

## Versiones del firmware

La arquitectura vigente es **sin UART entre placas** (ver `ARQUITECTURA.md` del equipo).

| Versión | Archivo | Estado | Descripción |
|---|---|---|---|
| v1, UART | [`deprecated/esp32-sensors.ino`](deprecated/esp32-sensors.ino) + [`deprecated/link_protocol.h`](deprecated/link_protocol.h) | Descartada, solo referencia | Concentrador: lee MPU6050 y VL53L1X, comanda la cámara por UART y expone todo por HTTP (`/data`, `/capture`, `/stream`, `/meta`). |
| v2, sin UART | pendiente | Por hacer | Sensores y envío de pose y distancia a la PC por Wi-Fi, sin cable a la cámara. |

## Pines

| Uso | Pin |
|---|---|
| I2C SDA / SCL (MPU6050 `0x68`, VL53L1X `0x29`) | 8 / 9 |
| XSHUT del VL53L1X | 12 |
| Buzzer activo (vía 1 kOhm y NPN) | 10 |
| Pulsador (a `GND`, pull-up interna) | 14 |
| RGB integrado | 48 (o 38 según versión de placa) |

Los pines `PIN_CAM_RX` y `PIN_CAM_TX` (17/18) de `deprecated/config.example.h` solo aplican a v1.

## Contrato MQTT

Todavía no implementado en el firmware. Formato de telemetría: `contracts/telemetry-event.schema.json`.

| Tópico | Uso |
|---|---|
| `obravision/devices/{deviceId}/commands` | recibe `START_SESSION` / `STOP_SESSION` (QoS 1) |
| `obravision/devices/{deviceId}/ack` | confirma cada `commandId`; repetirlo no tiene efecto |
| `obravision/devices/{deviceId}/telemetry` | lecturas (QoS 0) |
| `obravision/devices/{deviceId}/status` | conexión y last will |
