module imem (
    input logic clk,
    input logic fetch_en,
    input logic [31:0] addr,
    input logic prog_we,
    input logic [5:0] prog_addr,
    input logic [31:0] prog_data,
    output logic [31:0] instruction
);
    (* ram_style = "block" *) logic [31:0] memory [0:63];
    wire [5:0] word_addr = prog_we ? prog_addr : addr[7:2];
    always_ff @(posedge clk) begin
        if (prog_we) memory[word_addr] <= prog_data;
        else if (fetch_en) instruction <= memory[word_addr];
    end
endmodule
