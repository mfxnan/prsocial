#!/usr/bin/env python3
"""Monitor log prsocial lewat browser.

Jalankan di Termux bersama program utama:
    python monitor.py            # http://127.0.0.1:8765
Lalu expose pakai cloudflared:
    cloudflared tunnel --url http://127.0.0.1:8765
Buka URL trycloudflare yang muncul. Halaman auto-refresh 3 detik.
Tambahkan ?token=RAHASIA dan set env MONITOR_TOKEN untuk kunci akses.
"""
import html
import os
from http.server import BaseHTTPRequestHandler, HTTPServer
from urllib.parse import urlparse, parse_qs

LOG_FILE = os.environ.get("MONITOR_LOG", "pr_social_debug.log")
TOKEN = os.environ.get("MONITOR_TOKEN", "")
PORT = int(os.environ.get("MONITOR_PORT", "8765"))


def tail(path, lines=200):
    try:
        with open(path, encoding="utf-8", errors="replace") as f:
            return "".join(f.readlines()[-lines:])
    except OSError:
        return "(log belum ada — program utama belum jalan?)"


class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        q = parse_qs(urlparse(self.path).query)
        if TOKEN and q.get("token", [""])[0] != TOKEN:
            self.send_response(403)
            self.end_headers()
            self.wfile.write(b"token salah")
            return
        body = ("<!doctype html><meta charset=utf-8>"
                "<meta http-equiv=refresh content=3>"
                "<title>prsocial monitor</title>"
                "<body style='background:#111;color:#ddd;"
                "font-family:monospace;white-space:pre-wrap'>"
                + html.escape(tail(LOG_FILE)) + "</body>").encode()
        self.send_response(200)
        self.send_header("Content-Type", "text/html; charset=utf-8")
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, *a):
        pass


if __name__ == "__main__":
    print(f"monitor di http://127.0.0.1:{PORT}  log={LOG_FILE}")
    HTTPServer(("127.0.0.1", PORT), Handler).serve_forever()
