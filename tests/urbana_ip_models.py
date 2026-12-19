"""Emit simulation-only port models. The converter checks wiring, not CDC."""
import json
from pathlib import Path

ports = json.loads(Path("fpga/ip/mig_7series_0.xci").read_text())["ip_inst"]["boundary"]["ports"]
directions = {"in": "input", "out": "output", "inout": "inout"}


def port(name, spec, reverse=False):
    direction = directions[spec["direction"]]
    if reverse:
        direction = {"input": "output", "output": "input"}[direction]
    size = f'[{spec["size_left"]}:{spec["size_right"]}]' if "size_left" in spec else ""
    return f"{direction} wire {size} {name}"


print("""`timescale 1ns/1ps
module clk_wiz_0(input clk_in1, reset, output reg clk_out1=0, clk_out2=0, clk_out3=0,
                 output wire locked);
    always #10 clk_out1 = !clk_out1;
    always #1.5 clk_out2 = !clk_out2;
    always #2.5 clk_out3 = !clk_out3;
    assign locked = !reset;
endmodule""")
print("module mig_7series_0(" + ",\n".join(port(n, v[0]) for n, v in ports.items()) + ");")
print("""
    reg ui=0, calibrated=0;
    always #3 ui = !ui;
    assign ui_clk = ui;
    assign ui_clk_sync_rst = sys_rst;
    assign init_calib_complete = calibrated;
endmodule""")
args = ["input s_axi_aclk, s_axi_aresetn, m_axi_aclk, m_axi_aresetn"]
links = []
for name, (spec,) in ports.items():
    if not name.startswith("s_axi_"):
        continue
    other = "m" + name[1:]
    args.extend([port(name, spec), port(other, spec, True)])
    dst, src = (other, name) if spec["direction"] == "in" else (name, other)
    links.append(f"assign {dst} = {src};")
print("module axi_clock_converter_0(" + ",\n".join(args) + ");")
print("\n".join(links), "\nendmodule")
