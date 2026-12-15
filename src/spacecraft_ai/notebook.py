"""The notebook (Ml2_final.ipynb) as plain functions.

Spacecraft telemetry anomaly detection on NASA SMAP & MSL with four models: a decision tree,
a random forest, a scikit-learn neural network and a NumPy neural network written from scratch.
Each model predicts the next telemetry value (column 0) from the 250 values before it, and a
big prediction error is the anomaly score.

The steps, settings and random seeds are the notebook's. The one addition is a fixed seed for
the NumPy network (the notebook left it unseeded), so a rerun gives the same numbers.
"""
import ast
from pathlib import Path

import numpy as np
import pandas as pd
from sklearn.ensemble import RandomForestRegressor
from sklearn.metrics import accuracy_score, confusion_matrix, f1_score, mean_squared_error, precision_score, recall_score
from sklearn.neural_network import MLPRegressor
from sklearn.preprocessing import MinMaxScaler
from sklearn.tree import DecisionTreeRegressor

WINDOW = 250          # rows of history per window
STRIDE = 10           # train and test windows start every 10 rows
WIDTH = 55            # every channel is padded to 55 columns
MODELS = ["Decision tree", "Random forest", "Neural network (sklearn)", "Neural network (NumPy)"]
BASELINE = "Always 'normal' (baseline)"


# ----------------------------------------------------------------------------- data
def find_data(root: Path) -> tuple[Path, Path]:
    """Return (labeled_anomalies.csv, folder holding train/ and test/).

    Accepts the notebook layout (labeled_anomalies.csv + archive/data/data/) and the
    Kaggle download layout (data/raw/smap_msl/ with data/data/ inside).
    """
    for base in (root, root / "archive"):
        for cand in (base / "data" / "data", base / "data", base):
            if (cand / "train").is_dir() and (cand / "test").is_dir():
                for csv in (root / "labeled_anomalies.csv", base / "labeled_anomalies.csv"):
                    if csv.exists():
                        return csv, cand
    raise FileNotFoundError(
        f"Could not find labeled_anomalies.csv and train/ + test/ under {root}. "
        "Run scripts/download_data.py, or pass --data pointing at the folder your notebook used.")


def load(root: Path):
    csv, folder = find_data(root)
    dataset = pd.read_csv(csv)
    all_train, all_test = [], []
    for channel in dataset.chan_id:
        train_data = np.load(folder / "train" / f"{channel}.npy")
        test_data = np.load(folder / "test" / f"{channel}.npy")
        # make every channel 55 columns wide (fill the missing ones with 0)
        all_train.append(np.pad(train_data, ((0, 0), (0, WIDTH - train_data.shape[1]))))
        all_test.append(np.pad(test_data, ((0, 0), (0, WIDTH - test_data.shape[1]))))
    return dataset, all_train, all_test, np.concatenate(all_train), np.concatenate(all_test)


def windows(arr, stride):
    x, y = [], []
    for i in range(WINDOW, len(arr), stride):
        x.append(arr[i - WINDOW:i, 0])
        y.append(arr[i, 0])
    return np.array(x), np.array(y)


# ----------------------------------------------------------------------------- models
def numpy_nn(x_train, y_train, seed=0):
    """250 inputs -> 32 hidden neurons (ReLU) -> 1 output, backpropagation + gradient descent."""
    np.random.seed(seed)
    hidden_weights = np.random.randn(250, 32) * 0.1
    hidden_bias = np.zeros(32)
    output_weights = np.random.randn(32, 1) * 0.1
    output_bias = np.zeros(1)
    learning_rate = 0.05
    for epoch in range(30):
        order = np.random.permutation(len(x_train))
        for start in range(0, len(order), 256):
            batch_x = x_train[order[start:start + 256]]
            batch_y = y_train[order[start:start + 256]]
            # forward
            hidden_input = batch_x.dot(hidden_weights) + hidden_bias
            hidden_output = np.maximum(0, hidden_input)
            prediction = (hidden_output.dot(output_weights) + output_bias).ravel()
            # backward
            error_gradient = (2 * (prediction - batch_y) / len(batch_y)).reshape(-1, 1)
            output_weights_grad = hidden_output.T.dot(error_gradient)
            output_bias_grad = error_gradient.sum(axis=0)
            hidden_grad = error_gradient.dot(output_weights.T) * (hidden_input > 0)
            hidden_weights_grad = batch_x.T.dot(hidden_grad)
            hidden_bias_grad = hidden_grad.sum(axis=0)
            # update the weights
            output_weights -= learning_rate * output_weights_grad
            output_bias -= learning_rate * output_bias_grad
            hidden_weights -= learning_rate * hidden_weights_grad
            hidden_bias -= learning_rate * hidden_bias_grad

    def predict(x):
        return (np.maximum(0, x.dot(hidden_weights) + hidden_bias).dot(output_weights) + output_bias).ravel()
    return predict


def train_models(x_train, y_train, x_val, y_val, x_test, y_test, log=print):
    """Fit the four models. Returns {name: test predictions}, {name: train/val MSE}, sklearn loss curve."""
    preds, mse = {}, {}

    def record(name, predict):
        mse[name] = {"train_mse": float(mean_squared_error(y_train, predict(x_train))),
                     "val_mse": float(mean_squared_error(y_val, predict(x_val)))}
        preds[name] = predict(x_test)
        log(f"{name}: train MSE {mse[name]['train_mse']:.6f}, validation MSE {mse[name]['val_mse']:.6f}")

    model = DecisionTreeRegressor(max_depth=8, min_samples_leaf=20, random_state=0).fit(x_train, y_train)
    record("Decision tree", model.predict)

    rf_model = RandomForestRegressor(n_estimators=100, max_depth=12, min_samples_leaf=5, max_features=0.3,
                                     n_jobs=-1, random_state=0).fit(x_train, y_train)
    record("Random forest", rf_model.predict)

    nn_model = MLPRegressor(hidden_layer_sizes=(64, 32), activation="relu", solver="adam", batch_size=512,
                            max_iter=50, early_stopping=True, random_state=42).fit(x_train, y_train)
    record("Neural network (sklearn)", nn_model.predict)

    record("Neural network (NumPy)", numpy_nn(x_train, y_train))
    return preds, mse, [float(v) for v in nn_model.loss_curve_]


# ----------------------------------------------------------------------------- evaluation
def get_scores(y_true, y_pred):
    tn, fp, fn, tp = confusion_matrix(y_true, y_pred, labels=[0, 1]).ravel()
    return dict(accuracy=accuracy_score(y_true, y_pred),
                precision=precision_score(y_true, y_pred, zero_division=0),
                recall=recall_score(y_true, y_pred, zero_division=0),
                f1=f1_score(y_true, y_pred, zero_division=0),
                tp=int(tp), fp=int(fp), fn=int(fn), tn=int(tn))


def best_threshold(score, y):
    ths = np.quantile(score, np.linspace(0.01, 0.999, 200))
    pos = (y == 1).sum()
    best_f1, best_th = -1, ths[0]
    for th in ths:
        pred = score >= th
        tp = (pred & (y == 1)).sum()
        fp = (pred & (y == 0)).sum()
        denom = 2 * tp + fp + (pos - tp)
        f1 = 2 * tp / denom if denom > 0 else 0
        if f1 > best_f1:
            best_f1, best_th = f1, th
    return best_th


def run(root: Path, log=print) -> dict:
    """The whole notebook. Returns everything the API serves."""
    dataset, all_train, all_test, train, test = load(root)
    log(f"train {train.shape}, test {test.shape}")

    n = int(len(train) * 0.8)
    train_part, val_part = train[:n], train[n:]
    scaler = MinMaxScaler()
    train_part = scaler.fit_transform(train_part)
    val_part = np.clip(scaler.transform(val_part), 0, 1)
    test = np.clip(scaler.transform(test), 0, 1)

    x_train, y_train = windows(train_part, STRIDE)
    x_val, y_val = windows(val_part, 1)
    x_test, y_test = windows(test, STRIDE)
    log(f"windows: train {x_train.shape}, validation {x_val.shape}, test {x_test.shape}")

    preds, mse, loss_curve = train_models(x_train, y_train, x_val, y_val, x_test, y_test, log)
    errors = {name: np.abs(y_test - p) for name, p in preds.items()}

    # ---- labeling: every test window gets a channel, a time step and a label
    lengths = [len(a) for a in all_test]
    offsets = np.concatenate([[0], np.cumsum(lengths)[:-1]])
    rows_idx = np.arange(WINDOW, len(test), STRIDE)
    chan_pos = np.searchsorted(offsets, rows_idx, side="right") - 1
    test_chan = dataset.chan_id.values[chan_pos]
    test_time = rows_idx - offsets[chan_pos]
    # a window whose time step is under 250 reaches back into the previous channel: skip it
    inside = test_time >= WINDOW

    ranges = {}
    for _, row in dataset.iterrows():
        ranges.setdefault(row.chan_id, [])
        ranges[row.chan_id] += ast.literal_eval(row.anomaly_sequences)

    y_label = np.zeros(len(test_time), dtype=int)
    for i in range(len(test_time)):
        for start, end in ranges[test_chan[i]]:
            if start <= test_time[i] <= end:
                y_label[i] = 1
                break

    # half of the channels pick the threshold (validation), the other half score it (test)
    np.random.seed(3)
    channels = np.unique(test_chan)
    np.random.shuffle(channels)
    half = len(channels) // 2
    val_ch, test_ch = channels[:half], channels[half:]
    va = np.isin(test_chan, val_ch) & inside
    te = np.isin(test_chan, test_ch) & inside

    # ---- evaluation
    def normalize_error(error_values):
        normalized = np.zeros(len(error_values))
        for channel_name in np.unique(test_chan):
            in_channel = test_chan == channel_name
            channel_errors = error_values[in_channel]
            smoothed = np.convolve(channel_errors, np.ones(5) / 5, mode="same")   # 2 neighbours each side
            normalized[in_channel] = smoothed / (np.median(channel_errors) + 1e-8)  # channel's typical error
        return normalized

    scores_all = {name: normalize_error(errors[name]) for name in MODELS}

    def ranges_found(score, th, chs):
        found, total = 0, 0
        for ch in chs:
            m = (test_chan == ch) & inside
            flagged_t = test_time[m][score[m] >= th]
            for start, end in ranges[ch]:
                total += 1
                if ((flagged_t >= start) & (flagged_t <= end)).any():
                    found += 1
        return found, total

    eval_rows, thresholds = {}, {}
    for name, score in scores_all.items():
        th = best_threshold(score[va], y_label[va])        # chosen on validation channels
        pred = (score[te] >= th).astype(int)                 # used on test channels
        r = get_scores(y_label[te], pred)
        found, total = ranges_found(score, th, test_ch)
        r.update(threshold=float(th), ranges_found=found, ranges_total=total, **mse[name])
        eval_rows[name] = r
        thresholds[name] = float(th)
    base = get_scores(y_label[te], np.zeros(te.sum(), dtype=int))
    base.update(threshold=None, ranges_found=0, ranges_total=total)
    eval_rows[BASELINE] = base

    summary = {
        "source": "scripts/train_models.py",
        "data": {"channels": int(len(channels)), "validation_channels": int(len(val_ch)),
                 "test_channels": int(len(test_ch)), "test_windows": int(te.sum()),
                 "anomaly_share": float(y_label[te].mean()), "train_windows": int(len(x_train))},
        "models": eval_rows,
        "sklearn_loss_curve": loss_curve,
    }

    # ---- one record per channel (for the Telemetry screen)
    channel_out, channel_list = {}, []
    test_set, val_set = set(test_ch), set(val_ch)
    for name_ in channels:
        # the label file lists one channel twice (the same data loaded twice): show its first copy
        first = chan_pos[test_chan == name_].min()
        m = (chan_pos == first) & inside
        t = test_time[m]
        lab = y_label[m]
        chan_ranges = sorted({tuple(r) for r in ranges[name_]})
        per_model = {}
        for model_name in MODELS:
            s = scores_all[model_name][m]
            flag = (s >= thresholds[model_name]).astype(int)
            flagged_t = t[s >= thresholds[model_name]]
            f = sum(((flagged_t >= a) & (flagged_t <= b)).any() for a, b in chan_ranges)
            per_model[model_name] = {
                "prediction": preds[model_name][m], "score": s,
                "threshold": thresholds[model_name], "ranges_found": int(f),
                "flagged_windows": int(flag.sum()), **{k: v for k, v in get_scores(lab, flag).items()
                                                       if k in ("tp", "fp", "fn")}}
        split = "test" if name_ in test_set else ("validation" if name_ in val_set else "none")
        spacecraft = dataset.loc[dataset.chan_id == name_, "spacecraft"].iloc[0]
        channel_out[str(name_)] = {"chan_id": str(name_), "spacecraft": spacecraft, "split": split,
                                   "time": t, "value": y_test[m], "labeled_anomalies": chan_ranges,
                                   "label": lab, "models": per_model}
        channel_list.append({"chan_id": str(name_), "spacecraft": spacecraft, "split": split,
                             "num_labeled_anomalies": len(chan_ranges), "windows": int(m.sum()),
                             "ranges_found": {k: v["ranges_found"] for k, v in per_model.items()}})
    return {"summary": summary, "channels": sorted(channel_list, key=lambda c: (c["split"] != "test", c["chan_id"])),
            "channel_data": channel_out}
