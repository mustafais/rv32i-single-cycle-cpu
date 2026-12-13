// Declared data array: asynchronous read, synchronous store/programming write.
module MEM (
    input logic clk,
    input logic reset,
    input logic [31:0] addr,
    input logic [31:0] WriteData,
    input logic MemWrite,
    input logic MemRead,
    input logic prog_we,
    input logic [5:0] prog_addr,
    input logic [31:0] prog_data,
    output logic [31:0] ReadData
);
    logic [31:0] memory [0:63];
    assign ReadData = memory[addr[7:2]];
    always_ff @(posedge clk) begin
        if (reset && prog_we) memory[prog_addr] <= prog_data;
        else if (!reset && MemWrite) memory[addr[7:2]] <= WriteData;
    end
endmodule
