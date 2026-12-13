// Declared instruction array: asynchronous read, synchronous programming write.
module imem (
    input logic clk,
    input logic [31:0] addr,
    input logic prog_we,
    input logic [5:0] prog_addr,
    input logic [31:0] prog_data,
    output logic [31:0] instruction
);
    logic [31:0] memory [0:63];
    assign instruction = memory[addr[7:2]];
    always_ff @(posedge clk) begin
        if (prog_we) memory[prog_addr] <= prog_data;
    end
endmodule
