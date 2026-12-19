#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
build_dir=$(mktemp -d)
trap 'rm -rf "$build_dir"' EXIT

iverilog -g2012 -s uart_loader_tb -o "$build_dir/uart_loader_tb" \
    src/MEMORY/uart_loader.sv \
    tests/uart_loader_tb.sv
vvp "$build_dir/uart_loader_tb"
