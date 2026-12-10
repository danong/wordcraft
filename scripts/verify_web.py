"""Serve the current Web build on a temporary loopback port during browser checks."""

import signal
import subprocess
import sys
from functools import partial
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from threading import Thread


class BuildHandler(SimpleHTTPRequestHandler):
    def log_request(self, code="-", size="-"):
        if str(code).startswith(("4", "5")):
            super().log_request(code, size)


def interrupt(signum, _frame):
    raise SystemExit(128 + signum)


def main():
    node, *args = sys.argv[1:]
    handler = partial(BuildHandler, directory="build")
    try:
        server = ThreadingHTTPServer(("127.0.0.1", 0), handler)
    except PermissionError as error:
        print(f"Cannot start local HTTP server: {error}. Run with loopback socket access.", file=sys.stderr)
        return 1

    with server:
        thread = Thread(target=server.serve_forever, daemon=True)
        thread.start()
        try:
            url = f"http://127.0.0.1:{server.server_port}/web/"
            with subprocess.Popen([node, "scripts/browser-smoke.mjs", url, *args]) as browser:
                try:
                    return browser.wait()
                finally:
                    if browser.poll() is None:
                        browser.terminate()
        finally:
            server.shutdown()
            thread.join()


if __name__ == "__main__":
    signal.signal(signal.SIGTERM, interrupt)
    signal.signal(signal.SIGINT, interrupt)
    sys.exit(main())
