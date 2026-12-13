#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
build_dir=$(mktemp -d)
trap 'rm -rf "$build_dir"' EXIT
mapfile -t sources < <(python3 -c 'import json; print("\n".join(p.removeprefix("dir::") for p in json.load(open("config.json"))["VERILOG_FILES"]))')
iverilog -g2012 -s memory_smoke_tb -o "$build_dir/memory_smoke_tb" \
    "${sources[@]}" tests/memory_smoke_tb.sv
vvp "$build_dir/memory_smoke_tb"
