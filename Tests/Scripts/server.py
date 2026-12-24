"""Serves one file in every way a download can go wrong. Prints its port."""

import http.server
import sys

PAYLOAD = open(sys.argv[1], "rb").read()
HITS = {}


class Handler(http.server.BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def do_GET(self):
        name = self.path.strip("/").split("/")[0]
        hit = HITS[name] = HITS.get(name, 0) + 1
        if name == "hits":
            body = str(HITS.get(self.path.strip("/").split("/")[1], 0)).encode()
            return self.reply(200, body)
        if name == "gone":
            return self.reply(404, b"Not Found")
        if name == "broken":
            return self.reply(503, b"busy")
        if name == "wrong":
            return self.reply(200, b"x" * len(PAYLOAD))
        if name == "page":
            return self.reply(200, b"<html>Sign in to this Wi-Fi</html>")

        start = 0
        requested = self.headers.get("Range")
        if requested and name != "norange":
            start = int(requested.split("=")[1].split("-")[0])
        if start >= len(PAYLOAD):
            return self.reply(416, b"")
        body = PAYLOAD[start:]
        self.send_response(206 if start else 200)
        self.send_header("Content-Length", str(len(body)))
        if start:
            self.send_header("Content-Range", f"bytes {start}-{len(PAYLOAD) - 1}/{len(PAYLOAD)}")
        self.end_headers()
        # "cut" drops the first connection halfway, "cutalways" every one.
        if name == "cutalways" or (name == "cut" and hit == 1):
            body = body[: len(body) // 2]
        self.wfile.write(body)

    def reply(self, status, body):
        self.send_response(status)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)


server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Handler)
print(server.server_address[1], flush=True)
server.serve_forever()
