import argparse
import json
import os
import signal
from http import HTTPStatus
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer


class RequestHandler(BaseHTTPRequestHandler):
    service_version = os.environ.get("SERVICE_VERSION", "1.0")
    routes = {
        "/health": {"status": "ok"},
        "/hello": {"message": "Hello, world!"},
    }

    def do_GET(self):
        self.send_json()

    def do_HEAD(self):
        self.send_json(include_body=False)

    def send_json(self, include_body=True):
        path, _, _ = self.path.partition("?")
        payload = self.routes.get(path)
        status = HTTPStatus.OK
        if payload is None:
            status = HTTPStatus.NOT_FOUND
            payload = {"error": "not found"}

        body = json.dumps(payload).encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.send_header("X-Service-Version", self.service_version)
        self.end_headers()
        if include_body:
            self.wfile.write(body)


def stop_on_sigterm(signum, frame):
    raise SystemExit(0)


def main():
    parser = argparse.ArgumentParser(description="Run the tiny local HTTP service.")
    parser.add_argument("--host", default="127.0.0.1", help="Listening address (default: 127.0.0.1)")
    parser.add_argument("--port", type=int, default=8000, help="Listening port (default: 8000)")
    args = parser.parse_args()
    if not 0 <= args.port <= 65535:
        parser.error("--port must be between 0 and 65535")

    try:
        server = ThreadingHTTPServer((args.host, args.port), RequestHandler)
    except OSError as error:
        parser.exit(1, f"Could not start the server: {error}\n")

    with server:
        server.daemon_threads = False
        signal.signal(signal.SIGTERM, stop_on_sigterm)
        print(f"Listening at http://{args.host}:{server.server_port}", flush=True)
        try:
            server.serve_forever()
        except KeyboardInterrupt:
            pass


if __name__ == "__main__":
    main()
