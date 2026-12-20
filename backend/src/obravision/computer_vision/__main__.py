from __future__ import annotations

import argparse
import logging
import socket

import uvicorn

from obravision.config.settings import get_settings

# A small send buffer makes slow clients skip frames instead of watching delayed video.
SEND_BUFFER_BYTES = 128 * 1024


def main() -> None:
    parser = argparse.ArgumentParser(prog="python -m obravision.computer_vision")
    parser.add_argument("--host", default="127.0.0.1")
    parser.add_argument("--port", type=int, default=get_settings().vision_port)
    args = parser.parse_args()

    with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as sock:
        sock.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
        sock.setsockopt(socket.SOL_SOCKET, socket.SO_SNDBUF, SEND_BUFFER_BYTES)
        sock.bind((args.host, args.port))
        config = uvicorn.Config(
            "obravision.computer_vision.main:app", log_level="info", timeout_graceful_shutdown=3
        )
        # The phone sends up to 30 images per second, which would bury every other log line.
        logging.getLogger("uvicorn.access").addFilter(lambda r: '"POST /ingest/frame' not in r.getMessage())
        print(f"Vision Worker: http://{args.host}:{args.port}", flush=True)
        uvicorn.Server(config).run(sockets=[sock])


if __name__ == "__main__":
    main()
