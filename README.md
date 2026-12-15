# Demo AI Prediction Model Space

**Spacecraft telemetry anomaly detection on NASA SMAP & MSL.** This is the app for the notebook
`Ml2_final.ipynb`: the same four models, the same data and the same evaluation, behind a FastAPI
backend and a Flutter dashboard.

```
SMAP / MSL telemetry ──► 4 models predict the next value ──► error = anomaly score ──► FastAPI ──► Flutter app
                         (tree, forest, sklearn NN, NumPy NN)    (threshold picked on validation channels)
```

## How it works

1. **Data**: all 81 SMAP and MSL channels, each padded to 55 columns and joined. The first 80 % of the
   training data trains the models, the last 20 % validates them. Everything is min-max scaled.
2. **Windows**: each window is the 250 telemetry values (column 0) before a time step; the target is
   the value at that step. Train and test windows start every 10 steps.
3. **Models**: each one predicts the next value.
   * Decision tree (`max_depth=8, min_samples_leaf=20`)
   * Random forest (100 trees, `max_depth=12, min_samples_leaf=5, max_features=0.3`)
   * scikit-learn neural network (64 → 32, ReLU, Adam)
   * NumPy neural network written from scratch (250 → 32 ReLU → 1, backpropagation, gradient descent)
4. **Anomaly score**: the absolute prediction error, smoothed over 5 windows and divided by the
   channel's median error, so one threshold fits every channel.
5. **Threshold**: the channels are split in half at random. The threshold with the best F1 is picked
   on the 40 validation channels and used unchanged on the 41 test channels.

## Results (test channels)

28,425 test windows; 14.7 % of them fall inside a labeled anomaly. 51 labeled anomaly ranges.

| Model | Threshold | Accuracy | Precision | Recall | F1 | Ranges found |
|---|---|---|---|---|---|---|
| Decision tree | 1.084 | 0.530 | 0.187 | 0.660 | 0.292 | 47 / 51 |
| Random forest | 1.440 | 0.653 | 0.229 | 0.574 | 0.327 | 49 / 51 |
| Neural network (sklearn) | 1.660 | 0.768 | 0.295 | 0.418 | 0.346 | 47 / 51 |
| **Neural network (NumPy)** | 1.419 | 0.761 | **0.338** | 0.656 | **0.447** | 47 / 51 |
| Always "normal" (baseline) | – | 0.853 | 0.000 | 0.000 | 0.000 | 0 / 51 |

The baseline shows why accuracy alone misleads: saying "normal" every time scores 85 % and finds nothing.
A range counts as found if at least one window inside it is flagged.

These come from `scripts/train_models.py` on the full dataset. The decision tree, random forest and
scikit-learn network match the notebook exactly. The notebook did not seed the NumPy network, so its
score changes from run to run (the notebook's run: precision 0.392, recall 0.630, F1 0.483, 44 / 51
ranges); the script seeds it (seed 0) so reruns give the same numbers.

## Run it

```bash
python3 -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt

python scripts/download_data.py          # NASA SMAP/MSL from Kaggle (~86 MB) -> data/raw/smap_msl
python scripts/train_models.py           # the notebook's models -> results/summary.json, results/channels/
# or point it at the folder your notebook used (labeled_anomalies.csv + archive/):
python scripts/train_models.py --data "path/to/notebook folder"

cd app && flutter build web && cd ..     # optional: the API serves the web app at /
uvicorn spacecraft_ai.api.app:app --app-dir src --port 8000
open http://localhost:8000
```

To run the app natively against the same API:

```bash
cd app && flutter run -d macos --dart-define=API_BASE=http://localhost:8000
```

On the Android emulator use `http://10.0.2.2:8000`. Tests: `PYTHONPATH=src pytest tests/` (API) and
`cd app && flutter test`.

## App

* **Explain**: the project step by step for a first-time viewer. The SMAP satellite and the Curiosity rover
  in 3D (rendered in Blender, drag to turn), an animation of a model reading the last 250 values, guessing
  the next one and raising an alarm on real telemetry (D-7, M-2), diagrams of the four models, and how
  many labeled anomalies each one found or missed.
* **Overview**: the comparison table, precision / recall / F1 for each model, and the four confusion
  matrices, as in the notebook.
* **Telemetry**: pick a channel and a model. You see the telemetry against the model's prediction,
  the labeled anomalies next to the windows the model flagged, and every model's anomaly score
  against its threshold. Test channels are listed first; validation channels are marked, because
  they helped pick the threshold.

## API

| Endpoint | Returns |
|---|---|
| `GET /api/health` | status, model names, whether per-channel results exist |
| `GET /api/summary` | the comparison table for all models and the baseline |
| `GET /api/telemetry/channels` | every channel: spacecraft, test / validation, ranges found per model |
| `GET /api/telemetry/channels/{id}` | one channel: telemetry, each model's prediction, score and threshold |

Interactive docs: `http://localhost:8000/docs`.

## Project layout

```
src/spacecraft_ai/
  notebook.py       # the notebook as functions: data, windows, 4 models, labels, evaluation
  api/app.py        # FastAPI endpoints (+ serves the Flutter web build)
scripts/
  download_data.py  # SMAP/MSL dataset from Kaggle
  train_models.py   # runs notebook.py and writes results/
app/                # Flutter dashboard (lib/screens: overview, explain, telemetry)
blender/            # build_spacecraft.py: the 3D models and turntable renders (app/assets/spacecraft)
results/            # summary.json and per-channel results
tests/              # API tests
data/               # downloaded data (git-ignored)
```

## Data

**SMAP / MSL telemetry**: [Kaggle](https://www.kaggle.com/datasets/patrickfleith/nasa-anomaly-detection-dataset-smap-msl),
originally released by NASA JPL with Hundman et al., *Detecting Spacecraft Anomalies Using LSTMs and
Nonparametric Dynamic Thresholding*, KDD 2018. MSL is the Curiosity rover, SMAP the Soil Moisture Active
Passive satellite. Values are scaled and channel names anonymized; anomalies were labeled by mission experts.
