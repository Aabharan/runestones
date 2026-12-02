"""Generate reference responses and the stored-weight benchmark ROM."""

import argparse
import json
from pathlib import Path

from compile_model import cutoff_for, evaluate, pack, unpack, validate


def read_sensor(path):
    model = json.loads(path.read_text(encoding="utf-8"))
    validate(model)
    if (model["inputs"] != 8 or
            [len(layer["weights"]) for layer in model["layers"]] != [16, 3]):
        raise ValueError("the FPGA target requires an 8→16→3 network")
    if model.get("output_semantics") != "multi-label":
        raise ValueError("the FPGA target requires multi-label output semantics")
    return model


def reference(model, value):
    return pack(evaluate(model, unpack(value, model["inputs"])))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("model", type=Path)
    parser.add_argument("out", type=Path)
    args = parser.parse_args()
    model = read_sensor(args.model)
    args.out.mkdir(parents=True, exist_ok=True)
    truth = [reference(model, value) for value in range(256)]
    (args.out / "reference.hex").write_text("".join(f"{value:x}\n" for value in truth),
                                            encoding="ascii")
    words = []
    for layer in model["layers"]:
        for row, threshold in zip(layer["weights"], layer["thresholds"]):
            width = len(row)
            cutoff = max(0, min(width + 1, cutoff_for(threshold, width)))
            signs = pack([int(weight == 1) for weight in row])
            words.append((cutoff << 16) | signs)
    (args.out / "weights.hex").write_text("".join(f"{value:06x}\n" for value in words),
                                          encoding="ascii")


if __name__ == "__main__":
    main()
