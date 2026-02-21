# Makefile - Verilator (>=5.x) quick build
# Usage:
#   make -C sim verilator

TOP=tb_top
SRCDIR=../src
TBDIR=../tb

verilator:
	verilator -Wall --sv --timing --assert -DASSERT_ON \
	  -I$(SRCDIR) -I$(TBDIR) \
	  $(SRCDIR)/axi_if.sv $(SRCDIR)/axi_simple_xbar.sv $(SRCDIR)/axi_ram.sv \
	  $(SRCDIR)/axi_ctrl_regs.sv $(SRCDIR)/axi_subsystem_top.sv $(SRCDIR)/axi_sva_bind.sv \
	  $(TBDIR)/tb_top.sv --top-module $(TOP) --binary
	./obj_dir/V$(TOP)
