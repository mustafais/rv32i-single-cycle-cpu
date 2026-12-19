#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
build_dir=$(mktemp -d)
trap 'rm -rf "$build_dir"' EXIT
python3 tests/urbana_ip_models.py > "$build_dir/ip.sv"
mapfile -t sources < <(python3 -c 'import json; print("\n".join(p.removeprefix("dir::") for p in json.load(open("config.json"))["VERILOG_FILES"]))')
iverilog -g2012 -s urbana_ddr_tb -o "$build_dir/test" "$build_dir/ip.sv" \
    "${sources[@]}" src/CPU_urbana_top.sv tests/urbana_ddr_tb.sv
vvp "$build_dir/test"
