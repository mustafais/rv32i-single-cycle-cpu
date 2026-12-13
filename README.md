# RV32I RISC-V CPU with SRAM

A 32-bit multicycle RISC-V processor implemented in SystemVerilog with separate instruction and data memories.

The project was built to explore CPU architecture, RTL design, functional verification, and the ASIC physical-design flow. The processor currently implements 31 RV32I base instructions, covering integer arithmetic and logic, immediate operations, conditional branches, jumps, upper-immediate operations, and word-level memory access with LW and SW.

The RTL has also been taken through the OpenLane RTL-to-GDS flow using the SKY130 PDK. Physical-design optimization is still ongoing, with a current goal of achieving timing closure at 100 MHz.

## Architecture

* 32-bit RISC-V processor implementing a 31-instruction RV32I subset
* Multicycle control around the existing datapath: two cycles per instruction, three for loads
* Harvard-style instruction/data memory organization
* 32 × 32-bit register file
* Dedicated branch and jump control
* SystemVerilog RTL

## Internal SRAM integration

`src/CPU_top.sv` instantiates two `sram22_64x32m4w8` macros directly:
`imem_sram` and `dmem_sram`, each 64 × 32 bits (256 bytes). The old
`imem` and `MEM` array modules are no longer used by this top level.
Synchronous reads require FETCH and EXECUTE states, plus LOAD_COMPLETE for
loads. The PC and register writeback advance only when an instruction completes.
Stores occur once in EXECUTE. Only word loads/stores are supported.

The former `instruction` input is now internal. The existing `imem_addr`,
`imem_value`, and `dmem_*` outputs are debug signals; data enables pulse only
when an access occurs. Update any parent module/testbench to use the new pins.

To initialize memory, hold `reset=1` and supply these inputs before each rising
clock edge:

| Input | Meaning |
| --- | --- |
| `mem_prog_we` | Write one full word when high |
| `mem_prog_data_select` | 0 selects instruction SRAM; 1 selects data SRAM |
| `mem_prog_addr[5:0]` | Word index, 0 through 63 |
| `mem_prog_data[31:0]` | Word to write |

After loading, set `mem_prog_we=0` and release reset away from the active
clock edge. Execution starts at byte address zero. Programming requests are
ignored during execution. Reset holds the CPU but preserves SRAM contents;
SRAM starts uninitialized and does not automatically load `program.hex` or
`memory.hex`. A board-level loader must supply required words through these
pins. SRAM address bits are `[7:2]`; higher addresses alias into the 256-byte
memory and low bits are ignored. There are no alignment or bounds traps.

Run the self-checking integration simulation with `bash tests/run_sram_test.sh`
(requires Python 3 and Icarus Verilog). It compiles the RTL source list from
`config.json` with the supplied behavioral SRAM model. For ASIC implementation,
the macro views remain in `MACROS`; do not synthesize the behavioral model.
The configuration reserves a 1100 × 800 µm die for the two macros. Placement,
power connectivity, routing, and timing must be revalidated in OpenLane; prior
physical-design results describe the earlier design.

## Implemented Functionality

The current processor supports major RV32I instruction categories, including:

* Register-register arithmetic and logic
* Immediate arithmetic and logic
* Word load and store (LW, SW)
* Conditional branches
* `JAL`
* `JALR`
* Upper-immediate instructions
* Shift operations
* Signed and unsigned comparisons

## Verification

The processor has been tested using custom SystemVerilog testbenches and RISC-V programs.

Testing has included:

* Arithmetic and logical operations
* Register writes
* Immediate generation
* Branch behavior
* Jump behavior
* Load/store behavior
* Program-counter updates
* Multi-instruction execution

Custom programs such as Fibonacci, factorial, and bubble sort have been used as functional workloads.

The design has not yet undergone exhaustive formal verification or full official RISC-V compliance testing.

## Physical Design

The RTL has been taken through the OpenLane ASIC flow using the SKY130 PDK, including:

* Synthesis
* Floorplanning
* Placement
* Clock tree synthesis
* Routing
* Static timing analysis
* GDS generation

Tools used include Yosys, OpenROAD, KLayout, and OpenLane.

## Current Status

The RTL processor is functional for the currently implemented instruction set, and the OpenLane flow has successfully reached GDS generation.

The physical design is still being optimized.

Current physical-design goal:

**100 MHz target frequency (10 ns clock period)**

The design does **not yet meet timing at 100 MHz**, and setup-timing violations remain across some process corners.

Current work includes:

* Refining SDC constraints
* Analyzing critical timing paths
* Improving synthesis and physical-design settings
* Reducing timing violations
* Expanding verification coverage

## Known Limitations

* 100 MHz timing closure has not yet been achieved
* The processor currently implements 31 RV32I base instructions rather than the full base ISA
* Byte and halfword memory operations are not implemented
* ECALL and EBREAK are not implemented
* Full RV32I compliance testing has not yet been completed
* Formal verification has not yet been performed
* RV32M multiply/divide instructions are not implemented
* The design is multicycle and does not include pipelining
* No cache hierarchy or virtual-memory system is implemented

## Future Work

Possible future improvements include:

* Achieving timing closure at 100 MHz
* Adding remaining RV32I base instructions
* More comprehensive automated verification
* SystemVerilog Assertions
* Cocotb or UVM-based verification
* Official RISC-V architectural testing
* Five-stage pipelining
* Forwarding and hazard detection
* RV32M support
* Cache implementation
