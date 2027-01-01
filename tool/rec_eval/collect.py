"""Collects public playlists and radios for test/recommend/corpus.json.gz.

Serves web/ and this folder on localhost, opens collect.html in headless
Chrome and writes what the page reports. See README.md.

    python tool/rec_eval/collect.py out.json [chrome-path]
"""
import functools
import http.server
import os
import shutil
import subprocess
import sys
import tempfile
import threading

ROOT = os.path.dirname(os.path.abspath(__file__))
WEB = os.path.join(ROOT, '..', '..', 'web')
FILES = {
    '/collect.html': os.path.join(ROOT, 'collect.html'),
    '/aria_fetch.js': os.path.join(WEB, 'aria_fetch.js'),
    '/aria-core.js': os.path.join(WEB, 'core', 'aria-core.js'),
}


def main():
    target = sys.argv[1]
    chrome = sys.argv[2] if len(sys.argv) > 2 else (
        shutil.which('chrome') or shutil.which('google-chrome')
        or r'C:\Program Files\Google\Chrome\Application\chrome.exe')
    done, report = threading.Event(), []

    class Handler(http.server.BaseHTTPRequestHandler):
        def log_message(self, *_):
            pass

        def do_GET(self):
            path = FILES.get(self.path.split('?')[0])
            if path is None:
                return self.send_error(404)
            with open(path, 'rb') as file:
                body = file.read()
            self.send_response(200)
            self.send_header('Content-Type', 'text/html; charset=utf-8'
                             if path.endswith('.html') else 'text/javascript')
            self.end_headers()
            self.wfile.write(body)

        def do_POST(self):
            report.append(self.rfile.read(int(self.headers['Content-Length'])))
            self.send_response(204)
            self.end_headers()
            done.set()

    server = http.server.ThreadingHTTPServer(('127.0.0.1', 0), Handler)
    threading.Thread(target=server.serve_forever, daemon=True).start()
    profile = tempfile.mkdtemp(prefix='aria-rec-eval-')
    browser = subprocess.Popen(
        [chrome, '--headless=new', '--no-first-run',
         '--user-data-dir=' + profile,
         f'http://127.0.0.1:{server.server_port}/collect.html'],
        stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    ok = done.wait(200)
    browser.terminate()
    browser.wait(20)
    shutil.rmtree(profile, ignore_errors=True)
    if not ok:
        sys.exit('The page did not report in time.')
    with open(target, 'wb') as file:
        file.write(report[0])


if __name__ == '__main__':
    main()
