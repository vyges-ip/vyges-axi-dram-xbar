# cocotb + Verilator AXI-traffic test for vyges_axi_dram_xbar.
#
# Deps: cocotb, cocotbext-axi (`pip install --user cocotb cocotbext-axi`), Verilator.
# The data-plane IP deps (pulp-platform clones) resolve under DATAPLANE_IP_ROOT:
#   make DATAPLANE_IP_ROOT=/path/to/clones        # contains pulp-platform-{axi,common_cells}
# Default assumes the layout used by the data-plane filelist (~/dp_ip).
#
#   make                 # run the AXI-traffic tests
#   make WAVES=1         # + VCD (dump.vcd)
#   make clean

TOPLEVEL_LANG = verilog
SIM          ?= verilator
TOPLEVEL      = tb_vyges_axi_dram_xbar
MODULE        = test_axi_traffic

DATAPLANE_IP_ROOT ?= $(HOME)/dp_ip
CC   := $(DATAPLANE_IP_ROOT)/pulp-platform-common_cells
AXI  := $(DATAPLANE_IP_ROOT)/pulp-platform-axi
WRAP := $(abspath $(CURDIR)/..)

# Synthesizable RTL only — exclude interface-wrapped / testbench / sim / random variants.
CC_RTL  := $(filter-out %cf_math_pkg.sv,$(shell ls $(CC)/rtl/*.sv  2>/dev/null | grep -vE '_intf|/tb_'))
AXI_RTL := $(filter-out %axi_pkg.sv,$(shell ls $(AXI)/rtl/*.sv 2>/dev/null | grep -vE '_intf|_test|sim_|rand_|/tb_'))

# Packages first (cf_math_pkg → axi_pkg), then cells, then axi, then DUT + harness.
VERILOG_SOURCES += $(CC)/rtl/cf_math_pkg.sv
VERILOG_SOURCES += $(AXI)/rtl/axi_pkg.sv
VERILOG_SOURCES += $(CC_RTL)
VERILOG_SOURCES += $(AXI_RTL)
VERILOG_SOURCES += $(WRAP)/rtl/vyges_axi_dram_xbar.sv
VERILOG_SOURCES += $(CURDIR)/tb_vyges_axi_dram_xbar.sv

COMPILE_ARGS += -I$(AXI)/include -I$(CC)/include
# Benign PULP-under-Verilator style warnings (see vyges-axi-dram-xbar metadata test.note).
EXTRA_ARGS   += -Wno-WIDTHEXPAND -Wno-WIDTHTRUNC -Wno-UNOPTFLAT -Wno-CASEINCOMPLETE \
                -Wno-UNSIGNED -Wno-IMPLICIT -Wno-UNUSEDSIGNAL -Wno-PINMISSING -Wno-SELRANGE \
                -Wno-SPLITVAR
ifeq ($(WAVES),1)
  EXTRA_ARGS += --trace --trace-structs
endif

include $(shell cocotb-config --makefiles)/Makefile.sim
