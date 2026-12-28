#!/usr/bin/env python3
"""Connectivity probes redirect to the library until the device hits /portal/allow, then go to the real server (portal again if that fails)."""
import http.client
import http.server
import os
import threading
import time

PORTAL_URL = os.environ.get("PORTAL_URL", "http://library.lan/")
TTL = int(os.environ.get("PORTAL_TTL", str(12 * 3600)))
LISTEN = os.environ.get("PORTAL_LISTEN", "127.0.0.1:8099")

allowed = {}
lock = threading.Lock()


def is_allowed(ip):
    with lock:
        return allowed.get(ip, 0) > time.time()


def allow(ip):
    now = time.time()
    with lock:
        for k in [k for k, exp in allowed.items() if exp <= now]:
            del allowed[k]
        allowed[ip] = now + TTL
    print(f"allowed {ip}", flush=True)


class Handler(http.server.BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def client_ip(self):
        return self.headers.get("X-Forwarded-For", self.client_address[0]).split(",")[0].strip()

    def reply(self, status, headers=None, body=b""):
        self.send_response(status)
        for k, v in (headers or {}).items():
            self.send_header(k, v)
        self.send_header("Cache-Control", "no-store")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        if body and self.command != "HEAD":
            self.wfile.write(body)

    def proxy(self, host):
        try:
            conn = http.client.HTTPConnection(host, 80, timeout=4)
            conn.request(self.command, self.path, headers={"Host": host, "User-Agent": self.headers.get("User-Agent", "")})
            resp = conn.getresponse()
            body = resp.read()
            conn.close()
        except OSError:
            return False
        headers = {k: v for k, v in resp.getheaders() if k.lower() in ("content-type", "location")}
        self.reply(resp.status, headers, body)
        return True

    def do_GET(self):
        ip = self.client_ip()
        if self.path.startswith("/portal/allow"):
            allow(ip)
            self.reply(204)
            return
        host = self.headers.get("Host", "").split(":")[0]
        if host and is_allowed(ip) and self.proxy(host):
            return
        body = f'<html><body><a href="{PORTAL_URL}">Offline library</a></body></html>'.encode()
        self.reply(302, {"Location": PORTAL_URL, "Content-Type": "text/html"}, body)

    do_HEAD = do_GET

    def log_message(self, fmt, *args):
        pass


if __name__ == "__main__":
    addr, port = LISTEN.rsplit(":", 1)
    http.server.ThreadingHTTPServer((addr, int(port)), Handler).serve_forever()
