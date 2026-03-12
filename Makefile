SIM ?= verilator
TOPLEVEL_LANG ?= verilog

VERILOG_SOURCES += $(PWD)/axis_fifo.v $(PWD)/fifo.v
TOPLEVEL = axis_fifo
MODULE = test_axis_fifo

# Enable Waveform generation
EXTRA_ARGS += --trace --trace-structs

include $(shell cocotb-config --makefiles)/Makefile.sim

.PHONY: test_axis
test_axis:
	$(MAKE) sim
	mv dump.vcd sim_build/AXITest.vcd
