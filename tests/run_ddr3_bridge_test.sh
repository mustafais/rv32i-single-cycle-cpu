#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
build_dir=$(mktemp -d)
trap 'rm -rf "$build_dir"' EXIT
iverilog -g2012 -s ddr3_bridge_tb -o "$build_dir/test" \
    src/DDR3/ddr3_bridge.sv tests/ddr3_bridge_tb.sv
vvp "$build_dir/test"
