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

### DDR3 AXI bridge

[CPU_urbana_top](src/CPU_urbana_top.sv) connects
[memory_bus](src/MEMORY/memory_bus.sv) → [ddr3_bridge](src/DDR3/ddr3_bridge.sv)
→ `axi_clock_converter_0` → `mig_7series_0`. The data bus maps 128 MiB at
`0x8000_0000–0x87ff_ffff`. The bridge uses one aligned 64-bit AXI beat and
byte strobes. Instruction fetch and UART programming still use BRAM.

In an open Urbana Vivado RTL project, source [setup_urbana_ip.tcl](fpga/setup_urbana_ip.tcl)
to configure the Clocking Wizard and asynchronous AXI4 converter and load
the [MIG IP](fpga/ip/mig_7series_0.xci). Keep its adjacent MIG project file.
Use CPU_urbana_top as the RTL top, not the standalone MIG block design.

| Clock | Frequency | Consumers |
| --- | --- | --- |
| clk_out1 | 50 MHz | CPU, UART, bus, bridge, converter S_AXI |
| clk_out2 | 333.333 MHz | MIG sys_clk_i |
| clk_out3 | 200 MHz | MIG clk_ref_i |
| MIG ui_clk | 166.667 MHz | MIG AXI, converter M_AXI |

Button 0 or clock lock loss resets MIG. Both AXI domains release reset on
their own clocks after UI reset clears. The UART loader runs independently;
only DDR requests wait for synchronized calibration. The CPU currently
has no trap input for the bus's dmem_resp_error output.

Run [the bridge simulation](tests/run_ddr3_bridge_test.sh) with
`bash tests/run_ddr3_bridge_test.sh`. It drives AXI handshakes without vendor IP.

### Destructive DDR3 firmware test

**This overwrites all 128 MiB of DDR3.** Rebuild the FPGA bitstream with the
read-only CPU cycle counter at `0x10000020` before benchmarking. Build with
`make ddr3_test`, or reset the programmed board and run
`make run-ddr3-test PORT=/dev/ttyUSB0` to build, upload and monitor UART.

The test checks adjacent words, all byte/halfword lanes, address aliases,
six sequential patterns, and 64 stress regions with complementary data.
It benchmarks a 4 KiB block, then writes and verifies an address-dependent
pattern across the entire window before printing `DDR3 PASS`. The full
write and read phases can take a while without UART output.

Rates are decimal kB/s at 50 MHz. Latency is the average CPU cycles per
dependent indexed load, rounded down. Both include loop, pipeline, bus and
timestamp overhead but exclude UART printing. They are not raw DRAM timings.
