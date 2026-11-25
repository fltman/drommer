# A stand-in SMS bridge on 127.0.0.1: hands out one invented message, then nothing (as fetch-messages.php does).
import http.server, sys
messages = ["What does the relay see? (invented)"]
class H(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        body = (messages.pop(0) if messages else "").encode()
        self.send_response(200); self.send_header("Content-Type", "text/plain; charset=utf-8"); self.end_headers(); self.wfile.write(body)
    def log_message(self, *a): pass
http.server.HTTPServer(("127.0.0.1", int(sys.argv[1])), H).serve_forever()
