# Pipelined RV32I CPU with declared memories

Separate copy of CPU_RV32I using 64 x 32-bit SystemVerilog arrays for both
instruction and data memory. Reads are combinational; writes occur on clk's
rising edge. IF/ID explicitly registers instructions and MEM/WB registers load
data. The five stages, forwarding muxes, load-use stall, and EX branch/jump
flush are retained.

The CPU ports are unchanged. Hold reset high and use mem_prog_we,
mem_prog_data_select (0 instruction / 1 data), mem_prog_addr[5:0], and
mem_prog_data[31:0] to load words. Deassert mem_prog_we before releasing reset.
Reset preserves the arrays. Byte-address bits [7:2] select words; higher bits
alias and low bits are ignored. Only LW/SW are supported.

The supplied program.hex and memory.hex are reference files; the RTL does not
automatically load them. The tests initialize through the programming pins.
These runtime writes keep both arrays writable in the ASIC design rather than
relying on an initial block to preload hardware.

## Verification

From this directory:

```bash
bash tests/run_cpu_memory_test.sh
bash tests/run_pipeline_bypass_test.sh
bash tests/run_memory_smoke_test.sh
```

## OpenLane

```bash
openlane config.json
```

The target is 100 MHz (10 ns). Standard OpenLane PDN and Magic settings are
used. There are no SRAM macro files, macro hooks, custom PDN script, custom
Magic startup file, or inherited run results. Memory arrays will be implemented
by synthesis using standard cells. The existing 1600 x 1100 um die and timing
optimization settings are retained for comparison. Physical timing/DRC/LVS for
this copy have not been run.
