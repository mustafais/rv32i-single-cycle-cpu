# Pipelined RV32I CPU with FPGA block RAM

Instruction and data memory are separate 64 × 32-bit synchronous RAMs with
the Xilinx `ram_style = "block"` inference attribute. The instruction RAM output
is the IF/ID instruction register; fetch stalls hold it and redirects invalidate
it. The data RAM output supplies MEM/WB load data directly, retaining the
five-stage pipeline and its single-cycle load-use stall.

The CPU ports are unchanged. The FPGA wrapper holds the CPU in reset while a
fixed 4096-word IMEM image followed by a 4096-word DMEM image is received over
UART. Each word is sent as four bytes in little-endian order. The lower-level CPU testbenches can still
use mem_prog_we, mem_prog_data_select, mem_prog_addr, and mem_prog_data to
load words directly. Byte-address bits [7:2] select words; higher bits alias
and low bits are ignored. Only LW/SW are supported.

The supplied program.hex and memory.hex are reference files for simulation;
the FPGA wrapper no longer loads them automatically. If no data image is
provided to the uploader, DMEM is sent as zeros.

## Verification

From this directory:

```bash
bash tests/run_cpu_memory_test.sh
bash tests/run_pipeline_bypass_test.sh
bash tests/run_memory_smoke_test.sh
bash tests/run_uart_test.sh
bash tests/run_uart_loader_test.sh
```

The FPGA instruction and data memories can be loaded over UART with four
little-endian bytes per 32-bit word. The upload contains 4096 IMEM words
followed by 4096 DMEM words:

```bash
python3 tools/upload_uart.py /dev/ttyUSB0 program.mem --data-image memory.mem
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
