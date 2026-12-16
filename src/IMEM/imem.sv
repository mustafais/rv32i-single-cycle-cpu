module imem #(
    parameter int DEPTH = 4096,
    parameter int ADDR_WIDTH = (DEPTH > 1) ? $clog2(DEPTH) : 1
) (
    input logic clk,
    input logic fetch_en,
    input logic [31:0] addr,
    input logic prog_we,
    input logic [ADDR_WIDTH-1:0] prog_addr,
    input logic [31:0] prog_data,
    output logic [31:0] instruction
);
    (* ram_style = "block" *) logic [31:0] memory [0:DEPTH-1];
    wire [ADDR_WIDTH-1:0] word_addr = prog_we ? prog_addr : addr[ADDR_WIDTH+1:2];
    always_ff @(posedge clk) begin
        if (prog_we) memory[word_addr] <= prog_data;
        else if (fetch_en) instruction <= memory[word_addr];
    end
endmodule
