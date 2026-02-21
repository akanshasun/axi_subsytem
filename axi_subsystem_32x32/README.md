# AXI Subsystem (32-bit addr/data) — DUT + TB

A compact **AXI4** subsystem for ABV and UVM bring-up. Topology: 1× manager port → 2 slaves via a simple crossbar: **RAM** @ `0x0000_0000` (64 KB) and **CTRL** @ `0x4000_0000` (4 KB). Unmapped addresses return **DECERR**. Designed to exercise key AXI rules (VALID/READY, alignment, burst length) per the Arm AXI specification (IHI 0022). You can also validate with vendor protocol checkers as a reference (AMD/Xilinx AXI Protocol Checker). 

- Arm AXI spec references: see Arm AMBA AXI protocol documentation (IHI 0022).  
- AMD/Xilinx AXI Protocol Checker implements the Arm assertion library and is useful for cross-checking.  

## Files
- `src/axi_if.sv` — AXI interface (modports `master`/`slave`)
- `src/axi_simple_xbar.sv` — 1×2 crossbar with DECERR for unmapped
- `src/axi_ram.sv` — Simple INCR-burst RAM with optional stalls
- `src/axi_ctrl_regs.sv` — Single-beat control/bug registers
- `src/axi_subsystem_top.sv` — Wires everything
- `src/axi_sva_bind.sv` — Minimal SVA pack (enable with `-DASSERT_ON`)
- `tb/tb_top.sv` — Non-UVM TB that drives a few transactions
- `sim/Makefile` — Verilator 5.x build (`make -C sim verilator`)

## Address map
- RAM:   `0x0000_0000` .. `0x0000_FFFF` (64 KB)
- CTRL:  `0x4000_0000` .. `0x4000_0FFF` (4 KB)
- Other: DECERR via crossbar

## CTRL registers (all 32-bit, single-beat only)
- `0x00` — W stall `{enable[0], period[15:8]}`
- `0x08` — R stall `{enable[0], period[15:8]}`
- `0x10` — BUG bits `{bresp_ooo[0], rlast_early[1]}` (hooks reserved for future use)

## Build & run (Verilator ≥ 5)
```bash
cd sim
make verilator
```

This compiles and runs the TB. To enable assertions:
```bash
verilator ... --assert -DASSERT_ON
```

## Notes
- Default parameters: `ID_WIDTH=4`, `ADDR_WIDTH=32`, `DATA_WIDTH=32`.
- Only **INCR** bursts are accepted by the RAM. CTRL accepts **single-beat** only.
- For UVM, replace the TB with your agent and bind `axi_sva_bind` on the manager port.

## References
- Arm AMBA AXI protocol specification (IHI 0022).  
- AMD/Xilinx AXI Protocol Checker (PG101) and AXI Reference docs.
