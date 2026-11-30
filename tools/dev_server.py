#!/usr/bin/env python3
"""Live-reload dev server for the Skyhop web build.

Watches the project, re-exports the Web preset on change, serves build/web on
http://localhost:8000 and pushes a reload (or an error overlay) to open tabs via SSE.

Usage: python3 tools/dev_server.py [--port 8000] [--godot godot]
"""

from __future__ import annotations

import argparse
import http.server
import os
import queue
import subprocess
import threading
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT_DIR = ROOT / "build" / "web"
WATCH = [ROOT / "src", ROOT / "assets", ROOT / "project.godot", ROOT / "export_presets.cfg"]
WATCH_EXT = {".gd", ".tscn", ".tres", ".gdshader", ".txt", ".png", ".ogg", ".wav", ".ttf", ".godot", ".cfg"}
DEBOUNCE_S = 1.0

CLIENT_JS = """
<script>
(() => {
  const es = new EventSource('/__events');
  let box;
  es.addEventListener('reload', () => location.reload());
  es.addEventListener('building', () => banner('#2b6cb0', 'Rebuilding…'));
  es.addEventListener('error', (e) => { if (e.data) banner('#c53030', e.data); });
  function banner(color, text) {
    box = box || document.body.appendChild(document.createElement('pre'));
    Object.assign(box.style, {position:'fixed',left:0,right:0,top:0,margin:0,padding:'8px',
      font:'12px monospace',color:'#fff',background:color,zIndex:99999,maxHeight:'50vh',
      overflow:'auto',whiteSpace:'pre-wrap'});
    box.textContent = text;
  }
})();
</script>
"""

WAITING_PAGE = (
    "<!doctype html><title>Skyhop dev</title><body style='font:16px sans-serif;"
    "background:#1a202c;color:#e2e8f0;display:grid;place-items:center;height:100vh'>"
    "<div>Waiting for first web build…</div>" + CLIENT_JS + "</body>"
)


class Hub:
    """Fan-out of server-sent events to connected browser tabs."""

    def __init__(self) -> None:
        self._clients: list[queue.Queue[tuple[str, str]]] = []
        self._lock = threading.Lock()
        self.last_error = ""

    def subscribe(self) -> queue.Queue[tuple[str, str]]:
        q: queue.Queue[tuple[str, str]] = queue.Queue()
        with self._lock:
            self._clients.append(q)
        if self.last_error:
            q.put(("error", self.last_error))
        return q

    def unsubscribe(self, q: queue.Queue[tuple[str, str]]) -> None:
        with self._lock:
            if q in self._clients:
                self._clients.remove(q)

    def publish(self, event: str, data: str = "") -> None:
        with self._lock:
            for q in self._clients:
                q.put((event, data))


HUB = Hub()


def snapshot() -> dict[str, float]:
    files: dict[str, float] = {}
    for base in WATCH:
        if base.is_file():
            files[str(base)] = base.stat().st_mtime
        elif base.is_dir():
            for p in base.rglob("*"):
                if p.suffix in WATCH_EXT and p.is_file():
                    files[str(p)] = p.stat().st_mtime
    return files


def build(godot: str) -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    HUB.publish("building")
    print("[dev] exporting web build…", flush=True)
    t0 = time.time()
    proc = subprocess.run(
        [godot, "--headless", "--path", str(ROOT), "--export-debug", "Web",
         str(OUT_DIR / "index.html")],
        capture_output=True, text=True, check=False,
    )
    log = proc.stdout + proc.stderr
    errors = [ln for ln in log.splitlines() if "ERROR" in ln or "SCRIPT ERROR" in ln or "Parse Error" in ln]
    if proc.returncode != 0 or not (OUT_DIR / "index.html").exists():
        HUB.last_error = "Build failed:\n" + ("\n".join(errors) or log[-4000:])
        print(HUB.last_error, flush=True)
        HUB.publish("error", HUB.last_error)
        return
    HUB.last_error = "\n".join(errors[:40]) if errors else ""
    print(f"[dev] built in {time.time() - t0:.1f}s ({len(errors)} error lines)", flush=True)
    HUB.publish("reload")


def watch_loop(godot: str) -> None:
    prev = snapshot()
    build(godot)
    while True:
        time.sleep(0.5)
        cur = snapshot()
        if cur != prev:
            # Debounce: wait until the tree is stable for DEBOUNCE_S.
            while True:
                time.sleep(DEBOUNCE_S)
                nxt = snapshot()
                if nxt == cur:
                    break
                cur = nxt
            prev = cur
            build(godot)


class Handler(http.server.SimpleHTTPRequestHandler):
    def __init__(self, *a: object, **kw: object) -> None:
        super().__init__(*a, directory=str(OUT_DIR), **kw)  # type: ignore[arg-type]

    def log_message(self, *_: object) -> None:  # keep console quiet
        pass

    def end_headers(self) -> None:
        self.send_header("Cache-Control", "no-store")
        super().end_headers()

    def do_GET(self) -> None:
        if self.path == "/__events":
            return self._events()
        if self.path in ("/", "/index.html"):
            index = OUT_DIR / "index.html"
            html = index.read_text("utf-8") if index.exists() else WAITING_PAGE
            if CLIENT_JS not in html:
                html = html.replace("</body>", CLIENT_JS + "</body>")
            body = html.encode()
            self.send_response(200)
            self.send_header("Content-Type", "text/html; charset=utf-8")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)
            return None
        return super().do_GET()

    def _events(self) -> None:
        self.send_response(200)
        self.send_header("Content-Type", "text/event-stream")
        self.end_headers()
        q = HUB.subscribe()
        try:
            while True:
                try:
                    event, data = q.get(timeout=15)
                except queue.Empty:
                    self.wfile.write(b": ping\n\n")
                else:
                    payload = "".join(f"data: {ln}\n" for ln in (data or " ").splitlines())
                    self.wfile.write(f"event: {event}\n{payload}\n".encode())
                self.wfile.flush()
        except (BrokenPipeError, ConnectionResetError):
            pass
        finally:
            HUB.unsubscribe(q)


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--port", type=int, default=8000)
    ap.add_argument("--godot", default=os.environ.get("GODOT", "godot"))
    args = ap.parse_args()
    threading.Thread(target=watch_loop, args=(args.godot,), daemon=True).start()
    srv = http.server.ThreadingHTTPServer(("127.0.0.1", args.port), Handler)
    print(f"[dev] serving http://localhost:{args.port}", flush=True)
    srv.serve_forever()


if __name__ == "__main__":
    main()
