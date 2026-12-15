"""Run the notebook's four models and save the results the app shows.

    python scripts/train_models.py                       # data in data/raw/smap_msl (scripts/download_data.py)
    python scripts/train_models.py --data "path/to/notebook folder"   # folder with labeled_anomalies.csv + archive/

Writes results/summary.json and results/channels/<chan_id>.json.
"""
import argparse
import json
import sys
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "src"))
from spacecraft_ai.notebook import run  # noqa: E402


def clean(o):
    """Make numpy values JSON-safe and round floats so the files stay small."""
    if isinstance(o, dict):
        return {str(k): clean(v) for k, v in o.items()}
    if isinstance(o, (list, tuple)):
        return [clean(v) for v in o]
    if isinstance(o, np.ndarray):
        return clean(o.tolist())
    if isinstance(o, (np.integer,)):
        return int(o)
    if isinstance(o, (float, np.floating)):
        return round(float(o), 5) if np.isfinite(o) else None
    return o


if __name__ == "__main__":
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--data", type=Path, default=ROOT / "data" / "raw" / "smap_msl")
    ap.add_argument("--out", type=Path, default=ROOT / "results")
    a = ap.parse_args()

    r = run(a.data)
    (a.out / "channels").mkdir(parents=True, exist_ok=True)
    (a.out / "summary.json").write_text(json.dumps(clean(r["summary"]), indent=1))
    (a.out / "channels" / "index.json").write_text(json.dumps(clean(r["channels"])))
    for chan_id, d in r["channel_data"].items():
        (a.out / "channels" / f"{chan_id}.json").write_text(json.dumps(clean(d)))

    print()
    print(f"{'model':28} {'threshold':>9} {'precision':>9} {'recall':>7} {'f1':>6}  ranges found")
    for name, m in r["summary"]["models"].items():
        th = "" if m["threshold"] is None else f"{m['threshold']:.3f}"
        print(f"{name:28} {th:>9} {m['precision']:9.3f} {m['recall']:7.3f} {m['f1']:6.3f}  "
              f"{m['ranges_found']} / {m['ranges_total']}")
    print(f"\nSaved to {a.out}")
