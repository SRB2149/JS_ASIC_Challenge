# Cocotb harness for the SR-Byter CPU.
#
# Usage (from this directory):
#   make                 # run all test cases in test_byter.py

SIM ?= verilator
TOPLEVEL_LANG ?= verilog
.DEFAULT_GOAL := all

SRC_DIR := $(abspath ../../src)
ASM_DIR := $(abspath ../../sdk/asm)
ASM_BIN ?= $(abspath byter-asm)

CPU_SRC := $(SRC_DIR)/CPU/byter/sr-byter.sv

VERILOG_SOURCES := $(CPU_SRC) $(abspath tb_byter.sv)
COMPILE_ARGS += --timing
TOPLEVEL := tb_byter
COCOTB_TEST_MODULES := test_byter

# The Python test harness assembles the programs in asm/ at test time.
export BYTER_ASM_BIN := $(ASM_BIN)
export BYTER_ASM_DIR := $(abspath asm)
CUSTOM_SIM_DEPS += $(ASM_BIN)

.PHONY: assembler
assembler: $(ASM_BIN)

$(ASM_BIN): $(ASM_DIR)/main.cpp $(ASM_DIR)/isa.cpp $(ASM_DIR)/isa.hpp
	$(CXX) -std=c++20 -O2 -I$(ASM_DIR) $(ASM_DIR)/main.cpp $(ASM_DIR)/isa.cpp -o $@

include $(shell cocotb-config --makefiles)/Makefile.sim
