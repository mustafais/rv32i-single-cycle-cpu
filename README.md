# Pipelined RV32I CPU with FPGA block RAM

Instruction and data memory are separate 64 × 32-bit synchronous RAMs with
the Xilinx `ram_style = "block"` inference attribute. The instruction RAM output
is the IF/ID instruction register; fetch stalls hold it and redirects invalidate
it. The data RAM output supplies MEM/WB load data directly, retaining the
five-stage pipeline and its single-cycle load-use stall.

The CPU ports are unchanged. Hold reset high and use mem_prog_we,
mem_prog_data_select (0 instruction / 1 data), mem_prog_addr[5:0], and
mem_prog_data[31:0] to load words. Deassert mem_prog_we before releasing reset.
Reset preserves the arrays. Byte-address bits [7:2] select words; higher bits
alias and low bits are ignored. Only LW/SW are supported.

The supplied program.hex and memory.hex are reference files; the RTL does not
automatically load them. The tests initialize through the programming pins.
On the FPGA, drive the programming pins synchronously to the CPU clock before
starting execution.

## Verification

From this directory:

```bash
bash tests/run_cpu_memory_test.sh
bash tests/run_pipeline_bypass_test.sh
bash tests/run_memory_smoke_test.sh
bash tests/run_uart_test.sh
```

## OpenLane (ASIC flow, not FPGA implementation)

```bash
openlane config.json
```

The target is 100 MHz (10 ns). Standard OpenLane PDN and Magic settings are
used. There are no SRAM macro files, macro hooks, custom PDN script, custom
Magic startup file, or inherited run results. Memory arrays will be implemented
by synthesis using standard cells. The existing 1600 x 1100 um die and timing
optimization settings are retained for comparison. Physical timing/DRC/LVS for
this copy have not been run.
