"""FastAPI app for the notebook's four anomaly-detection models.

    uvicorn spacecraft_ai.api.app:app --app-dir src --port 8000

Interactive docs at /docs. If the Flutter web build exists (app/build/web), it is served at /.
The results come from scripts/train_models.py (results/summary.json, results/channels/).
"""
import json
from functools import lru_cache
from pathlib import Path

from fastapi import FastAPI, HTTPException
from fastapi.middleware.cors import CORSMiddleware
from fastapi.staticfiles import StaticFiles

from ..notebook import MODELS

ROOT = Path(__file__).resolve().parents[3]
RESULTS = ROOT / "results"
MAX_POINTS = 1500

app = FastAPI(title="Spacecraft AI", version="0.2.0",
              description="Spacecraft telemetry anomaly detection on NASA SMAP & MSL: decision tree, random forest, "
                          "scikit-learn neural network and NumPy neural network.")
app.add_middleware(CORSMiddleware, allow_origins=["*"], allow_methods=["*"], allow_headers=["*"])


def results_dir() -> Path:
    return RESULTS


@lru_cache(maxsize=4)
def _read(path: Path, mtime: float):
    return json.loads(path.read_text())


def _load(rel: str, missing: str):
    path = results_dir() / rel
    if not path.exists():
        raise HTTPException(503, missing)
    return _read(path, path.stat().st_mtime)


NOT_TRAINED = "No per-channel results yet: run scripts/train_models.py"


@app.get("/api/health")
def health():
    return {"status": "ok", "models": MODELS,
            "channels_ready": (results_dir() / "channels" / "index.json").exists()}


@app.get("/api/summary")
def summary():
    return _load("summary.json", "results/summary.json missing: run scripts/train_models.py")


@app.get("/api/telemetry/channels")
def telemetry_channels():
    return _load("channels/index.json", NOT_TRAINED)


@app.get("/api/telemetry/channels/{chan_id}")
def telemetry_channel(chan_id: str):
    index = _load("channels/index.json", NOT_TRAINED)
    if chan_id not in {c["chan_id"] for c in index}:
        raise HTTPException(404, f"unknown channel {chan_id}")
    d = _load(f"channels/{chan_id}.json", NOT_TRAINED)
    n = len(d["time"])
    step = max(1, -(-n // MAX_POINTS))          # thin long channels for the charts
    thin = slice(None, None, step)
    return {**{k: d[k] for k in ("chan_id", "spacecraft", "split", "labeled_anomalies")},
            "step": step, "time": d["time"][thin], "value": d["value"][thin],
            "models": {name: {"prediction": m["prediction"][thin], "score": m["score"][thin],
                              **{k: m[k] for k in ("threshold", "ranges_found", "flagged_windows", "tp", "fp", "fn")}}
                       for name, m in d["models"].items()}}


WEB = ROOT / "app" / "build" / "web"
if WEB.exists():
    app.mount("/", StaticFiles(directory=WEB, html=True), name="web")
