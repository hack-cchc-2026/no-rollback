# ESP32-S3 (sensores)

Publica por MQTT. Formato de telemetría: `contracts/telemetry-event.schema.json`.

| Tópico | Uso |
|---|---|
| `obravision/devices/{deviceId}/commands` | recibe `START_SESSION` / `STOP_SESSION` (QoS 1) |
| `obravision/devices/{deviceId}/ack` | confirma cada `commandId`; repetirlo no tiene efecto |
| `obravision/devices/{deviceId}/telemetry` | lecturas (QoS 0) |
| `obravision/devices/{deviceId}/status` | conexión y last will |

Las credenciales Wi-Fi y MQTT no se versionan.

Para compilar: copiar `config.example.h` como `config.h` y completar las credenciales Wi-Fi (`config.h` no se versiona).
