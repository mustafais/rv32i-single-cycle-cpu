#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
build_dir=$(mktemp -d)
trap 'rm -rf "$build_dir"' EXIT
mapfile -t sources < <(python3 -c 'import json; print("\n".join(p.removeprefix("dir::") for p in json.load(open("config.json"))["VERILOG_FILES"]))')
iverilog -g2012 -s sram_cpu_tb -o "$build_dir/sram_cpu_tb" \
    "${sources[@]}" macros/dmem/sram22_64x32m4w8.v tests/sram_cpu_tb.sv
vvp "$build_dir/sram_cpu_tb"
