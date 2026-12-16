#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
build_dir=$(mktemp -d)
trap 'rm -rf "$build_dir"' EXIT

iverilog -g2012 -s uart_tb -o "$build_dir/uart_tb" \
    src/MEMORY/uart_tx.sv \
    src/MEMORY/uart_rx.sv \
    src/MEMORY/uart_mmio.sv \
    tests/uart_tb.sv
vvp "$build_dir/uart_tb"
