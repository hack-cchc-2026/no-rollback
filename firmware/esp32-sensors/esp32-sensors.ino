// ESP32-S3 N16R8 - CONCENTRADOR: único nodo en el Wi-Fi.
// Lee MPU6050 + VL53L1X, comanda a la ESP32-CAM por UART, sincroniza cada foto con los sensores
// y expone todo por HTTP. Placa: "ESP32S3 Dev Module" | USB CDC On Boot: Enabled | PSRAM: OPI PSRAM | Flash 16MB
// Librería: "VL53L1X" (Pololu). El MPU6050 se lee por registros (sin librería).
//
// Modos (botón en GPIO14 o /mode?m=scan|stream|idle):
//   scan   = escáner 3D: foto bajo demanda en alta resolución, filtrada por el gate de movimiento. LED azul.
//   stream = MJPEG continuo en baja resolución para detección de personas. LED verde.
//   idle   = cámara en reposo (solo sensores). LED rojo tenue.   Naranja = sin Wi-Fi.
// Endpoints:  /  /mode  /status  /data  /capture[?force=1&warm=N&timeout=ms] (scan)  /meta  /last.jpg
//             /stream (MJPEG, stream)  /frame (1 JPG, stream)
//             /config?scan_size=svga&scan_q=10&stream_size=qvga&stream_q=14&stream_fps=10&gate_dps=10 ...
//             /buzzer?ms=200  /calibrate
#include <WiFi.h>
#include <WebServer.h>
#include <ESPmDNS.h>
#include <Wire.h>
#include <VL53L1X.h>
#include "config.h"
#include "link_protocol.h"

// ---------- Estado de sensores ----------
struct Sens {
  uint32_t t = 0;
  float ax = 0, ay = 0, az = 0, gx = 0, gy = 0, gz = 0, temp = 0, gmag = 0, adev = 0;
  int dist = -1; bool distOk = false;
};
static Sens cur;
static bool mpuOk = false, tofOk = false;
static float gbx = 0, gby = 0, gbz = 0;       // bias del giroscopio
static float gmaxWin = 0;                      // máx. velocidad angular en la ventana de captura
static uint32_t stillSince = 0, lastMpu = 0;
static VL53L1X tof;

// Criterios de captura (editables por /config)
static float gateDps = 10;      // giro máx. permitido (°/s)
static float gateAcc = 0.15;    // desviación máx. de |a| respecto a 1 g
static uint32_t gateMs = 300;   // tiempo mínimo quieto
static int gateMin = 300, gateMax = 4000;   // rango de distancia válido (mm)

// ---------- Enlace con la CAM ----------
#define MAX_JPEG 400000
static uint8_t *rxbuf, *jpeg;
static uint32_t jpegLen = 0;
static LinkRx *rx;
static uint16_t seq = 0;

struct Meta {
  uint16_t id = 0; uint32_t tReq = 0, tDone = 0, camMs = 0, bytes = 0; uint16_t w = 0, h = 0;
  Sens s; float gmax = 0; bool moved = false, valid = false;
};
static Meta meta;

// ---------- Modos ----------
enum Mode : uint8_t { MODE_SCAN, MODE_STREAM, MODE_IDLE };
static Mode mode = MODE_SCAN;
static const char *modeName[] = {"scan", "stream", "idle"};
static String scanSize = "svga", streamSize = "qvga";
static int scanQ = 10, streamQ = 14, streamFps = 10;
#define MAX_VIEWERS 3
static WiFiClient viewers[MAX_VIEWERS];
static uint32_t lastStreamMs = 0;

static uint32_t buzzUntil = 0;
WebServer server(80);

// ---------- Sensores ----------
static void mpuWrite(uint8_t r, uint8_t v) { Wire.beginTransmission(0x68); Wire.write(r); Wire.write(v); Wire.endTransmission(); }

static bool mpuRead(float &ax, float &ay, float &az, float &t, float &gx, float &gy, float &gz) {
  Wire.beginTransmission(0x68); Wire.write(0x3B);
  if (Wire.endTransmission(false) != 0) return false;
  if (Wire.requestFrom(0x68, 14) != 14) return false;
  int16_t v[7];
  for (auto &x : v) { x = Wire.read() << 8; x |= Wire.read(); }
  ax = v[0] / 8192.0f; ay = v[1] / 8192.0f; az = v[2] / 8192.0f;   // ±4 g
  t = v[3] / 340.0f + 36.53f;
  gx = v[4] / 65.5f; gy = v[5] / 65.5f; gz = v[6] / 65.5f;          // ±500 °/s
  return true;
}

static void sampleSensors() {
  uint32_t now = millis();
  if (mpuOk && now - lastMpu >= 10) {
    lastMpu = now;
    float ax, ay, az, t, gx, gy, gz;
    if (mpuRead(ax, ay, az, t, gx, gy, gz)) {
      gx -= gbx; gy -= gby; gz -= gbz;
      cur.t = now; cur.ax = ax; cur.ay = ay; cur.az = az; cur.temp = t; cur.gx = gx; cur.gy = gy; cur.gz = gz;
      cur.gmag = sqrtf(gx * gx + gy * gy + gz * gz);
      cur.adev = fabsf(sqrtf(ax * ax + ay * ay + az * az) - 1.0f);
      if (cur.gmag > gmaxWin) gmaxWin = cur.gmag;
      if (cur.gmag <= gateDps && cur.adev <= gateAcc) { if (!stillSince) stillSince = now; } else stillSince = 0;
    }
  }
  if (tofOk && tof.dataReady()) {
    tof.read(false);
    cur.dist = tof.ranging_data.range_mm;
    cur.distOk = tof.ranging_data.range_status == VL53L1X::RangeValid;
  }
  digitalWrite(PIN_BUZZER, (int32_t)(buzzUntil - now) > 0 ? BUZZER_ACTIVE_HIGH : !BUZZER_ACTIVE_HIGH);
}

static void calibrateGyro() {
  if (!mpuOk) return;
  float sx = 0, sy = 0, sz = 0; int n = 0;
  gbx = gby = gbz = 0;
  for (int i = 0; i < 200; i++) {
    float ax, ay, az, t, gx, gy, gz;
    if (mpuRead(ax, ay, az, t, gx, gy, gz)) { sx += gx; sy += gy; sz += gz; n++; }
    delay(5);
  }
  if (n) { gbx = sx / n; gby = sy / n; gbz = sz / n; }
}

static uint32_t stillMs() { return stillSince ? millis() - stillSince : 0; }

// ---------- Enlace ----------
static bool linkWait(uint8_t want, uint16_t id, uint32_t timeoutMs, Packet &out) {
  uint32_t t0 = millis();
  while (millis() - t0 < timeoutMs) {
    sampleSensors();
    Packet p;
    if (rx->poll(p) && p.id == id && (p.type == want || p.type == T_ERR)) { out = p; return true; }
    delay(1);
  }
  return false;
}

static void linkFlush() { while (Serial1.available()) Serial1.read(); rx->reset(); }

static bool camCmd(uint8_t type, const char *payload, String &resp, uint32_t timeoutMs = 1000) {
  linkFlush();
  uint16_t id = ++seq;
  linkSend(Serial1, type, id, (const uint8_t *)payload, payload ? strlen(payload) : 0);
  Packet p;
  if (!linkWait(T_ACK, id, timeoutMs, p)) { resp = "timeout"; return false; }
  resp = (const char *)p.data;
  return p.type == T_ACK;
}

static void updateLed() {
  uint8_t r = 0, g = 0, b = 0;
  if (WiFi.status() != WL_CONNECTED) { r = RGB_LEVEL; g = RGB_LEVEL / 3; }
  else if (mode == MODE_SCAN) b = RGB_LEVEL;
  else if (mode == MODE_STREAM) g = RGB_LEVEL;
  else r = RGB_LEVEL / 4;
  rgbLedWrite(PIN_RGB, r, g, b);
  rgbLedWrite(PIN_RGB2, r, g, b);
}

static void setMode(Mode m) {
  mode = m;
  if (m != MODE_STREAM) for (auto &v : viewers) if (v) v.stop();
  String r;
  if (m == MODE_SCAN) { camCmd(T_SET, ("framesize=" + scanSize).c_str(), r); camCmd(T_SET, ("quality=" + String(scanQ)).c_str(), r); }
  if (m == MODE_STREAM) { camCmd(T_SET, ("framesize=" + streamSize).c_str(), r); camCmd(T_SET, ("quality=" + String(streamQ)).c_str(), r); }
  updateLed();
  buzzUntil = millis() + 60;
}

static bool doSnap(int warm) {
  linkFlush();
  gmaxWin = 0;
  meta = Meta();
  meta.id = ++seq; meta.tReq = millis(); meta.s = cur;
  char w[8]; snprintf(w, sizeof(w), "%d", warm);
  linkSend(Serial1, T_SNAP, meta.id, (const uint8_t *)w, strlen(w));
  Packet p;
  if (!linkWait(T_FRAME, meta.id, 6000 + warm * 300, p) || p.type != T_FRAME || p.len < 5) return false;
  meta.tDone = millis();
  meta.camMs = meta.tDone - meta.tReq;
  meta.w = p.data[0] | (p.data[1] << 8); meta.h = p.data[2] | (p.data[3] << 8);
  jpegLen = p.len - 4; meta.bytes = jpegLen;
  memcpy(jpeg, p.data + 4, jpegLen);
  meta.gmax = gmaxWin; meta.moved = mpuOk && gmaxWin > gateDps; meta.valid = true;
  return true;
}

// Espera a que el escáner esté quieto y a distancia útil. Sin sensor presente, ese criterio se omite.
static bool waitReady(uint32_t timeoutMs, const char *&reason) {
  uint32_t t0 = millis();
  while (true) {
    sampleSensors();
    bool still = !mpuOk || stillMs() >= gateMs;
    bool inRange = !tofOk || (cur.distOk && cur.dist >= gateMin && cur.dist <= gateMax);
    if (still && inRange) return true;
    if (millis() - t0 > timeoutMs) { reason = !still ? "moving" : "out_of_range"; return false; }
    delay(2);
  }
}

// ---------- JSON ----------
static int sensJson(char *b, size_t n, const Sens &s) {
  return snprintf(b, n, "\"t_ms\":%lu,\"dist_mm\":%d,\"dist_ok\":%s,\"ax\":%.3f,\"ay\":%.3f,\"az\":%.3f,"
                  "\"gx\":%.2f,\"gy\":%.2f,\"gz\":%.2f,\"gmag\":%.2f,\"adev\":%.3f,\"temp\":%.1f",
                  (unsigned long)s.t, s.dist, s.distOk ? "true" : "false", s.ax, s.ay, s.az,
                  s.gx, s.gy, s.gz, s.gmag, s.adev, s.temp);
}

static String metaJson() {
  char b[512], sj[320];
  sensJson(sj, sizeof(sj), meta.s);
  snprintf(b, sizeof(b), "{\"valid\":%s,\"id\":%u,\"t_req_ms\":%lu,\"t_done_ms\":%lu,\"cam_ms\":%lu,\"w\":%u,\"h\":%u,"
           "\"bytes\":%lu,\"gmax_dps\":%.2f,\"moved\":%s,%s}",
           meta.valid ? "true" : "false", meta.id, (unsigned long)meta.tReq, (unsigned long)meta.tDone,
           (unsigned long)meta.camMs, meta.w, meta.h, (unsigned long)meta.bytes, meta.gmax,
           meta.moved ? "true" : "false", sj);
  return b;
}

static void sendJson(int code, const String &j) {
  server.sendHeader("Access-Control-Allow-Origin", "*");
  server.send(code, "application/json", j);
}

static void sendJpeg() {
  server.sendHeader("Access-Control-Allow-Origin", "*");
  server.sendHeader("Access-Control-Expose-Headers", "X-Capture");
  server.sendHeader("X-Capture", metaJson());
  server.setContentLength(jpegLen);
  server.send(200, "image/jpeg", "");
  server.client().write(jpeg, jpegLen);
}

// Envía un frame a todos los visores MJPEG conectados (llamado desde loop, sin bloquear al servidor HTTP).
static void pumpStream() {
  bool any = false;
  for (auto &v : viewers) { if (v && !v.connected()) v.stop(); any |= (bool)v; }
  if (mode != MODE_STREAM || !any || millis() - lastStreamMs < 1000u / max(1, streamFps)) return;
  lastStreamMs = millis();
  if (!doSnap(-1)) return;
  String hdr = metaJson();
  for (auto &v : viewers) {
    if (!v) continue;
    v.printf("--frame\r\nContent-Type: image/jpeg\r\nContent-Length: %lu\r\nX-Capture: %s\r\n\r\n", (unsigned long)jpegLen, hdr.c_str());
    v.write(jpeg, jpegLen);
    v.print("\r\n");
  }
}

// ---------- Handlers ----------
static void hIndex() {
  static const char html[] =
    "<meta name=viewport content='width=device-width'><body style='font-family:sans-serif;background:#0f172a;color:#e2e8f0'>"
    "<h3>ESP32-S3 concentrador</h3><p>Modo: <b id=md>?</b> "
    "<button onclick=\"setm('scan')\">Escáner 3D</button> <button onclick=\"setm('stream')\">Stream</button> "
    "<button onclick=\"setm('idle')\">Reposo</button></p>"
    "<img id=i style='max-width:100%;background:#000' src='/last.jpg'>"
    "<p><button onclick=\"snap('/capture')\">Capturar (con gate)</button> <button onclick=\"snap('/capture?force=1')\">Forzar</button> "
    "<button onclick=\"fetch('/buzzer?ms=200')\">Buzzer</button> <a href=/data style=color:#7dd3fc>/data</a> <a href=/status style=color:#7dd3fc>/status</a></p>"
    "<pre id=m></pre><script>"
    "async function mode(){const j=await (await fetch('/mode')).json();md.textContent=j.mode;"
    "if(j.mode=='stream')i.src='/stream';else if(i.src.endsWith('/stream'))i.src='/last.jpg'}"
    "async function setm(x){await fetch('/mode?m='+x);mode()}"
    "async function snap(u){m.textContent='...';const r=await fetch(u);"
    "if(r.ok){i.src=URL.createObjectURL(await r.blob());m.textContent=r.headers.get('X-Capture')}else m.textContent=await r.text()}"
    "mode();setInterval(()=>{if(!document.hidden)fetch('/mode').then(r=>r.json()).then(j=>md.textContent=j.mode)},3000)</script>";
  server.send(200, "text/html", html);
}

static void hMode() {
  if (server.hasArg("m")) {
    String m = server.arg("m");
    if (m == "scan") setMode(MODE_SCAN);
    else if (m == "stream") setMode(MODE_STREAM);
    else if (m == "idle") setMode(MODE_IDLE);
    else return sendJson(400, "{\"error\":\"use m=scan|stream|idle\"}");
  }
  int n = 0; for (auto &v : viewers) n += v ? 1 : 0;
  char b[64]; snprintf(b, sizeof(b), "{\"mode\":\"%s\",\"viewers\":%d}", modeName[mode], n);
  sendJson(200, b);
}

static bool requireMode(Mode m) {
  if (mode == m) return true;
  char b[96]; snprintf(b, sizeof(b), "{\"error\":\"wrong_mode\",\"mode\":\"%s\",\"need\":\"%s\"}", modeName[mode], modeName[m]);
  sendJson(409, b);
  return false;
}

static void hData() {
  char sj[320], b[400];
  sensJson(sj, sizeof(sj), cur);
  snprintf(b, sizeof(b), "{\"still_ms\":%lu,\"mpu\":%s,\"tof\":%s,%s}", (unsigned long)stillMs(),
           mpuOk ? "true" : "false", tofOk ? "true" : "false", sj);
  sendJson(200, b);
}

static void hLink() {
  uint32_t baud = server.hasArg("b") ? server.arg("b").toInt() : LINK_BAUD;
  Serial1.updateBaudRate(baud);
  linkFlush();
  if (baud == LINK_BAUD) linkSend(Serial1, T_PING, 0xFFFF, nullptr, 0);
  uint8_t buf[48]; size_t n = 0; uint32_t total = 0, t0 = millis();
  while (millis() - t0 < 2000) {
    while (Serial1.available()) { int c = Serial1.read(); if (n < sizeof(buf)) buf[n++] = c; total++; }
    delay(1);
  }
  String h; char t[4];
  for (size_t i = 0; i < n; i++) { snprintf(t, sizeof(t), "%02X", buf[i]); h += t; }
  Serial1.updateBaudRate(LINK_BAUD);
  char b[240];
  snprintf(b, sizeof(b), "{\"rx_pin\":%d,\"rx_level\":%d,\"bytes\":%u,\"hex\":\"%s\"}", PIN_CAM_RX, digitalRead(PIN_CAM_RX), (unsigned)total, h.c_str());
  sendJson(200, b);
}

static void hStatus() {
  String r; bool cam = camCmd(T_PING, nullptr, r, 400);
  char b[600];
  snprintf(b, sizeof(b), "{\"mode\":\"%s\",\"ip\":\"%s\",\"host\":\"%s.local\",\"rssi\":%d,\"uptime_s\":%lu,\"heap\":%u,\"psram\":%u,"
           "\"cam_ok\":%s,\"mpu_ok\":%s,\"tof_ok\":%s,\"crc_errors\":%lu,"
           "\"gate\":{\"dps\":%.1f,\"acc\":%.2f,\"ms\":%lu,\"min\":%d,\"max\":%d}}",
           modeName[mode], WiFi.localIP().toString().c_str(), HOSTNAME, WiFi.RSSI(), millis() / 1000, ESP.getFreeHeap(), ESP.getFreePsram(),
           cam ? "true" : "false", mpuOk ? "true" : "false", tofOk ? "true" : "false", (unsigned long)rx->crcErrors,
           gateDps, gateAcc, (unsigned long)gateMs, gateMin, gateMax);
  sendJson(200, b);
}

static void hCapture() {
  if (!requireMode(MODE_SCAN)) return;
  bool force = server.hasArg("force") && server.arg("force") != "0";
  int warm = server.arg("warm").toInt();
  uint32_t to = server.hasArg("timeout") ? server.arg("timeout").toInt() : 5000;
  const char *reason = "";
  if (!force && !waitReady(to, reason)) {
    char sj[320], b[420]; sensJson(sj, sizeof(sj), cur);
    snprintf(b, sizeof(b), "{\"error\":\"%s\",%s}", reason, sj);
    return sendJson(409, b);
  }
  if (!doSnap(warm)) return sendJson(504, "{\"error\":\"cam_timeout\"}");
  sendJpeg();
}

static void hLast() { if (!meta.valid) return sendJson(404, "{\"error\":\"no_capture_yet\"}"); sendJpeg(); }
static void hMeta() { sendJson(200, metaJson()); }

static void hConfig() {
  String out = "{";
  for (int i = 0; i < server.args(); i++) {
    String k = server.argName(i), v = server.arg(i), res;
    if (k == "gate_dps") { gateDps = v.toFloat(); res = "ok"; }
    else if (k == "gate_acc") { gateAcc = v.toFloat(); res = "ok"; }
    else if (k == "gate_ms") { gateMs = v.toInt(); res = "ok"; }
    else if (k == "gate_min") { gateMin = v.toInt(); res = "ok"; }
    else if (k == "gate_max") { gateMax = v.toInt(); res = "ok"; }
    else if (k == "scan_size") { scanSize = v; res = "ok"; }
    else if (k == "scan_q") { scanQ = v.toInt(); res = "ok"; }
    else if (k == "stream_size") { streamSize = v; res = "ok"; }
    else if (k == "stream_q") { streamQ = v.toInt(); res = "ok"; }
    else if (k == "stream_fps") { streamFps = constrain(v.toInt(), 1, 30); res = "ok"; }
    else { String kv = k + "=" + v; camCmd(T_SET, kv.c_str(), res); }
    out += String(i ? "," : "") + "\"" + k + "\":\"" + res + "\"";
  }
  sendJson(200, out + "}");
  if (server.hasArg("scan_size") || server.hasArg("scan_q") || server.hasArg("stream_size") || server.hasArg("stream_q")) setMode(mode);
}

static void hBuzzer() {
  int ms = constrain(server.hasArg("ms") ? server.arg("ms").toInt() : 200, 10, 3000);
  buzzUntil = millis() + ms;
  sendJson(200, "{\"ok\":true}");
}

static void hCalibrate() { calibrateGyro(); sendJson(200, "{\"ok\":true}"); }

// MJPEG continuo: registra al cliente y loop() -> pumpStream() le empuja los frames.
static void hStream() {
  if (!requireMode(MODE_STREAM)) return;
  for (auto &v : viewers) {
    if (v) continue;
    v = server.client();
    v.setNoDelay(true);
    v.print("HTTP/1.1 200 OK\r\nContent-Type: multipart/x-mixed-replace;boundary=frame\r\nCache-Control: no-store\r\n"
            "Access-Control-Allow-Origin: *\r\nAccess-Control-Expose-Headers: X-Capture\r\n\r\n");
    return;
  }
  sendJson(503, "{\"error\":\"max_viewers\"}");
}

// Un solo JPG en modo stream (para IA que consulta por polling)
static void hFrame() {
  if (!requireMode(MODE_STREAM)) return;
  if (!doSnap(-1)) return sendJson(504, "{\"error\":\"cam_timeout\"}");
  sendJpeg();
}

// ---------- Arranque ----------
void setup() {
  Serial.begin(115200);
  pinMode(PIN_BUTTON, INPUT_PULLUP);
  rgbLedWrite(PIN_RGB, RGB_LEVEL, RGB_LEVEL / 3, 0);
  rgbLedWrite(PIN_RGB2, RGB_LEVEL, RGB_LEVEL / 3, 0);
  pinMode(PIN_BUZZER, OUTPUT); digitalWrite(PIN_BUZZER, !BUZZER_ACTIVE_HIGH);
  pinMode(PIN_XSHUT, OUTPUT); digitalWrite(PIN_XSHUT, LOW); delay(10); digitalWrite(PIN_XSHUT, HIGH); delay(10);

  rxbuf = (uint8_t *)ps_malloc(MAX_JPEG + 16);
  jpeg = (uint8_t *)ps_malloc(MAX_JPEG);
  if (!rxbuf || !jpeg) { Serial.println("ERR: sin PSRAM (activa PSRAM=OPI)"); while (true) delay(1000); }
  Serial1.setRxBufferSize(16384);
  Serial1.begin(LINK_BAUD, SERIAL_8N1, PIN_CAM_RX, PIN_CAM_TX);
  rx = new LinkRx(Serial1, rxbuf, MAX_JPEG + 8);

  Wire.begin(PIN_SDA, PIN_SCL, 400000);
  Wire.beginTransmission(0x68);
  if (Wire.endTransmission() == 0) {
    mpuWrite(0x6B, 0x00); mpuWrite(0x1A, 0x03); mpuWrite(0x1B, 0x08); mpuWrite(0x1C, 0x08);
    mpuOk = true; calibrateGyro();
  }
  tof.setTimeout(100);
  if (tof.init()) {
    tof.setDistanceMode(VL53L1X::Long);          // hasta ~4 m
    tof.setMeasurementTimingBudget(50000);
    tof.startContinuous(50);
    tofOk = true;
  }
  Serial.printf("MPU6050: %s | VL53L1X: %s\n", mpuOk ? "OK" : "no detectado", tofOk ? "OK" : "no detectado");

  WiFi.setHostname(HOSTNAME);
  WiFi.mode(WIFI_STA);
  WiFi.setSleep(false);
  WiFi.begin(WIFI_SSID, WIFI_PASS);
  for (int i = 0; i < 40 && WiFi.status() != WL_CONNECTED; i++) { delay(500); Serial.print("."); }
  if (WiFi.status() != WL_CONNECTED) {
    Serial.printf("\nNo conecta a '%s' (estado %d). Redes 2.4 GHz visibles:\n", WIFI_SSID, (int)WiFi.status());
    WiFi.disconnect(false, false); delay(200);
    int n = WiFi.scanNetworks();
    for (int i = 0; i < n; i++)
      Serial.printf("  %-32s ch%-2d %4d dBm\n", WiFi.SSID(i).c_str(), WiFi.channel(i), WiFi.RSSI(i));
    if (n <= 0) Serial.println("  (ninguna)");
    WiFi.scanDelete();
    WiFi.begin(WIFI_SSID, WIFI_PASS);
  }
  MDNS.begin(HOSTNAME);

  server.on("/", hIndex); server.on("/data", hData); server.on("/status", hStatus); server.on("/link", hLink);
  server.on("/capture", hCapture); server.on("/last.jpg", hLast); server.on("/meta", hMeta);
  server.on("/config", hConfig); server.on("/buzzer", hBuzzer); server.on("/calibrate", hCalibrate);
  server.on("/stream", hStream); server.on("/frame", hFrame); server.on("/mode", hMode);
  server.begin();
  Serial.printf("\nIP %s  ->  http://%s/  (http://%s.local/)\n", WiFi.localIP().toString().c_str(),
                WiFi.localIP().toString().c_str(), HOSTNAME);
  setMode(MODE_SCAN);
  buzzUntil = millis() + 100;
}

// Pulsador: pulsación corta alterna escáner <-> stream (desde reposo vuelve a escáner)
static void pollButton() {
  static bool last = true; static uint32_t t = 0;
  bool now = digitalRead(PIN_BUTTON);
  if (now != last && millis() - t > 50) {
    t = millis(); last = now;
    if (!now) setMode(mode == MODE_SCAN ? MODE_STREAM : MODE_SCAN);
  }
}

void loop() {
  static uint32_t lastIp = 0;
  sampleSensors();
  server.handleClient();
  pollButton();
  pumpStream();
  static wl_status_t lastWl = WL_IDLE_STATUS;
  if (WiFi.status() != lastWl) { lastWl = WiFi.status(); updateLed(); }
  static uint32_t lastRetry = 0;
  if (WiFi.status() != WL_CONNECTED && millis() - lastRetry > 15000) { lastRetry = millis(); WiFi.disconnect(false, false); WiFi.begin(WIFI_SSID, WIFI_PASS); }
  if (millis() - lastIp > 10000) { lastIp = millis(); Serial.printf("IP %s\n", WiFi.localIP().toString().c_str()); }
  delay(1);
}
