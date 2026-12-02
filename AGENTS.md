# Runestones

Build an open-source model-to-hardware compiler: trained model weights become fixed digital logic, rather than a runtime weight array fetched by a processor. Inspired by model-specific processing units. Begin with tiny binary neural networks, then scale only after measured synthesis results.

## First Codex task
1. Inspect the starter compiler and run `python -m unittest discover -s tests -v` and `python compile_model.py models/xor.json --out rtl`.
2. Install or locate Icarus Verilog and Yosys; run `make sim` and `make synth`. Fix errors and record actual results. Do not claim synthesis, area or clock rates until measured.
3. Add a reproducible training/export pipeline for an 8-input, 16-hidden-neuron, 3-output binary classifier (synthetic sensor data is fine). Compare the hardware against the exported reference model exhaustively for all 256 binary inputs. Define output semantics (multi-label vs argmax) explicitly.
4. Add a Tang Nano 9K target with board-specific constraints from official documentation, a clocked input/output wrapper, and a reproducible open-source synthesis/place-and-route flow where supported. Verify tool support and device/package before choosing pin assignments. Do not buy hardware or register domains without explicit approval.
5. Produce a report of LUTs, registers, RAM, estimated/achieved clock, latency, throughput and power methodology. Distinguish tool estimates from board measurements. Compare the hardwired implementation with a stored-weight baseline when practical.

## Design requirements
- Python 3 standard library for the initial compiler; optional PyTorch training later.
- Emit synthesizable Verilog with compile-time fixed binary weights and thresholds. No runtime weight ROM, CPU, or external RAM for the first design.
- Use binary activations: bit 0 means -1, bit 1 means +1. A neuron outputs 1 iff the signed dot product is >= its integer threshold. Avoid implicit signedness and arithmetic overflow.
- Generate deterministic RTL and a self-checking exhaustive testbench for small models. Validate shape and types. Keep generated RTL inspectable.
- Start with FPGA, then evaluate custom PCB (discrete logic) and Tiny Tapeout ASIC. Do not assume copper traces alone can compute. Keep silicon area/scale estimates separate from memory capacity.
- Use project name Runestones; domain not confirmed or purchased. Do not assume rhinestone.dev belongs to this project.
