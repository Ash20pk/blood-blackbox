"""A pretend bank for the example shop. It answers a rate of zero when told to: python3 bank.py [zero]"""
import sys
from http.server import BaseHTTPRequestHandler, HTTPServer

RATE = 0 if "zero" in sys.argv else 4


class Bank(BaseHTTPRequestHandler):
    def do_GET(self):
        body = b'{"rate": %d, "token": "bank-secret-9f2"}' % RATE
        self.send_response(200)
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Set-Cookie", "sid=cookie-secret-77")
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, *a):
        pass


HTTPServer(("127.0.0.1", 9100), Bank).serve_forever()
