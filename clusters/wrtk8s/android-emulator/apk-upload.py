# PUT /apk/<name>.apk with "Authorization: Bearer <token>" stores the body in
# /apks and answers with its path, for mobile-mcp's mobile_install_app.
import hmac
import http.server
import os
import re

TOKEN = os.environ.get("MOBILEMCP_AUTH", "")
DIR = "/apks"
MAX_BYTES = 300 * 1024 * 1024
KEEP = 10


class Handler(http.server.BaseHTTPRequestHandler):
    def _reply(self, code, text):
        body = (text + "\n").encode()
        self.send_response(code)
        self.send_header("Content-Type", "text/plain")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self):
        if self.path == "/healthz":
            return self._reply(200, "ok")
        return self._reply(404, "not found")

    def do_PUT(self):
        if not TOKEN or not hmac.compare_digest(self.headers.get("Authorization", ""), "Bearer " + TOKEN):
            return self._reply(401, "unauthorized")
        match = re.fullmatch(r"/apk/([A-Za-z0-9._-]{1,80}\.apk)", self.path)
        if not match:
            return self._reply(400, "PUT /apk/<name>.apk")
        length = int(self.headers.get("Content-Length") or 0)
        if length <= 0 or length > MAX_BYTES:
            return self._reply(413, "body must be 1 byte to 300 MB")
        path = os.path.join(DIR, match.group(1))
        part = path + ".part"
        left = length
        with open(part, "wb") as out:
            while left:
                chunk = self.rfile.read(min(1 << 20, left))
                if not chunk:
                    break
                out.write(chunk)
                left -= len(chunk)
        if left:
            os.remove(part)
            return self._reply(400, "body shorter than Content-Length")
        os.replace(part, path)
        apks = sorted((os.path.join(DIR, n) for n in os.listdir(DIR) if n.endswith(".apk")), key=os.path.getmtime)
        for old in apks[:-KEEP]:
            os.remove(old)
        return self._reply(201, path)


http.server.ThreadingHTTPServer(("0.0.0.0", 8080), Handler).serve_forever()
