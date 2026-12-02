PYTHON ?= python3
IVERILOG ?= iverilog
VVP ?= vvp
YOSYS ?= yosys
YOSYS_CONFIG ?= yosys-config
NEXTPNR ?= nextpnr-himbaechel
GOWIN_PACK ?= gowin_pack
OPENFPGALOADER ?= openFPGALoader
SENSOR_MODEL ?= models/sensors.json

SENSOR_DIR := build/sensor
BOARD := fpga/tangnano9k
BOARD_RTL := $(BOARD)/top.v $(BOARD)/uart.v
CORE_hardwired := $(BOARD)/inference.v $(SENSOR_DIR)/runestone.v
CORE_stored := bench/stored_inference.v
DEVICE := GW1NR-LV9QN88PC6/I5
FAMILY := GW1N-9C
BOARD_MHZ := 27
PNR_SEED ?= 1
ASIC_LIBERTY ?= build/asic/sky130hd.lib

.PHONY: generate test sim synth train verify-model sensor sim-sensor sim-board sim-mapped fpga fpga-benchmark program check-board asic-estimate

generate:
	$(PYTHON) compile_model.py models/xor.json --out rtl

test:
	$(PYTHON) -m unittest discover -s tests -v

sim: generate
	mkdir -p build
	$(IVERILOG) -g2012 -s tb -o build/xor.sim rtl/runestone.v rtl/tb.v
	$(VVP) build/xor.sim

synth: generate
	mkdir -p build
	$(YOSYS) -Q -l build/xor.synth.log -p 'read_verilog rtl/runestone.v; synth -top runestone; stat'

train:
	$(PYTHON) train_sensor.py

verify-model:
	$(PYTHON) train_sensor.py --out $(SENSOR_DIR)/retrained.json
	cmp models/sensors.json $(SENSOR_DIR)/retrained.json

sensor:
	$(PYTHON) compile_model.py "$(SENSOR_MODEL)" --out $(SENSOR_DIR)
	$(PYTHON) -m bench.export_sensor "$(SENSOR_MODEL)" $(SENSOR_DIR)

sim-sensor: sensor
	$(IVERILOG) -g2012 -s tb -o $(SENSOR_DIR)/model.sim $(SENSOR_DIR)/runestone.v $(SENSOR_DIR)/tb.v
	$(VVP) $(SENSOR_DIR)/model.sim
	$(IVERILOG) -g2012 -s tb_inference -o $(SENSOR_DIR)/hardwired.sim $(CORE_hardwired) bench/tb_inference.v
	$(VVP) $(SENSOR_DIR)/hardwired.sim
	$(IVERILOG) -g2012 -s tb_inference -Ptb_inference.LATENCY=20 -Ptb_inference.INTERVAL=21 -o $(SENSOR_DIR)/stored.sim $(CORE_stored) bench/tb_inference.v
	$(VVP) $(SENSOR_DIR)/stored.sim

sim-board: $(SENSOR_DIR)/hardwired/board.pass $(SENSOR_DIR)/stored/board.pass

$(SENSOR_DIR)/%/board.pass: sensor
	mkdir -p "$(@D)"
	$(IVERILOG) -g2012 -s tb_board -o "$(@D)/board.sim" $(BOARD_RTL) $(CORE_$*) bench/tb_board.v
	$(VVP) "$(@D)/board.sim"
	touch "$@"

fpga: $(SENSOR_DIR)/hardwired/tangnano9k.fs

fpga-benchmark: fpga $(SENSOR_DIR)/stored/tangnano9k.fs

$(SENSOR_DIR)/%/tangnano9k.fs: sensor
	mkdir -p "$(@D)"
	$(YOSYS) -Q -q -l "$(@D)/synth.log" -p 'read_verilog $(BOARD_RTL) $(CORE_$*); synth_gowin -top tangnano9k -nodsp -json $(@D)/synth.json; stat'
	$(NEXTPNR) --json "$(@D)/synth.json" --write "$(@D)/routed.json" --report "$(@D)/report.json" --log "$(@D)/pnr.log" --device '$(DEVICE)' --vopt family=$(FAMILY) --vopt cst=$(BOARD)/tangnano9k.cst --freq $(BOARD_MHZ) --seed $(PNR_SEED)
	$(GOWIN_PACK) -d $(FAMILY) -o "$@" "$(@D)/routed.json"

sim-mapped: fpga
	$(YOSYS) -Q -q -p 'read_json $(SENSOR_DIR)/hardwired/synth.json; write_verilog -noattr $(SENSOR_DIR)/hardwired/mapped.v'
	$(PYTHON) -m bench.prepare_gowin_sim "$$($(YOSYS_CONFIG) --datdir)/gowin/cells_sim.v" $(SENSOR_DIR)/hardwired/cells_sim.v
	$(IVERILOG) -g2012 -s tb_board -o $(SENSOR_DIR)/hardwired/mapped.sim $(SENSOR_DIR)/hardwired/cells_sim.v $(SENSOR_DIR)/hardwired/mapped.v bench/tb_board.v
	$(VVP) $(SENSOR_DIR)/hardwired/mapped.sim

asic-estimate: sensor
	mkdir -p build/asic
	$(YOSYS) -Q -q -l build/asic/synth.log -p 'read_liberty -lib "$(ASIC_LIBERTY)"; read_verilog $(CORE_hardwired); synth -top sensor_inference -flatten -noabc; delete t:\$$scopeinfo; dfflibmap -liberty "$(ASIC_LIBERTY)"; abc -liberty "$(ASIC_LIBERTY)"; check -assert; stat -liberty "$(ASIC_LIBERTY)"; write_verilog -noattr build/asic/sensor_inference.v'

program: fpga
	$(OPENFPGALOADER) -b tangnano9k --write-sram $(SENSOR_DIR)/hardwired/tangnano9k.fs

check-board: sensor
	$(PYTHON) -m bench.check_board "$(SENSOR_MODEL)" "$(PORT)"
