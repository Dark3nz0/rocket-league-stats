"""Tiny HTTP service around the reader (standard library only). The backend's PythonOcrReader calls it.
  POST /read   body = the image bytes (Content-Type image/jpeg or image/png)   ->  {"draft": {...}|null, "flags": [...], "engine": "..."}
  GET  /health -> {"status": "ok", "engine": "..."}
Env: OCR_ENGINE (default paddleocr), OCR_PORT (default 8000)."""
from __future__ import annotations

import json
import os
import sys
import threading
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from ocr_engine.pipeline import Reader  # noqa: E402

READER = Reader()
LOCK = threading.Lock()          # the OCR models are not thread safe; one photo at a time
MAX_BYTES = 12 * 1024 * 1024


class Handler(BaseHTTPRequestHandler):
    def _send(self, code: int, body: dict) -> None:
        raw = json.dumps(body, ensure_ascii=False).encode()
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(raw)))
        self.end_headers()
        self.wfile.write(raw)

    def do_GET(self) -> None:
        if self.path == "/health":
            self._send(200, {"status": "ok", "engine": READER.engine.name, "digitModel": READER.digits is not None})
        else:
            self._send(404, {"error": "not found"})

    def do_POST(self) -> None:
        if self.path != "/read":
            return self._send(404, {"error": "not found"})
        n = int(self.headers.get("Content-Length") or 0)
        if n <= 0 or n > MAX_BYTES:
            return self._send(413, {"error": "image missing or larger than 12 MB"})
        data = self.rfile.read(n)
        suffix = ".png" if "png" in (self.headers.get("Content-Type") or "") else ".jpg"
        try:
            with LOCK:
                self._send(200, READER.read_bytes(data, suffix))
        except Exception as e:      # a bad image must not take the service down
            self._send(500, {"error": type(e).__name__ + ": " + str(e)[:200]})

    def log_message(self, fmt, *args) -> None:
        sys.stderr.write("ocr: " + (fmt % args) + "\n")


if __name__ == "__main__":
    port = int(os.environ.get("OCR_PORT", "8000"))
    print(f"ocr service ({READER.engine.name}) on :{port}", flush=True)
    ThreadingHTTPServer(("0.0.0.0", port), Handler).serve_forever()
