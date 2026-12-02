"""Train an 8→16→3 binary network on deterministic synthetic sensor labels."""

import argparse
import json
import math
from pathlib import Path
import random

from compile_model import evaluate, pack, unpack

INPUTS, HIDDEN, OUTPUTS = 8, 16, 3
LABELS = ["overheat", "vibration", "supply_fault"]
SEED = 425
RESTARTS = 16
STEPS = 100_000


def sensor_labels(value):
    """Eight synthetic flags in bit order, with three independent fault rules."""
    ambient, motor, bearing, exhaust, vib_a, vib_b, load, sag = unpack(value, INPUTS)
    return (
        int((ambient and motor) or (bearing and exhaust)),
        int((vib_a != vib_b) and (load or motor)),
        int((load and sag) or (exhaust and not vib_a and bearing)),
    )


def dataset():
    values = list(range(1 << INPUTS))
    random.Random(SEED).shuffle(values)
    train = sorted(values[:192])
    held_out = sorted(values[192:])
    return train, held_out


def feature_table(values):
    """Pack every possible hidden neuron's predictions along the sample axis."""
    table = []
    for weights in range(1 << INPUTS):
        matches = [INPUTS - bin(value ^ weights).count("1") for value in values]
        table.append([
            pack([int(count >= cutoff) for count in matches])
            for cutoff in range(1, INPUTS + 1)
        ])
    return table


def predict_column(features, weights, cutoff, sample_mask):
    """Count matches using one Python integer per count bit across all samples."""
    planes = [0] * HIDDEN.bit_length()
    for bit, feature in enumerate(features):
        carry = feature if weights & (1 << bit) else feature ^ sample_mask
        plane = 0
        while carry:
            planes[plane], carry = planes[plane] ^ carry, planes[plane] & carry
            plane += 1
    reach = sample_mask
    for bit, plane in enumerate(planes):
        reach = (reach & plane) if cutoff & (1 << bit) else (reach | plane)
    return reach


def mutate(rng, row, width):
    weights, cutoff = row
    if rng.random() < 0.8:
        return weights ^ (1 << rng.randrange(width)), cutoff
    return weights, rng.randrange(1, width + 1)


def train(values):
    rng = random.Random(SEED)
    table = feature_table(values)
    targets = [pack(column) for column in zip(*(sensor_labels(value) for value in values))]
    sample_mask = (1 << len(values)) - 1
    best_loss = len(values) * OUTPUTS + 1

    def feature(row):
        weights, cutoff = row
        return table[weights][cutoff - 1]

    def error(features, row, label):
        return bin(predict_column(features, *row, sample_mask) ^ targets[label]).count("1")

    for _ in range(RESTARTS):
        hidden = [(rng.randrange(1 << INPUTS), 4) for _ in range(HIDDEN)]
        outputs = [(rng.randrange(1 << HIDDEN), 8) for _ in range(OUTPUTS)]
        features = [feature(row) for row in hidden]
        losses = [error(features, row, label) for label, row in enumerate(outputs)]

        # Random moves search both layers. Cooling lets the search cross plateaus
        # early and settle on low training loss near the end of each restart.
        for step in range(STEPS):
            temperature = 3.0 * (0.05 ** (step / STEPS))
            if rng.randrange(2):
                label = rng.randrange(OUTPUTS)
                candidate = mutate(rng, outputs[label], HIDDEN)
                loss = error(features, candidate, label)
                delta = loss - losses[label]
                if delta <= 0 or rng.random() < math.exp(-delta / temperature):
                    losses[label], outputs[label] = loss, candidate
            else:
                index = rng.randrange(HIDDEN)
                candidate = mutate(rng, hidden[index], INPUTS)
                features[index] = feature(candidate)
                trial = [error(features, row, label) for label, row in enumerate(outputs)]
                delta = sum(trial) - sum(losses)
                if delta <= 0 or rng.random() < math.exp(-delta / temperature):
                    losses, hidden[index] = trial, candidate
                else:
                    features[index] = feature(hidden[index])

            if sum(losses) < best_loss:
                best_loss, best_rows = sum(losses), (hidden[:], outputs[:])
                if best_loss == 0:
                    return best_rows

    return best_rows


def export_layer(rows, width):
    return {
        "weights": [[2 * bit - 1 for bit in unpack(weights, width)] for weights, _ in rows],
        "thresholds": [2 * cutoff - width for _, cutoff in rows],
    }


def score(model, values):
    exact = 0
    correct = [0] * OUTPUTS
    for value in values:
        predicted = evaluate(model, unpack(value, INPUTS))
        expected = sensor_labels(value)
        exact += tuple(predicted) == expected
        for bit, (pred, exp) in enumerate(zip(predicted, expected)):
            correct[bit] += pred == exp
    return exact, correct


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out", type=Path, default=Path("models/sensors.json"))
    args = parser.parse_args()
    training, held_out = dataset()
    hidden, outputs = train(training)
    model = {
        "inputs": INPUTS,
        "output_semantics": "multi-label",
        "output_labels": LABELS,
        "layers": [export_layer(hidden, INPUTS), export_layer(outputs, HIDDEN)],
    }
    args.out.parent.mkdir(parents=True, exist_ok=True)
    args.out.write_text(json.dumps(model, indent=2) + "\n", encoding="utf-8")
    for name, values in [("train", training), ("held out", held_out),
                         ("all", range(1 << INPUTS))]:
        exact, labels = score(model, values)
        print(f"{name}: exact masks {exact}/{len(values)}, per-label {labels}")


if __name__ == "__main__":
    main()
