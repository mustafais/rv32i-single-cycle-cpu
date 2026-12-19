#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
build_dir=$(mktemp -d)
trap 'rm -rf "$build_dir"' EXIT
for delays in 1:1 3:1 1:4 5:2; do
    iverilog -g2012 -s memory_handshake_tb -o "$build_dir/test" \
        -Pmemory_handshake_tb.READ_LATENCY="${delays%:*}" \
        -Pmemory_handshake_tb.WRITE_LATENCY="${delays#*:}" \
        src/MEMORY/MEMORY.sv tests/memory_handshake_tb.sv
    vvp "$build_dir/test"
done

iverilog -g2012 -s memory_mmio_tb -o "$build_dir/mmio" \
    src/MEMORY/{MEMORY,memory_bus,mmio,uart_mmio,uart_rx,uart_tx}.sv tests/memory_mmio_tb.sv
vvp "$build_dir/mmio"
