#pragma once
// Protocolo binario S3 <-> CAM (copia idéntica en ambos sketches; si cambias uno, cambia el otro).
// Trama: A5 5A | tipo(1) | id(u16) | len(u32) | payload | crc32(u32)   (little-endian)
// crc32 = esp_crc32_le encadenado sobre tipo..payload.
#include <Arduino.h>
#include "esp_crc.h"

enum : uint8_t {
  T_PING = 'P', T_SNAP = 'S', T_SET = 'C',            // S3 -> CAM
  T_ACK = 'A', T_ERR = 'E', T_FRAME = 'F', T_HELLO = 'H'  // CAM -> S3 (FRAME: w u16, h u16, jpeg)
};

struct Packet { uint8_t type; uint16_t id; uint32_t len; uint8_t *data; };

inline void linkSend(Stream &s, uint8_t type, uint16_t id, const uint8_t *a = nullptr, uint32_t alen = 0,
                     const uint8_t *b = nullptr, uint32_t blen = 0) {
  uint32_t len = alen + blen;
  uint8_t h[9] = {0xA5, 0x5A, type, (uint8_t)id, (uint8_t)(id >> 8),
                  (uint8_t)len, (uint8_t)(len >> 8), (uint8_t)(len >> 16), (uint8_t)(len >> 24)};
  uint32_t crc = esp_crc32_le(0, h + 2, 7);
  if (alen) crc = esp_crc32_le(crc, a, alen);
  if (blen) crc = esp_crc32_le(crc, b, blen);
  s.write(h, 9);
  if (alen) s.write(a, alen);
  if (blen) s.write(b, blen);
  s.write((const uint8_t *)&crc, 4);
}

class LinkRx {
 public:
  uint32_t crcErrors = 0;
  LinkRx(Stream &s, uint8_t *buf, uint32_t cap) : s_(s), buf_(buf), cap_(cap) {}

  // Consume los bytes disponibles; true cuando hay un paquete válido (payload con '\0' final).
  void reset() { st_ = M1; }

  bool poll(Packet &out) {
    while (s_.available()) {
      switch (st_) {
        case M1: if (s_.read() == 0xA5) st_ = M2; break;
        case M2: { int c = s_.read(); st_ = (c == 0x5A) ? HDR : (c == 0xA5 ? M2 : M1); hi_ = 0; break; }
        case HDR:
          hdr_[hi_++] = s_.read();
          if (hi_ == 7) {
            len_ = hdr_[3] | (hdr_[4] << 8) | (hdr_[5] << 16) | ((uint32_t)hdr_[6] << 24);
            if (len_ > cap_) { st_ = M1; break; }
            crc_ = esp_crc32_le(0, hdr_, 7); got_ = 0; ci_ = 0;
            st_ = len_ ? BODY : CRC;
          }
          break;
        case BODY: {
          size_t n = s_.readBytes(buf_ + got_, min((uint32_t)s_.available(), len_ - got_));
          crc_ = esp_crc32_le(crc_, buf_ + got_, n); got_ += n;
          if (got_ == len_) st_ = CRC;
          break;
        }
        case CRC:
          cb_[ci_++] = s_.read();
          if (ci_ == 4) {
            st_ = M1;
            uint32_t rx; memcpy(&rx, cb_, 4);
            if (rx == crc_) {
              buf_[len_] = 0;
              out = {hdr_[0], (uint16_t)(hdr_[1] | (hdr_[2] << 8)), len_, buf_};
              return true;
            }
            crcErrors++;
          }
          break;
      }
    }
    return false;
  }

 private:
  enum { M1, M2, HDR, BODY, CRC } st_ = M1;
  Stream &s_; uint8_t *buf_; uint32_t cap_;
  uint8_t hdr_[7], cb_[4]; uint8_t hi_ = 0, ci_ = 0;
  uint32_t len_ = 0, got_ = 0, crc_ = 0;
};
