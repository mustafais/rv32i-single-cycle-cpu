#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
build_dir=$(mktemp -d)
trap 'rm -rf "$build_dir"; make APP=hello >/dev/null' EXIT

make APP=cpu_test >/dev/null
iverilog -g2012 -s firmware_cpu_test_tb -o "$build_dir/firmware_cpu_test_tb" \
    src/CPU_top.sv \
    src/ALU/ALU.sv \
    src/ALU/ALU_op1_mux.sv \
    src/CONTROL_UNIT/ALU_control_unit.sv \
    src/CONTROL_UNIT/control_unit.sv \
    src/IMED/IMED.sv \
    src/MEMORY/JUMP_MUX.sv \
    src/MEMORY/memory_bus.sv \
    src/MEMORY/mmio.sv \
    src/MEMORY/MEMORY.sv \
    src/MEMORY/MEMORY_MUX.sv \
    src/MEMORY/uart_tx.sv \
    src/MEMORY/uart_rx.sv \
    src/MEMORY/uart_mmio.sv \
    src/PC/add4.sv \
    src/PC/jalr_mux.sv \
    src/PC/load_mux.sv \
    src/PC/PCfile.sv \
    src/PC/PC_SRC.sv \
    src/PC/PC_top.sv \
    src/PC/SHIFT_ADD.sv \
    src/REGISTER/REGIS_file.sv \
    src/IMEM/imem.sv \
    tests/firmware_cpu_test_tb.sv
vvp "$build_dir/firmware_cpu_test_tb"
