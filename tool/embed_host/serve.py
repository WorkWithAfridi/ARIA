"""Serves a packed web build and the embed test page (docs/WEB_EMBED.md).

    python tool/embed_host/serve.py [build/web-dist]

ARIA:      http://localhost:8080/ARIA/   (the same path as on GitHub Pages)
Test page: http://localhost:5173/        (an allowed origin)
"""
import sys
import threading
from functools import partial
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

build = Path(sys.argv[1] if len(sys.argv) > 1 else 'build/web-dist').resolve()
page = Path(__file__).resolve().parent


class Aria(SimpleHTTPRequestHandler):
    def send_head(self):
        if not self.path.startswith('/ARIA/'):
            self.send_error(404)
            return None
        self.path = self.path[len('/ARIA'):]
        return super().send_head()


class Host(SimpleHTTPRequestHandler):
    def send_head(self):
        # Client-side routes: every address is the one page.
        self.path = '/index.html'
        return super().send_head()


for handler, folder, port in ((Host, page, 5173), (Aria, build, 8080)):
    server = ThreadingHTTPServer(
        ('127.0.0.1', port), partial(handler, directory=str(folder)))
    threading.Thread(target=server.serve_forever).start()
print('ARIA: http://localhost:8080/ARIA/\nTest page: http://localhost:5173/')
