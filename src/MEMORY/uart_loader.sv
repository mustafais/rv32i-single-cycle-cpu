// Fixed-length UART instruction/data-memory loader.
//
// The upload contains IMEM words first, followed by DMEM words. Each word is
// received as four UART bytes in little-endian order:
//   byte 0 = word[7:0], byte 1 = word[15:8],
//   byte 2 = word[23:16], byte 3 = word[31:24].
//
// prog_we is combinational from the fourth-byte receive event so a
// synchronous BRAM can sample prog_addr/prog_data/prog_we on that same clock.
module uart_loader #(
    parameter int IMEM_DEPTH = 4096,
    parameter int DMEM_DEPTH = 4096,
    parameter int ADDR_WIDTH = ((IMEM_DEPTH > DMEM_DEPTH) ?
                                $clog2(IMEM_DEPTH) : $clog2(DMEM_DEPTH)),
    parameter int COUNT_WIDTH = (IMEM_DEPTH + DMEM_DEPTH > 1) ?
                                $clog2(IMEM_DEPTH + DMEM_DEPTH) : 1
) (
    input  logic                  clk,
    input  logic                  reset,
    input  logic [7:0]            rx_data,
    input  logic                  rx_valid,
    output logic                  prog_we,
    output logic [ADDR_WIDTH-1:0] prog_addr,
    output logic [31:0]           prog_data,
    output logic                  prog_data_select,
    output logic                  done
);

    logic [1:0] byte_index;
    logic [COUNT_WIDTH-1:0] word_index;
    logic [23:0] word_bytes;
    localparam int TOTAL_WORDS = IMEM_DEPTH + DMEM_DEPTH;

    always_comb begin
        prog_we   = rx_valid && (byte_index == 2'd3) && !done;
        prog_data_select = word_index >= IMEM_DEPTH;
        prog_addr = prog_data_select ? word_index - IMEM_DEPTH : word_index;
        prog_data = {rx_data, word_bytes};
    end

    always_ff @(posedge clk) begin
        if (reset) begin
            byte_index <= 2'd0;
            word_index <= '0;
            word_bytes <= 24'd0;
            done       <= 1'b0;
        end else if (rx_valid && !done) begin
            case (byte_index)
                2'd0: begin
                    word_bytes[7:0] <= rx_data;
                    byte_index      <= 2'd1;
                end
                2'd1: begin
                    word_bytes[15:8] <= rx_data;
                    byte_index       <= 2'd2;
                end
                2'd2: begin
                    word_bytes[23:16] <= rx_data;
                    byte_index        <= 2'd3;
                end
                default: begin
                    byte_index <= 2'd0;
                    if (word_index == TOTAL_WORDS - 1) begin
                        done <= 1'b1;
                    end else begin
                        word_index <= word_index + 1'b1;
                    end
                end
            endcase
        end
    end

endmodule
