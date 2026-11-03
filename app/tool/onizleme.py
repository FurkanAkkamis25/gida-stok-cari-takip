"""Web derlemesini (build/web) tarayıcıda önizlemek için küçük sunucu.

Tarayıcıya dosyaları önbelleğe almamasını söyler; böylece yeni derlemeden sonra
eski sürüm (ör. eski ikon yazı tipi) görünmez.

Kullanım:  python3 tool/onizleme.py          -> http://localhost:8766
"""
import functools
import http.server
import pathlib
import sys


class Onbelleksiz(http.server.SimpleHTTPRequestHandler):
    def end_headers(self):
        self.send_header("Cache-Control", "no-store")
        super().end_headers()


port = int(sys.argv[1]) if len(sys.argv) > 1 else 8766
klasor = pathlib.Path(__file__).resolve().parent.parent / "build" / "web"
print(f"http://localhost:{port}  ({klasor})", flush=True)
http.server.ThreadingHTTPServer(("127.0.0.1", port), functools.partial(Onbelleksiz, directory=str(klasor))).serve_forever()
