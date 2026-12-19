#!/usr/bin/env python3
"""Helmet gateway: single reader of video (ESP32-CAM) and sensors (ESP32-S3).

Usage: python3 gateway.py --cam 192.168.1.100 [--port 8080] [--host 0.0.0.0] [--out captures]
       --cam takes an IP (uses http://IP:81/stream) or a full MJPEG URL (webcam, file, other worker).

Standard library only. Reads the stream once (the CAM serves one client) and fans it out to all.

  GET  /streaming            continuous MJPEG (many clients)
  GET  /frame                latest JPEG
  GET  /sensors              latest telemetry (TelemetryEvent + ageMs)
  GET  /sensors/history?n=50 last N readings
  POST /sensors              the S3 posts here (TelemetryEvent or legacy flat keys); data.capture=true saves frame+json
  POST /meta                 same, but always saves a capture (the S3 sends it only when the helmet is steady)
  GET  /captures             list of saved captures
  GET  /captures/<id>.jpg|.json
  GET  /status               camera, sensors and captures status
  GET|POST /beep?ms=200&n=1&gap=100   sounds the CAM buzzer (forwards to http://<cam>/beep)
"""
import argparse, collections, json, os, threading, time, urllib.request
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import urlparse, parse_qs

SOI, EOI = b"\xff\xd8", b"\xff\xd9"
BOUNDARY = "frame"


class State:
    def __init__(self, out_dir):
        self.cond = threading.Condition()
        self.frame, self.frame_seq, self.frame_ts = None, 0, 0.0
        self.frames = collections.deque(maxlen=60)       # (arrival time, jpeg) to pair with sensor events
        self.fps, self.cam_err, self.cam_url = 0.0, None, None
        self.lock = threading.Lock()
        self.sensor_last, self.sensor_ts = None, 0.0
        self.sensor_hist = collections.deque(maxlen=500)
        self.out = out_dir
        os.makedirs(out_dir, exist_ok=True)
        ids = [int(f[6:12]) for f in os.listdir(out_dir) if f.startswith("frame_") and f.endswith(".json") and f[6:12].isdigit()]
        self.cap_id = max(ids, default=0)


ST = None


def cam_reader(url):
    """Thread: keeps the camera stream open and reconnects when it drops."""
    ST.cam_url = url
    while True:
        try:
            ST.cam_err = None
            with urllib.request.urlopen(url, timeout=10) as r:
                buf, n, t0 = b"", 0, time.time()
                while True:
                    chunk = r.read(4096)
                    if not chunk:
                        raise ConnectionError("stream closed")
                    buf += chunk
                    while True:
                        a = buf.find(SOI)
                        b = buf.find(EOI, a + 2) if a >= 0 else -1
                        if a < 0 or b < 0:
                            break
                        jpg, buf = buf[a:b + 2], buf[b + 2:]
                        now = time.time()
                        with ST.cond:
                            ST.frame, ST.frame_ts = jpg, now
                            ST.frame_seq += 1
                            ST.frames.append((now, jpg))
                            ST.cond.notify_all()
                        n += 1
                        if now - t0 >= 2:
                            ST.fps, n, t0 = n / (now - t0), 0, now
                    if len(buf) > 2_000_000:
                        buf = b""
        except Exception as e:
            ST.cam_err, ST.fps = str(e), 0.0
            time.sleep(2)


def cam_beep(query):
    """Forwards the beep order to the CAM buzzer. Returns (status, body)."""
    if not ST.cam_url:
        return 503, {"error": "no_camera"}
    host = urlparse(ST.cam_url).hostname
    try:
        with urllib.request.urlopen(f"http://{host}/beep?{query}", timeout=3) as r:
            return 200, json.loads(r.read() or b"{}")
    except Exception as e:
        return 502, {"error": "cam_unreachable", "detail": str(e)}

def normalize(p):
    """Accepts TelemetryEvent or flat keys (dist_mm, ax...) and returns a TelemetryEvent."""
    d = dict(p.get("data") or {})
    legacy = {"dist_mm": "distanceMm", "ang_x": "angX", "ang_y": "angY", "ang_z": "angZ",
              "gx": "gx", "gy": "gy", "gz": "gz", "ax": "ax", "ay": "ay", "az": "az",
              "stable": "stable", "capture": "capture"}
    for k, v in legacy.items():
        if k in p and v not in d:
            d[v] = p[k]
    return {
        "schemaVersion": "1.0",
        "sessionId": str(p.get("sessionId", "default")),
        "deviceId": str(p.get("deviceId", "esp32s3")),
        "sequence": int(p.get("sequence", p.get("frame_id", 0))),
        "elapsedMs": int(p.get("elapsedMs", p.get("ts_ms", 0))),
        "data": d,
    }


def save_capture(ev, arrival):
    """Pairs the event with the frame closest to its arrival time and saves it."""
    with ST.cond:
        if not ST.frames:
            return None
        ts, jpg = min(ST.frames, key=lambda f: abs(f[0] - arrival))
    with ST.lock:
        ST.cap_id += 1
        cid = ST.cap_id
    base = os.path.join(ST.out, f"frame_{cid:06d}")
    with open(base + ".jpg", "wb") as f:
        f.write(jpg)
    meta = dict(ev, captureId=cid, frameDeltaMs=int((ts - arrival) * 1000))
    with open(base + ".json", "w") as f:
        json.dump(meta, f)
    return cid


class H(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def _send(self, code, body, ctype="application/json", extra=None):
        if isinstance(body, (dict, list)):
            body = json.dumps(body).encode()
        self.send_response(code)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Access-Control-Allow-Origin", "*")
        self.send_header("Cache-Control", "no-store")
        for k, v in (extra or {}).items():
            self.send_header(k, v)
        self.end_headers()
        self.wfile.write(body)

    def do_OPTIONS(self):
        self.send_response(204)
        self.send_header("Access-Control-Allow-Origin", "*")
        self.send_header("Access-Control-Allow-Methods", "GET, POST, OPTIONS")
        self.send_header("Access-Control-Allow-Headers", "Content-Type")
        self.send_header("Content-Length", "0")
        self.end_headers()

    def do_GET(self):
        u = urlparse(self.path)
        path, q = u.path.rstrip("/") or "/", parse_qs(u.query)
        if path == "/":
            return self._send(200, b"<h3>Helmet gateway</h3><img src='/streaming' style='max-width:100%'>"
                                   b"<p><a href='/sensors'>sensors</a> | <a href='/status'>status</a> | <a href='/captures'>captures</a></p>", "text/html")
        if path == "/streaming":
            return self._stream()
        if path == "/frame":
            if ST.frame is None:
                return self._send(503, {"error": "no_frame", "detail": ST.cam_err})
            return self._send(200, ST.frame, "image/jpeg", {"X-Frame-Age-Ms": str(int((time.time() - ST.frame_ts) * 1000))})
        if path == "/sensors":
            if ST.sensor_last is None:
                return self._send(404, {"error": "no_sensor_data_yet"})
            return self._send(200, dict(ST.sensor_last, ageMs=int((time.time() - ST.sensor_ts) * 1000)))
        if path == "/sensors/history":
            n = int(q.get("n", ["50"])[0])
            return self._send(200, list(ST.sensor_hist)[-n:])
        if path == "/captures":
            ids = sorted(f[:-5] for f in os.listdir(ST.out) if f.endswith(".json"))
            return self._send(200, [{"id": i, "jpg": f"/captures/{i}.jpg", "json": f"/captures/{i}.json"} for i in ids])
        if path.startswith("/captures/"):
            name = os.path.basename(path)
            fp = os.path.join(ST.out, name)
            if not name.startswith("frame_") or not os.path.isfile(fp):
                return self._send(404, {"error": "not_found"})
            with open(fp, "rb") as f:
                return self._send(200, f.read(), "image/jpeg" if name.endswith(".jpg") else "application/json")
        if path == "/beep":
            return self._send(*cam_beep(u.query))
        if path == "/status":
            now = time.time()
            return self._send(200, {
                "camera": {"url": ST.cam_url, "ok": ST.cam_err is None and ST.frame is not None, "error": ST.cam_err,
                           "fps": round(ST.fps, 1), "frameAgeMs": int((now - ST.frame_ts) * 1000) if ST.frame else None},
                "sensors": {"ok": ST.sensor_last is not None and now - ST.sensor_ts < 5,
                            "ageMs": int((now - ST.sensor_ts) * 1000) if ST.sensor_last else None,
                            "count": len(ST.sensor_hist)},
                "captures": ST.cap_id})
        self._send(404, {"error": "not_found"})

    def do_POST(self):
        u = urlparse(self.path)
        path = u.path.rstrip("/")
        if path == "/beep":
            return self._send(*cam_beep(u.query))
        if path not in ("/sensors", "/meta"):
            return self._send(404, {"error": "not_found"})
        try:
            body = self.rfile.read(int(self.headers.get("Content-Length", 0)))
            ev = normalize(json.loads(body or b"{}"))
        except Exception as e:
            return self._send(400, {"error": "bad_json", "detail": str(e)})
        now = time.time()
        ST.sensor_last, ST.sensor_ts = ev, now
        ST.sensor_hist.append(dict(ev, receivedAt=now))
        cid = save_capture(ev, now) if (ev["data"].get("capture") or path == "/meta") else None
        self._send(200, {"ok": True, "captureId": cid})

    def _stream(self):
        self.send_response(200)
        self.send_header("Content-Type", f"multipart/x-mixed-replace; boundary={BOUNDARY}")
        self.send_header("Access-Control-Allow-Origin", "*")
        self.send_header("Cache-Control", "no-store")
        self.send_header("Connection", "close")
        self.end_headers()
        seq = 0
        try:
            while True:
                with ST.cond:
                    ST.cond.wait_for(lambda: ST.frame_seq != seq, timeout=10)
                    jpg, seq = ST.frame, ST.frame_seq
                if jpg is None:
                    continue
                self.wfile.write(f"--{BOUNDARY}\r\nContent-Type: image/jpeg\r\nContent-Length: {len(jpg)}\r\n\r\n".encode() + jpg + b"\r\n")
        except (BrokenPipeError, ConnectionResetError):
            pass

    def log_message(self, *a):
        pass


def main():
    global ST
    ap = argparse.ArgumentParser()
    ap.add_argument("--cam", help="ESP32-CAM IP or full MJPEG URL")
    ap.add_argument("--host", default="0.0.0.0")
    ap.add_argument("--port", type=int, default=8080)
    ap.add_argument("--out", default="captures")
    a = ap.parse_args()
    ST = State(a.out)
    if a.cam:
        url = a.cam if a.cam.startswith("http") else f"http://{a.cam}:81/stream"
        threading.Thread(target=cam_reader, args=(url,), daemon=True).start()
    print(f"Gateway at http://{a.host}:{a.port}  (camera: {a.cam or 'none'})")
    ThreadingHTTPServer((a.host, a.port), H).serve_forever()


if __name__ == "__main__":
    main()
