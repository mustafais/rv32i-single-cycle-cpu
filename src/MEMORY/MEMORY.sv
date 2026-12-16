module MEM #(
    parameter int DEPTH = 4096,
    parameter int ADDR_WIDTH = (DEPTH > 1) ? $clog2(DEPTH) : 1
) (
    input logic clk,
    input logic reset,
    input logic [31:0] addr,
    input logic [31:0] WriteData,
    input logic MemWrite,
    input logic MemRead,
    input logic prog_we,
    input logic [ADDR_WIDTH-1:0] prog_addr,
    input logic [31:0] prog_data,
    output logic [31:0] ReadData
);
    (* ram_style = "block" *) logic [31:0] memory [0:DEPTH-1];
    wire [ADDR_WIDTH-1:0] word_addr = reset ? prog_addr : addr[ADDR_WIDTH+1:2];
    always_ff @(posedge clk) begin
        if (reset ? prog_we : MemWrite)
            memory[word_addr] <= reset ? prog_data : WriteData;
        else if (!reset && MemRead)
            ReadData <= memory[word_addr];
    end
endmodule
