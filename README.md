<img align="right" width="144" alt="Arcane Moonstone, the Runestones logo" src="brand/runestones.png">

# Runestones

Runestones compiles small binary neural networks to hardware. Training exports
weights and thresholds to JSON. The compiler emits synthesizable Verilog with
weights encoded as wire polarity and constant thresholds. An FPGA bitstream
configures the resulting circuit, which evaluates inputs without runtime weight
reads. The longer-term target is a routable standard-cell ASIC.

The first FPGA target runs an 8-input, 16-hidden-neuron, 3-output binary
classifier on a Sipeed Tang Nano 9K. Its USB serial interface accepts an input
byte and returns a three-bit fault mask. The three onboard LEDs mirror the
latest result. See the [benchmark report](docs/benchmarks.md) and
[board instructions](docs/tangnano9k.md).

## Build and test

The compiler and training script use Python 3.8+ and the standard library.
Simulation and FPGA builds use the
[OSS CAD Suite release dated 2026-11-26](https://github.com/YosysHQ/oss-cad-suite-build/releases/tag/2026-11-26).
Extract the release for your platform and source its `environment` script.
The measured configuration used the Apple Silicon release.

```sh
make test sim synth
make verify-model
make sim-sensor sim-board
make fpga-benchmark sim-mapped
```

- `make sim` and `make synth` run the original hand-authored XOR example.
- `make train` regenerates `models/sensors.json`. `make verify-model` retrains
  into `build/` and checks that the export matches byte for byte.
- `make sim-sensor` checks the compiled model and both inference engines for
  all 256 inputs. `make sim-board` adds UART framing, LEDs, and reset checks.
- `make fpga` produces the hardwired bitstream under
  `build/sensor/hardwired/`. `make fpga-benchmark` also builds the separate
  stored-weight comparison under `build/sensor/stored/`.
- `make sim-mapped` repeats the hardwired board checks on the Gowin-mapped
  netlist using zero-delay device cell models.

## Model format

```sh
python3 compile_model.py models/sensors.json --out build/example
```

A model contains `inputs` and a list of `layers`. Each layer has `weights`
(one row per neuron, each entry exactly `-1` or `1`) and `thresholds` (one
signed integer per row). Input and activation bits encode 0 as −1 and 1 as +1.
Bit index 0 is the least-significant bit. Each neuron emits 1 when its signed
dot product is at least its threshold. For fan-in `n` and `m` matching signs,
the dot product is `2*m-n`. The generated circuit counts matches and compares
against the equivalent constant cutoff. The compiler emits an exhaustive
self-checking testbench for networks with up to 12 input bits.

The sensor model is **multi-label**. Bits 0, 1, and 2 mean overheat, vibration,
and supply fault respectively. Flags may co-occur or all be clear. Training
searches the binary weights and integer cutoffs of both layers using 192
synthetic inputs with three independently defined fault rules. The remaining
64 inputs are held out for scoring. The HDL tests compare the exported model's
responses over all 256 inputs.

[MIT license](LICENSE).
