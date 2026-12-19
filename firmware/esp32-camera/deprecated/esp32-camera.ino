// ESP32-CAM (AI-Thinker) - SOLO CÁMARA. Sin Wi-Fi: obedece al ESP32-S3 por UART.
// Placa Arduino: "AI Thinker ESP32-CAM". Cableado: CAM TX(GPIO1)->S3 GPIO17 | CAM RX(GPIO3)<-S3 GPIO18 | GND | 5V
// Para flashear: desconecta TX/RX del S3 (comparten UART0) y pon GPIO0 a GND.
// Comandos (S3->CAM): SNAP -> responde FRAME(w,h,jpeg) | SET "clave=valor" | PING
#include "esp_camera.h"
#include "link_protocol.h"

#define LINK_BAUD 921600     // igual que en el S3
#define FLASH_PIN 4          // LED flash de la placa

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

static uint8_t rxbuf[257];
static LinkRx rx(Serial, rxbuf, 256);

static bool initCamera() {
  camera_config_t c = {};
  c.ledc_channel = LEDC_CHANNEL_0; c.ledc_timer = LEDC_TIMER_0;
  c.pin_d0 = Y2_GPIO_NUM; c.pin_d1 = Y3_GPIO_NUM; c.pin_d2 = Y4_GPIO_NUM; c.pin_d3 = Y5_GPIO_NUM;
  c.pin_d4 = Y6_GPIO_NUM; c.pin_d5 = Y7_GPIO_NUM; c.pin_d6 = Y8_GPIO_NUM; c.pin_d7 = Y9_GPIO_NUM;
  c.pin_xclk = XCLK_GPIO_NUM; c.pin_pclk = PCLK_GPIO_NUM; c.pin_vsync = VSYNC_GPIO_NUM;
  c.pin_href = HREF_GPIO_NUM; c.pin_sccb_sda = SIOD_GPIO_NUM; c.pin_sccb_scl = SIOC_GPIO_NUM;
  c.pin_pwdn = PWDN_GPIO_NUM; c.pin_reset = RESET_GPIO_NUM;
  c.xclk_freq_hz = 10000000;  // 10 MHz: menos corriente, estable con la alimentación probada
  c.pixel_format = PIXFORMAT_JPEG;
  // Config liviana (estable con alimentación justa): SVGA máx., 1 búfer, calidad media. SET puede bajar la resolución, no subirla.
  c.frame_size = FRAMESIZE_SVGA; c.jpeg_quality = 12; c.fb_count = 1;
  c.fb_location = CAMERA_FB_IN_PSRAM; c.grab_mode = CAMERA_GRAB_LATEST;
  if (esp_camera_init(&c) != ESP_OK) return false;
  return true;
}

static void reply(uint8_t type, uint16_t id, const char *fmt, ...) {
  char b[96]; va_list ap; va_start(ap, fmt); int n = vsnprintf(b, sizeof(b), fmt, ap); va_end(ap);
  linkSend(Serial, type, id, (const uint8_t *)b, n);
}

static int framesizeFrom(const char *v) {
  static const struct { const char *n; int f; } t[] = {
    {"qvga", FRAMESIZE_QVGA}, {"cif", FRAMESIZE_CIF}, {"vga", FRAMESIZE_VGA}, {"svga", FRAMESIZE_SVGA},
    {"xga", FRAMESIZE_XGA}, {"hd", FRAMESIZE_HD}, {"sxga", FRAMESIZE_SXGA}, {"uxga", FRAMESIZE_UXGA}};
  for (auto &e : t) if (!strcasecmp(v, e.n)) return e.f;
  return atoi(v);
}

// SET "clave=valor"; devuelve true si se aplicó
static bool applySet(char *kv) {
  char *eq = strchr(kv, '=');
  if (!eq) return false;
  *eq = 0;
  const char *k = kv, *vs = eq + 1;
  int v = atoi(vs);
  sensor_t *s = esp_camera_sensor_get();
  if (!strcmp(k, "flash")) { digitalWrite(FLASH_PIN, v ? HIGH : LOW); return true; }
  if (!s) return false;
  int r = -1;
  if (!strcmp(k, "framesize")) r = s->set_framesize(s, (framesize_t)framesizeFrom(vs));
  else if (!strcmp(k, "quality")) r = s->set_quality(s, v);            // 4..63 (menor = mejor)
  else if (!strcmp(k, "brightness")) r = s->set_brightness(s, v);      // -2..2
  else if (!strcmp(k, "contrast")) r = s->set_contrast(s, v);
  else if (!strcmp(k, "saturation")) r = s->set_saturation(s, v);
  else if (!strcmp(k, "sharpness")) r = s->set_sharpness(s, v);
  else if (!strcmp(k, "denoise")) r = s->set_denoise(s, v);
  else if (!strcmp(k, "ae_level")) r = s->set_ae_level(s, v);          // -2..2
  else if (!strcmp(k, "aec_value")) r = s->set_aec_value(s, v);        // 0..1200
  else if (!strcmp(k, "agc_gain")) r = s->set_agc_gain(s, v);          // 0..30
  else if (!strcmp(k, "exposure_ctrl")) r = s->set_exposure_ctrl(s, v);
  else if (!strcmp(k, "gain_ctrl")) r = s->set_gain_ctrl(s, v);
  else if (!strcmp(k, "whitebal")) r = s->set_whitebal(s, v);
  else if (!strcmp(k, "awb_gain")) r = s->set_awb_gain(s, v);
  else if (!strcmp(k, "wb_mode")) r = s->set_wb_mode(s, v);
  else if (!strcmp(k, "aec2")) r = s->set_aec2(s, v);                  // modo noche
  else if (!strcmp(k, "lenc")) r = s->set_lenc(s, v);
  else if (!strcmp(k, "hmirror")) r = s->set_hmirror(s, v);
  else if (!strcmp(k, "vflip")) r = s->set_vflip(s, v);
  else if (!strcmp(k, "special_effect")) r = s->set_special_effect(s, v);
  return r == 0;
}

// SNAP [warm]: descarta 1+warm frames (el sensor captura continuo) para devolver uno expuesto después del pedido.
// warm < 0 (modo stream): no descarta nada y entrega el último frame disponible.
static void snap(uint16_t id, int warm) {
  for (int i = 0; warm >= 0 && i < 1 + min(warm, 10); i++) {
    camera_fb_t *old = esp_camera_fb_get();
    if (old) esp_camera_fb_return(old);
  }
  camera_fb_t *fb = esp_camera_fb_get();
  if (!fb) { reply(T_ERR, id, "fb_null"); return; }
  uint8_t dim[4] = {(uint8_t)fb->width, (uint8_t)(fb->width >> 8), (uint8_t)fb->height, (uint8_t)(fb->height >> 8)};
  linkSend(Serial, T_FRAME, id, dim, 4, fb->buf, fb->len);
  esp_camera_fb_return(fb);
}

void setup() {
  pinMode(FLASH_PIN, OUTPUT); digitalWrite(FLASH_PIN, LOW);
  Serial.setRxBufferSize(1024);
  Serial.begin(LINK_BAUD);
  if (!initCamera()) { reply(T_ERR, 0, "camera_init"); delay(2000); ESP.restart(); }
  reply(T_HELLO, 0, "cam_ready");
}

void loop() {
  Packet p;
  if (!rx.poll(p)) return;
  switch (p.type) {
    case T_PING: reply(T_ACK, p.id, "pong"); break;
    case T_SNAP: snap(p.id, p.len ? atoi((const char *)p.data) : 0); break;
    case T_SET: {
      char echo[96]; strlcpy(echo, (const char *)p.data, sizeof(echo));
      if (applySet((char *)p.data)) reply(T_ACK, p.id, "%s", echo); else reply(T_ERR, p.id, "bad_set:%s", echo);
      break;
    }
  }
}
