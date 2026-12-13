(* blackbox *)
module sram22_64x32m4w8(
`ifdef USE_POWER_PINS
    inout vdd,
    inout vss,
`endif
    input clk,
    input rstb,
    input ce,
    input we,
    input [3:0] wmask,
    input [5:0] addr,
    input [31:0] din,
    output [31:0] dout
);
endmodule
