# Runestones MPU benchmarks

Measured on Apple Silicon on 2 December 2026 with Python 3.11.6 and the OSS CAD
Suite release dated 2026-11-26. Icarus Verilog reported
`14.0 s20260301-1293-g24acba16b-dirty`, Yosys `0.71+128 (8759daead)`, and
nextpnr-himbaechel `0.11.1-127-gc54af70b`. Both designs target
`GW1NR-LV9QN88PC6/I5`, using the `GW1N-9C` database and identical constraints.
[OSS CAD Suite release](https://github.com/YosysHQ/oss-cad-suite-build/releases/tag/2026-11-26)

## Correctness

| Check | Result |
| --- | --- |
| Python compiler unit tests | 4 passed |
| XOR exhaustive RTL simulation | 4/4 inputs |
| XOR generic Yosys synthesis | 1 XOR cell, 0 registers and 0 memory |
| Retrained sensor export | Byte-for-byte match |
| Sensor compiled RTL vs. Python reference | 256/256 inputs |
| Hardwired and stored inference vs. Python reference | 256/256 inputs each |
| Board UART protocol and LEDs, RTL | 256/256 inputs each, including separate framing and reset checks |
| Hardwired board UART and LEDs, mapped netlist | 256/256 inputs, zero-delay Gowin cell simulation |

At the training split used for the checked-in model, exact three-bit masks
matched the synthetic ground truth for 143/192 training samples (74.5%) and
36/64 held-out samples (56.3%). Held-out per-label counts were 60/64 for
overheat, 47/64 for vibration, and 52/64 for supply fault. Across all input
vectors, 179/256 masks matched the synthetic rules. Hardware agreement and
model accuracy use different reference targets. The mapped test uses a build-local
Gowin ALU simulation model with the same truth table evaluated through a
continuous assignment, which avoids unknown carry values at initialization
with the pinned Icarus build.

## FPGA utilization and timing

Both designs include the same UART, pinout, reset logic, and LEDs. The table
uses nextpnr's routed resource classes. The device reports 8,640 LUT4 sites,
6,480 DFF sites, and 26 BSRAM blocks. LUT4s, carry-chain ALUs, and wide-LUT
muxes are listed separately because those resources share underlying fabric.

| Metric | Hardwired | Stored weights |
| --- | ---: | ---: |
| LUT4-class sites used | 225 | 310 |
| Carry-chain ALU sites | 276 | 74 |
| Wide-LUT muxes (5 / 6 / 7 / 8 inputs) | 38 / 14 / 6 / 1 | 78 / 35 / 12 / 5 |
| DFFs | 72 | 100 |
| BSRAM blocks | 0 | 1 |
| Distributed RAM blocks / DSPs | 0 / 0 | 0 / 0 |
| Maximum clock estimate, seed 1 | 41.78 MHz | 45.17 MHz |
| Maximum clock estimates, seeds 2 / 3 | 42.38 / 40.46 MHz | 44.71 / 43.63 MHz |
| Critical path delay, seed 1 | 23.94 ns | 22.14 ns |
| 27 MHz timing constraint | Pass on all three seeds | Pass on all three seeds |
| Core latency, accepted input to valid output | 1 cycle, 37.0 ns at 27 MHz | 20 cycles, 740.7 ns at 27 MHz |
| Core initiation interval | 1 cycle | 21 cycles |
| Calculated core throughput at 27 MHz | 27.0 million inputs/s | 1.29 million inputs/s |
| Board clock, power, and USB throughput | Awaiting bench measurement | Awaiting bench measurement |

Seed 1 is the default in the Makefile. `make fpga-benchmark PNR_SEED=2` and
the equivalent invocation for seed 3 reproduce the timing sensitivity check.
The generated `report.json`, `pnr.log`, `synth.log`, and `tangnano9k.fs`
are under `build/sensor/{hardwired,stored}/`.

The hardwired datapath evaluates all 19 neurons in parallel within their
respective layers. The baseline uses a synchronous read-only table of 19
21-bit words, one row per neuron. Each word stores packed weight signs and a
match-count cutoff. It reuses one XNOR/popcount/comparator datapath and stores
hidden activations between layers. This comparison combines two design
choices, weight storage and datapath parallelism. At 27 MHz the measured
cycle counts translate to 21× higher core throughput for the hardwired version.
The UART dominates host transfers in both variants. A one-byte request and
one-byte response each require ten UART bit periods, or about 174 µs in total
assuming ideal scheduling and no overlap. USB and host software add overhead.

## Power and bench validation

The host USB scan found no FPGA programmer. Programming, LED behavior, board
frequency, end-to-end throughput, and power measurements remain pending.

For the bench run, load each image into SRAM in turn and check all 256 replies
using the onboard USB-UART. Run both at 27 MHz and 115200 baud. Record the
5 V input voltage and current upstream of the board using an inline meter or
instrumented supply. Compare the idle board with the active board running
repeated sweeps of the same inputs, with peripherals and power settings held
constant. Report mean and variation across repeated runs. Multiply average
voltage by average current for approximate system power, and divide idle-
subtracted active power by measured requests/s for system energy per request.
The USB bridge, regulators, and LEDs contribute to those measurements. For
core energy, use a sustained clocked stimulus with LEDs held constant and
measure the FPGA core rail separately.

## ASIC and discrete logic

The registered hardwired inference core, excluding the UART and LEDs, mapped
to **286 Sky130 HD cells**, including 13 flip-flops. Yosys and ABC reported
**2,097.01 µm²** of summed cell area at the typical 1.8 V, 25 °C library
corner. This is a synthesis estimate before floorplanning, routing, clock
tree, and physical-only cells. ASIC frequency and final die area remain
unmeasured. The area measures active logic, independent of stored model size.
[SkyWater standard-cell documentation](https://skywater-pdk.readthedocs.io/en/main/contents/libraries/foundry-provided.html)

To reproduce the area run using the pinned OpenROAD-flow-scripts Liberty blob:

```sh
mkdir -p build/asic
gh api repos/The-OpenROAD-Project/OpenROAD-flow-scripts/git/blobs/5773657fe730d984ac06726d0addfdad80395b9b \
  -H 'Accept: application/vnd.github.raw+json' > build/asic/sky130hd.lib
make asic-estimate
```

The netlist and log appear under `build/asic/`. Tiny Tapeout's I/O interface
can carry the eight inputs and three outputs, with clock and reset supplied by
the harness. Confirming tile fit requires a shuttle-specific floorplan and
successful placement, routing, post-route timing, and sign-off checks. A
discrete-logic PCB is practical to evaluate first on the one-gate XOR result.
Implementing the full classifier in discrete logic would require active gates,
registers, and interconnect. The measured ASIC cell count provides a starting
point for estimating that board's complexity.
[Tiny Tapeout HDL templates](https://tinytapeout.com/hdl/) ·
[Tiny Tapeout ASIC flow](https://tinytapeout.com/making_asics/)
