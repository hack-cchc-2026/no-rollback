// ESP32-CAM (AI-Thinker) - PRUEBA AUTÓNOMA: muestra la cámara por Wi-Fi y el estado de los pines expuestos.
// Placa Arduino: "AI Thinker ESP32-CAM". Prueba WIFI1, WIFI2 y WIFI3 (config.h); si ninguna conecta crea el AP "CAM-TEST" (192.168.4.1).
// Páginas:  http://<ip>/  (panel)  |  http://<ip>:81/stream  |  /jpg  |  /pins (JSON)  |  /beep?ms=200&n=1&gap=100
// Buzzer activo en IO13 (directo; si consume más de ~10 mA usar NPN con 1 kΩ en la base).
#include <WiFi.h>
#include <WebServer.h>
#include "esp_camera.h"

#include "config.h"
#define FLASH_PIN 4
#define BUZZER_PIN 13

#define PWDN_GPIO_NUM 32
#define RESET_GPIO_NUM -1
#define XCLK_GPIO_NUM 0
#define SIOD_GPIO_NUM 26
#define SIOC_GPIO_NUM 27
#define Y9_GPIO_NUM 35
#define Y8_GPIO_NUM 34
#define Y7_GPIO_NUM 39
#define Y6_GPIO_NUM 36
#define Y5_GPIO_NUM 21
#define Y4_GPIO_NUM 19
#define Y3_GPIO_NUM 18
#define Y2_GPIO_NUM 5
#define VSYNC_GPIO_NUM 25
#define HREF_GPIO_NUM 23
#define PCLK_GPIO_NUM 22

WebServer web(80);
WiFiServer streamSrv(81);
WiFiClient streamCli;

static esp_err_t camErr = ESP_FAIL;
static bool camOk = false;
static uint32_t frames = 0;

// live=true: se mide en cada refresco. live=false: lo usa el sistema y solo se mide al arrancar.
struct PinInfo { const char *name; int gpio; bool live; const char *note; };
static const PinInfo PINS[] = {
  {"U0T", 1, false, "UART0 TX (solo programación/log)"},
  {"U0R", 3, false, "UART0 RX (solo programación)"},
  {"IO0", 0, false, "XCLK de la cámara / modo descarga"},
  {"IO16", 16, false, "CS de la PSRAM (no tocar)"},
  {"IO4", 4, false, "LED flash"},
  {"IO2", 2, true, ""},
  {"IO14", 14, true, ""},
  {"IO15", 15, true, ""},
  {"IO13", 13, false, "buzzer activo (salida)"},
  {"IO12", 12, true, "strapping (debe estar bajo al arrancar)"},
};
static const int NPINS = sizeof(PINS) / sizeof(PINS[0]);
static const char *bootState[NPINS];

// Con pull-up y pull-down internos: libre sigue a la resistencia; si no, algo externo lo fuerza.
static const char *probe(int g) {
  pinMode(g, INPUT_PULLUP);   delayMicroseconds(500); int hi = digitalRead(g);
  pinMode(g, INPUT_PULLDOWN); delayMicroseconds(500); int lo = digitalRead(g);
  pinMode(g, INPUT);
  if (hi && !lo) return "libre";
  if (hi && lo) return "ALTO (algo lo empuja a 3.3V)";
  if (!hi && !lo) return "BAJO (a GND o señal baja)";
  return "inestable";
}

// Pitido sin bloqueo: el stream y el servidor siguen atendiéndose mientras suena.
static struct { uint32_t onMs, gapMs, t; int left; bool on; } beep = {0, 0, 0, 0, false};

static void beepStart(uint32_t ms, int n, uint32_t gap) {
  beep.onMs = ms; beep.gapMs = gap; beep.left = n; beep.on = true; beep.t = millis();
  digitalWrite(BUZZER_PIN, HIGH);
}

static void beepPump() {
  if (beep.left <= 0) return;
  uint32_t dt = millis() - beep.t;
  if (beep.on && dt >= beep.onMs) {
    digitalWrite(BUZZER_PIN, LOW); beep.on = false; beep.t = millis();
    if (--beep.left <= 0) return;
  } else if (!beep.on && dt >= beep.gapMs) {
    digitalWrite(BUZZER_PIN, HIGH); beep.on = true; beep.t = millis();
  }
}

static void sendBeep() {
  uint32_t ms = constrain(web.arg("ms").toInt() ? web.arg("ms").toInt() : 200, 20, 2000);
  int n = constrain(web.arg("n").toInt() ? web.arg("n").toInt() : 1, 1, 10);
  uint32_t gap = constrain(web.arg("gap").toInt() ? web.arg("gap").toInt() : 100, 20, 2000);
  beepStart(ms, n, gap);
  web.sendHeader("Access-Control-Allow-Origin", "*");
  web.send(200, "application/json", String("{\"ok\":true,\"ms\":") + ms + ",\"n\":" + n + ",\"gap\":" + gap + "}");
}

static void blink(int n) {
  for (int i = 0; i < n; i++) { digitalWrite(FLASH_PIN, HIGH); delay(80); digitalWrite(FLASH_PIN, LOW); delay(120); }
}

static bool initCamera() {
  camera_config_t c = {};
  c.ledc_channel = LEDC_CHANNEL_0; c.ledc_timer = LEDC_TIMER_0;
  c.pin_d0 = Y2_GPIO_NUM; c.pin_d1 = Y3_GPIO_NUM; c.pin_d2 = Y4_GPIO_NUM; c.pin_d3 = Y5_GPIO_NUM;
  c.pin_d4 = Y6_GPIO_NUM; c.pin_d5 = Y7_GPIO_NUM; c.pin_d6 = Y8_GPIO_NUM; c.pin_d7 = Y9_GPIO_NUM;
  c.pin_xclk = XCLK_GPIO_NUM; c.pin_pclk = PCLK_GPIO_NUM; c.pin_vsync = VSYNC_GPIO_NUM;
  c.pin_href = HREF_GPIO_NUM; c.pin_sccb_sda = SIOD_GPIO_NUM; c.pin_sccb_scl = SIOC_GPIO_NUM;
  c.pin_pwdn = PWDN_GPIO_NUM; c.pin_reset = RESET_GPIO_NUM;
  c.xclk_freq_hz = 10000000; c.pixel_format = PIXFORMAT_JPEG;
  bool ps = psramFound();
  c.frame_size = FRAMESIZE_QVGA;
  c.jpeg_quality = 14; c.fb_count = 1;
  c.fb_location = ps ? CAMERA_FB_IN_PSRAM : CAMERA_FB_IN_DRAM;
  c.grab_mode = CAMERA_GRAB_LATEST;
  camErr = esp_camera_init(&c);
  return camErr == ESP_OK;
}

static const char PAGE[] PROGMEM = R"HTML(<!doctype html><meta charset=utf-8><meta name=viewport content="width=device-width">
<title>ESP32-CAM test</title>
<style>body{font:15px system-ui;background:#10151c;color:#dde;margin:0;padding:16px}
h1{font-size:18px}.row{display:flex;gap:20px;flex-wrap:wrap}img{max-width:100%;border-radius:8px;background:#000;min-width:320px;min-height:240px}
table{border-collapse:collapse}td,th{padding:5px 10px;border-bottom:1px solid #2a3340;text-align:left}
.libre{color:#8f8}.ALTO{color:#fc6}.BAJO{color:#f88}.inestable{color:#f6f}small{color:#889}</style>
<h1>ESP32-CAM — prueba de cámara y pines</h1>
<div class=row><div><img id=v alt="stream"><br><small id=info></small></div>
<div><table id=t></table>
<br><small>"libre" = sin nada conectado. Se actualiza cada 1,5 s. Los pines U0T/U0R/IO0/IO16/IO4 solo se miden al arrancar.</small></div></div>
<script>
v.src='http://'+location.hostname+':81/stream';
const H='<tr><th>Pin<th>GPIO<th>Ahora<th>Al arrancar<th>Nota';
async function u(){try{let j=await (await fetch('/pins')).json();
info.textContent='cámara: '+(j.cam_ok?'OK':'ERROR 0x'+j.cam_err.toString(16))+' | PSRAM: '+j.psram+' | IP '+j.ip+' | RSSI '+j.rssi+' dBm | frames '+j.frames;
const c=s=>s?s.split(' ')[0]:'';
t.innerHTML=H+j.pins.map(p=>`<tr><td>${p.name}<td>${p.gpio}<td class="${c(p.now)}">${p.now}<td class="${c(p.boot)}">${p.boot}<td><small>${p.note}</small>`).join('')}catch(e){}}
u();setInterval(u,1500);
</script>)HTML";

static void sendPins() {
  String s = "{\"cam_ok\":"; s += camOk ? "true" : "false";
  s += ",\"cam_err\":"; s += (uint32_t)camErr;
  s += ",\"psram\":"; s += psramFound() ? "true" : "false";
  s += ",\"ip\":\""; s += (WiFi.status() == WL_CONNECTED ? WiFi.localIP() : WiFi.softAPIP()).toString();
  s += "\",\"rssi\":"; s += WiFi.RSSI();
  s += ",\"frames\":"; s += frames;
  s += ",\"pins\":[";
  for (int i = 0; i < NPINS; i++) {
    const char *now = PINS[i].live ? probe(PINS[i].gpio) : "(solo al arrancar)";
    if (i) s += ",";
    s += "{\"name\":\""; s += PINS[i].name; s += "\",\"gpio\":"; s += PINS[i].gpio;
    s += ",\"now\":\""; s += now; s += "\",\"boot\":\""; s += bootState[i];
    s += "\",\"note\":\""; s += PINS[i].note; s += "\"}";
  }
  s += "]}";
  web.send(200, "application/json", s);
}

static void sendJpg() {
  camera_fb_t *fb = camOk ? esp_camera_fb_get() : nullptr;
  if (!fb) { web.send(503, "text/plain", "sin frame"); return; }
  web.sendHeader("Cache-Control", "no-store");
  web.send_P(200, "image/jpeg", (const char *)fb->buf, fb->len);
  esp_camera_fb_return(fb);
}

static void pumpStream() {
  if (!streamCli || !streamCli.connected()) {
    WiFiClient n = streamSrv.accept();
    if (!n) return;
    while (n.available()) n.read();
    n.print("HTTP/1.1 200 OK\r\nAccess-Control-Allow-Origin: *\r\nContent-Type: multipart/x-mixed-replace; boundary=f\r\n\r\n");
    streamCli = n;
    return;
  }
  if (!camOk) return;
  camera_fb_t *fb = esp_camera_fb_get();
  if (!fb) return;
  streamCli.printf("--f\r\nContent-Type: image/jpeg\r\nContent-Length: %u\r\n\r\n", (unsigned)fb->len);
  streamCli.write(fb->buf, fb->len);
  streamCli.print("\r\n");
  esp_camera_fb_return(fb);
  frames++;
}

void setup() {
  // Antes de iniciar Serial y la cámara: medir los pines que luego usa el sistema.
  for (int i = 0; i < NPINS; i++) bootState[i] = PINS[i].gpio == 16 ? "n/a" : probe(PINS[i].gpio);
  pinMode(FLASH_PIN, OUTPUT); digitalWrite(FLASH_PIN, LOW);
  pinMode(BUZZER_PIN, OUTPUT); digitalWrite(BUZZER_PIN, LOW);
  Serial.begin(115200);
  blink(1);
  camOk = initCamera();
  Serial.printf("\ncamara %s (0x%x) psram=%d\n", camOk ? "OK" : "ERROR", (unsigned)camErr, psramFound());

  WiFi.mode(WIFI_STA);
  WiFi.setSleep(false);                 // sin ahorro de energía: evita latencias/timeouts
  WiFi.setTxPower(WIFI_POWER_11dBm);    // menos picos de corriente (brownout)
  const char *ssids[] = {WIFI1_SSID, WIFI2_SSID, WIFI3_SSID};
  const char *passes[] = {WIFI1_PASS, WIFI2_PASS, WIFI3_PASS};
  int found = WiFi.scanNetworks();
  Serial.printf("Redes visibles: %d\n", found);
  for (int i = 0; i < found; i++) Serial.printf("  %s (ch%d, %d dBm, auth %d)\n", WiFi.SSID(i).c_str(), WiFi.channel(i), WiFi.RSSI(i), WiFi.encryptionType(i));
  for (int n = 0; n < 3 && WiFi.status() != WL_CONNECTED; n++) {
    Serial.printf("Wi-Fi %s...\n", ssids[n]);
    WiFi.disconnect(true); delay(100);
    WiFi.begin(ssids[n], passes[n]);
    for (int i = 0; i < 20 && WiFi.status() != WL_CONNECTED; i++) delay(500);
    if (WiFi.status() != WL_CONNECTED) Serial.printf("  fallo, estado %d\n", WiFi.status());
  }
  if (WiFi.status() != WL_CONNECTED) {
    WiFi.mode(WIFI_AP_STA); WiFi.softAP("CAM-TEST", AP_PASS);
    Serial.println("AP CAM-TEST 192.168.4.1 (sigo reintentando Wi-Fi)");
    blink(3);
  } else {
    Serial.printf("Wi-Fi %s IP %s\n", WiFi.SSID().c_str(), WiFi.localIP().toString().c_str());
    blink(2);
  }
  web.on("/", []() { web.send_P(200, "text/html", PAGE); });
  web.on("/pins", sendPins);
  web.on("/jpg", sendJpg);
  web.on("/beep", sendBeep);
  web.begin();
  beepStart(80, 2, 80);                 // confirma el arranque
  streamSrv.begin();
}

static void retryWifi() {
  static uint32_t t;
  if (WiFi.status() == WL_CONNECTED || millis() - t < 20000) return;
  t = millis();
  static int k;
  const char *ssids[] = {WIFI1_SSID, WIFI2_SSID, WIFI3_SSID};
  const char *passes[] = {WIFI1_PASS, WIFI2_PASS, WIFI3_PASS};
  WiFi.begin(ssids[k % 3], passes[k % 3]);
  k++;
}

void loop() {
  retryWifi();
  web.handleClient();
  beepPump();
  pumpStream();
  static uint32_t t0;
  if (millis() - t0 > 3000) {
    t0 = millis();
    Serial.printf("[%lus] %s %s wifi=%d rssi=%d heap=%u frames=%u\n", millis() / 1000, WiFi.SSID().c_str(), WiFi.localIP().toString().c_str(), WiFi.status(), WiFi.RSSI(), (unsigned)ESP.getFreeHeap(), (unsigned)frames);
  }
}
