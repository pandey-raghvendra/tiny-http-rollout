import json
import unittest
from http.client import HTTPConnection
from http.server import ThreadingHTTPServer
from threading import Thread

from service.__main__ import RequestHandler


class ServiceTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        server = ThreadingHTTPServer(("127.0.0.1", 0), RequestHandler)
        cls.addClassCleanup(server.server_close)
        cls.port = server.server_port
        worker = Thread(target=server.serve_forever, daemon=True)
        worker.start()
        cls.addClassCleanup(worker.join)
        cls.addClassCleanup(server.shutdown)

    def get_json(self, path):
        connection = HTTPConnection("127.0.0.1", self.port, timeout=2)
        self.addCleanup(connection.close)
        connection.request("GET", path)
        response = connection.getresponse()
        self.assertEqual(response.getheader("Content-Type"), "application/json; charset=utf-8")
        return response.status, json.loads(response.read())

    def test_health(self):
        self.assertEqual(self.get_json("/health"), (200, {"status": "ok"}))

    def test_hello(self):
        self.assertEqual(self.get_json("/hello"), (200, {"message": "Hello, world!"}))
