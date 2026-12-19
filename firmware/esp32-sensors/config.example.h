#pragma once
// Copia este archivo como config.h (no se versiona) y completa las credenciales Wi-Fi.
#define WIFI_SSID  "your-2.4ghz-ssid"
#define WIFI_PASS  "your-password"
#define HOSTNAME   "esp32s3"       // -> http://esp32s3.local

// Pines (fila J1)
#define PIN_CAM_RX 17              // <- CAM TX (GPIO1)
#define PIN_CAM_TX 18              // -> CAM RX (GPIO3)
#define PIN_SDA    8
#define PIN_SCL    9
#define PIN_XSHUT  12              // VL53L1X
#define PIN_BUZZER 10              // vía transistor NPN
#define BUZZER_ACTIVE_HIGH true
#define PIN_BUTTON 14              // pulsador a GND (cambia de modo escáner <-> stream)
#define PIN_RGB    48              // LED RGB integrado: GPIO48 (v1.0) o GPIO38 (v1.1); se escribe en ambos
#define PIN_RGB2   38
#define RGB_LEVEL  24              // brillo máx. 0-255 (el WS2812 integrado es muy brillante)

#define LINK_BAUD  921600          // igual que en la CAM (hasta 2000000 con cables cortos)
