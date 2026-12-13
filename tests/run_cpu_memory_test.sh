#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
build_dir=$(mktemp -d)
trap 'rm -rf "$build_dir"' EXIT
mapfile -t sources < <(python3 -c 'import json; print("\n".join(p.removeprefix("dir::") for p in json.load(open("config.json"))["VERILOG_FILES"]))')
iverilog -g2012 -s cpu_memory_tb -o "$build_dir/cpu_memory_tb" \
    "${sources[@]}" macros/dmem/sram22_64x32m4w8.v tests/cpu_memory_tb.sv
vvp "$build_dir/cpu_memory_tb"
