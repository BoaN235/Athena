TOPLEVEL_LANG = verilog

SIM = icarus

COCOTB_TOPLEVEL = tt_um_athena_cpu
COCOTB_TEST_MODULES = test_cpu

VERILOG_SOURCES = $(wildcard ../src/*.v)

COMPILE_ARGS += -g2012

WAVES = 1

include $(shell cocotb-config --makefiles)/Makefile.sim