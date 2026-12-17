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
    input logic [2:0] funct3,
    input logic prog_we,
    input logic [ADDR_WIDTH-1:0] prog_addr,
    input logic [31:0] prog_data,
    output logic [31:0] ReadData
);
    (* ram_style = "block" *) logic [31:0] memory [0:DEPTH-1];
    wire [ADDR_WIDTH-1:0] word_addr = reset ? prog_addr : addr[ADDR_WIDTH+1:2];

    function automatic logic [31:0] load_value(
        input logic [31:0] word,
        input logic [1:0] byte_offset,
        input logic [2:0] access_funct3
    );
        logic [7:0] selected_byte;
        begin
            case (byte_offset)
                2'd0: selected_byte = word[7:0];
                2'd1: selected_byte = word[15:8];
                2'd2: selected_byte = word[23:16];
                default: selected_byte = word[31:24];
            endcase

            case (access_funct3)
                3'b000: load_value = {{24{selected_byte[7]}}, selected_byte}; // LB
                3'b100: load_value = {24'd0, selected_byte};                 // LBU
                3'b001: begin                                                   // LH
                    if (byte_offset[1])
                        load_value = {{16{word[31]}}, word[31:16]};
                    else
                        load_value = {{16{word[15]}}, word[15:0]};
                end
                3'b101: begin                                                   // LHU
                    if (byte_offset[1])
                        load_value = {16'd0, word[31:16]};
                    else
                        load_value = {16'd0, word[15:0]};
                end
                default: load_value = word;                                    // LW
            endcase
        end
    endfunction

    always_ff @(posedge clk) begin
        if (reset && prog_we) begin
            memory[word_addr] <= prog_data;
        end else if (!reset && MemWrite) begin
            case (funct3)
                3'b000: begin // SB
                    case (addr[1:0])
                        2'd0: memory[word_addr][7:0]   <= WriteData[7:0];
                        2'd1: memory[word_addr][15:8]  <= WriteData[7:0];
                        2'd2: memory[word_addr][23:16] <= WriteData[7:0];
                        default: memory[word_addr][31:24] <= WriteData[7:0];
                    endcase
                end
                3'b001: begin // SH; aligned halfword accesses are supported.
                    if (addr[1])
                        memory[word_addr][31:16] <= WriteData[15:0];
                    else
                        memory[word_addr][15:0] <= WriteData[15:0];
                end
                default: memory[word_addr] <= WriteData; // SW
            endcase
        end else if (!reset && MemRead) begin
            ReadData <= load_value(memory[word_addr], addr[1:0], funct3);
        end
    end
endmodule
