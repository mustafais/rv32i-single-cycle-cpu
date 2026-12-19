#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
build_dir=$(mktemp -d)
trap 'rm -rf "$build_dir"' EXIT
mapfile -t sources < <(python3 -c 'import json; print("\n".join(p.removeprefix("dir::") for p in json.load(open("config.json"))["VERILOG_FILES"]))')
for delays in 1:1:0 5:1:0 1:4:0 4:3:3; do
    IFS=: read -r load store blocked <<< "$delays"
    echo "Read latency=$load write latency=$store request stalls=$blocked"
    iverilog -g2012 -s pipeline_bypass_tb -o "$build_dir/pipeline_bypass_tb" \
        -Ppipeline_bypass_tb.READ_LATENCY="$load" \
        -Ppipeline_bypass_tb.WRITE_LATENCY="$store" \
        -Ppipeline_bypass_tb.BLOCK_CYCLES="$blocked" \
        "${sources[@]}" tests/pipeline_bypass_tb.sv
    vvp "$build_dir/pipeline_bypass_tb"
done
