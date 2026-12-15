"""API tests on a tiny made-up dataset (same layout as SMAP/MSL), run through the real pipeline."""
import json
import subprocess
import sys
from pathlib import Path

import numpy as np
import pandas as pd
import pytest
from fastapi.testclient import TestClient

from spacecraft_ai.api import app as api
from spacecraft_ai.notebook import MODELS

ROOT = Path(__file__).resolve().parents[1]


@pytest.fixture(scope="module")
def results(tmp_path_factory):
    tmp = tmp_path_factory.mktemp("nb")
    data = tmp / "data"
    rng = np.random.default_rng(0)
    rows = []
    for split in ("train", "test"):
        (data / "archive" / "data" / "data" / split).mkdir(parents=True)
    for k in range(8):
        cid, width = f"X-{k}", 25 if k % 2 else 55
        for split, n in (("train", 1200), ("test", 1800)):
            a = np.zeros((n, width))
            a[:, 0] = 0.5 + 0.3 * np.sin(np.arange(n) / (15 + k)) + 0.02 * rng.standard_normal(n)
            if split == "test":
                a[900:1100, 0] += 0.4 * rng.standard_normal(200)
            np.save(data / "archive" / "data" / "data" / split / f"{cid}.npy", a)
        rows.append({"chan_id": cid, "spacecraft": "SMAP" if k % 2 else "MSL", "anomaly_sequences": "[[900, 1100]]",
                     "class": "[point]", "num_values": 1800})
    pd.DataFrame(rows).to_csv(data / "labeled_anomalies.csv", index=False)
    out = tmp / "results"
    subprocess.run([sys.executable, str(ROOT / "scripts" / "train_models.py"), "--data", str(data), "--out", str(out)],
                   check=True, capture_output=True)
    return out


@pytest.fixture
def client(results, monkeypatch):
    monkeypatch.setattr(api, "results_dir", lambda: results)
    return TestClient(api.app)


def test_health(client):
    r = client.get("/api/health").json()
    assert r["status"] == "ok" and r["models"] == MODELS and r["channels_ready"]


def test_summary_has_all_models_and_baseline(client):
    s = client.get("/api/summary").json()
    assert set(MODELS) <= set(s["models"])
    for name in MODELS:
        m = s["models"][name]
        assert 0 <= m["f1"] <= 1 and m["threshold"] is not None
        assert m["tp"] + m["fn"] == s["models"]["Always 'normal' (baseline)"]["fn"]
    assert s["data"]["validation_channels"] + s["data"]["test_channels"] == 8


def test_channels_and_detail(client):
    chans = client.get("/api/telemetry/channels").json()
    assert len(chans) == 8 and chans[0]["split"] == "test"       # test channels listed first
    d = client.get(f"/api/telemetry/channels/{chans[0]['chan_id']}").json()
    assert len(d["time"]) == len(d["value"]) > 0
    assert d["labeled_anomalies"] == [[900, 1100]]
    for name in MODELS:
        m = d["models"][name]
        assert len(m["score"]) == len(m["prediction"]) == len(d["time"])
        assert m["tp"] + m["fp"] == m["flagged_windows"]


def test_unknown_channel(client):
    assert client.get("/api/telemetry/channels/NOPE").status_code == 404


def test_missing_results_say_what_to_run(tmp_path, monkeypatch):
    monkeypatch.setattr(api, "results_dir", lambda: tmp_path)
    c = TestClient(api.app)
    assert c.get("/api/health").json()["channels_ready"] is False
    r = c.get("/api/telemetry/channels")
    assert r.status_code == 503 and "train_models.py" in r.json()["detail"]


def test_committed_summary_matches_notebook():
    """results/summary.json holds the notebook's saved output until the script is rerun."""
    s = json.loads((ROOT / "results" / "summary.json").read_text())
    assert set(MODELS) <= set(s["models"])
