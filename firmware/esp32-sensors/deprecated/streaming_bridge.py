#!/usr/bin/env python3
"""Puente: expone el ESP32-S3 (concentrador) en http://127.0.0.1/streaming

Uso:  python3 streaming_bridge.py [--esp esp32s3.local|IP] [--port 80]
Puerto 80 requiere privilegios en Linux/macOS (sudo, o --port 8080 y usar :8080).
Rutas: /streaming (MJPEG debug) · /capture[?force=1&warm=N] (JPG + cabecera X-Capture)
       /last.jpg · /meta · /data (IMU+distancia) · /status · /config?k=v · /buzzer?ms=200
       /calibrate · /mode?m=scan|stream|idle · /frame (1 JPG en modo stream)
Si el ESP está en otro modo, /streaming y /frame lo pasan a stream y /capture a scan
(--no-auto lo desactiva). Así quien consume la URL no necesita tocar el botón.
Modo CAM sola (sin S3): --cam-ip <IP> con firmware cam_test: /streaming -> http://IP:81/stream, /frame y /capture -> /jpg.
Solo librería estándar. La PC debe estar en la Wi-Fi "J1404".
"""
import argparse, io, socket, urllib.error, urllib.request
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

ROUTES = {"/streaming": "/stream"}
ROUTES.update({p: p for p in ("/capture", "/last.jpg", "/meta", "/data", "/status", "/config", "/buzzer", "/calibrate", "/mode", "/frame")})
ESP = "esp32s3.local"
AUTO = True
CAM = None   # IP de la ESP32-CAM con firmware cam_test (modo sin S3)
CAM_ROUTES = {"/streaming": ("81", "/stream"), "/frame": ("80", "/jpg"), "/capture": ("80", "/jpg"), "/last.jpg": ("80", "/jpg"), "/status": ("80", "/pins")}
NEED_MODE = {"/streaming": "stream", "/frame": "stream", "/capture": "scan"}

def _get(url):
    try:
        return urllib.request.urlopen(url, timeout=30)
    except urllib.error.HTTPError as e:
        return e   # un HTTPError también es una respuesta legible: se reenvía tal cual

def open_esp(path, query, want):
    """Abre la URL del ESP; si responde 409 wrong_mode (p. ej. se usó el botón), cambia de modo y reintenta."""
    url = f"http://{ESP}{path}" + (f"?{query}" if query else "")
    r = _get(url)
    if r.status == 409 and AUTO and want:
        body = r.read()
        if b"wrong_mode" in body:
            urllib.request.urlopen(f"http://{ESP}/mode?m={want}", timeout=10).read()
            return _get(url)
        r = urllib.error.HTTPError(url, 409, r.msg, r.headers, io.BytesIO(body))
    return r

class Bridge(BaseHTTPRequestHandler):
    def do_GET(self):
        path, _, query = self.path.partition("?")
        if path in ("/", "/index.html"):
            body = b"<h3>Streaming</h3><img src='/streaming' style='max-width:100%'><p><a href='/mode?m=scan'>modo scan</a> | <a href='/mode?m=stream'>modo stream</a> | <a href='/data'>data</a> | <a href='/status'>status</a> | <a href='/capture?force=1'>capture</a></p>"
            self.send_response(200); self.send_header("Content-Type", "text/html")
            self.send_header("Content-Length", str(len(body))); self.end_headers()
            self.wfile.write(body); return
        if path not in (CAM_ROUTES if CAM else ROUTES):
            self.send_error(404); return
        try:
            if CAM:
                port, cpath = CAM_ROUTES[path]
                resp = _get(f"http://{CAM}:{port}{cpath}")
            else:
                resp = open_esp(ROUTES[path], query, NEED_MODE.get(path))
            with resp as r:
                self.send_response(r.status)
                self.send_header("Content-Type", r.headers.get("Content-Type", "application/octet-stream"))
                if r.headers.get("X-Capture"): self.send_header("X-Capture", r.headers["X-Capture"])
                self.send_header("Access-Control-Allow-Origin", "*")
                self.send_header("Cache-Control", "no-store")
                self.end_headers()
                while chunk := r.read(4096):
                    self.wfile.write(chunk); self.wfile.flush()
        except (BrokenPipeError, ConnectionResetError):
            pass
        except Exception as e:
            try: self.send_error(502, f"ESP no accesible ({ESP}): {e}")
            except Exception: pass

    def log_message(self, *a):
        pass


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--esp", default=ESP, help="IP o hostname del ESP32-S3")
    ap.add_argument("--cam-ip", help="IP de la ESP32-CAM con cam_test (modo sin S3)")
    ap.add_argument("--port", type=int, default=80)
    ap.add_argument("--no-auto", action="store_true", help="no cambiar el modo del ESP automáticamente")
    a = ap.parse_args(); ESP = a.esp; AUTO = not a.no_auto; CAM = a.cam_ip
    if CAM: print(f"Modo CAM sola: {CAM}")
    else:
      try: print(f"ESP {ESP} -> {socket.gethostbyname(ESP)}")
      except OSError: print(f"AVISO: no resuelvo {ESP}; usa --esp <IP>")
    print(f"Sirviendo en http://127.0.0.1:{a.port}/streaming")
    ThreadingHTTPServer(("127.0.0.1", a.port), Bridge).serve_forever()
