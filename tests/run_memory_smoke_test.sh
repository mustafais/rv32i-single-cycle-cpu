#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
build_dir=$(mktemp -d)
trap 'rm -rf "$build_dir"' EXIT
mapfile -t sources < <(python3 -c 'import json; print("\n".join(p.removeprefix("dir::") for p in json.load(open("config.json"))["VERILOG_FILES"]))')
for delays in 1:1:1 1:5:1 2:4:1 5:1:1 4:7:1 1:5:0 2:4:0 5:1:0 4:7:0; do
    IFS=: read -r fetch data cancel <<< "$delays"
    echo "IMEM latency=$fetch DMEM latency=$data cancel=$cancel"
    iverilog -g2012 -s memory_smoke_tb -o "$build_dir/memory_smoke_tb" \
        -Pmemory_smoke_tb.FETCH_LATENCY="$fetch" \
        -Pmemory_smoke_tb.DATA_LATENCY="$data" \
        -Pmemory_smoke_tb.CAN_CANCEL="$cancel" \
        "${sources[@]}" tests/memory_smoke_tb.sv
    vvp "$build_dir/memory_smoke_tb"
done
