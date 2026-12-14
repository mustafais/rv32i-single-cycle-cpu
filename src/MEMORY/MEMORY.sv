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
    (* ram_style = "block" *) logic [31:0] memory [0:63];
    wire [5:0] word_addr = reset ? prog_addr : addr[7:2];
    always_ff @(posedge clk) begin
        if (reset ? prog_we : MemWrite)
            memory[word_addr] <= reset ? prog_data : WriteData;
        else if (!reset && MemRead)
            ReadData <= memory[word_addr];
    end
endmodule
