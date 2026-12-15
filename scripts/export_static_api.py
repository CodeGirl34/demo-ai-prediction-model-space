"""Save the API's answers as JSON files, for a web build made with --dart-define=STATIC_DATA=true.

    python scripts/export_static_api.py app/build/web

Writes <out>/api/health.json, summary.json, telemetry/channels.json and telemetry/channels/<id>.json,
so the web app can be hosted as plain files, with no server.
"""
import json
import sys
from pathlib import Path

from fastapi.testclient import TestClient

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "src"))
from spacecraft_ai.api.app import app  # noqa: E402

if __name__ == "__main__":
    out = Path(sys.argv[1] if len(sys.argv) > 1 else ROOT / "app" / "build" / "web") / "api"
    c = TestClient(app)

    def save(path: str):
        r = c.get(path)
        r.raise_for_status()
        f = out / f"{path.removeprefix('/api/')}.json"
        f.parent.mkdir(parents=True, exist_ok=True)
        f.write_text(json.dumps(r.json(), separators=(",", ":")))
        return r.json()

    save("/api/health")
    save("/api/summary")
    for ch in save("/api/telemetry/channels"):
        save(f"/api/telemetry/channels/{ch['chan_id']}")
    print(f"Saved to {out}")
