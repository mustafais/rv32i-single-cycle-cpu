// 8N1 UART transmitter.
module uart_tx #(
    parameter int CLK_FREQ_HZ = 50_000_000,
    parameter int BAUD_RATE   = 115_200
) (
    input  logic       clk,
    input  logic       reset,
    input  logic [7:0] data,
    input  logic       start,
    output logic       tx,
    output logic       busy
);

    localparam int CLKS_PER_BIT = CLK_FREQ_HZ / BAUD_RATE;
    localparam int BAUD_COUNT_WIDTH = (CLKS_PER_BIT > 1) ? $clog2(CLKS_PER_BIT) : 1;

    logic [7:0] data_q;
    logic [3:0] bit_index;
    logic [BAUD_COUNT_WIDTH-1:0] baud_count;

    always_ff @(posedge clk) begin
        if (reset) begin
            data_q     <= 8'd0;
            bit_index  <= 4'd0;
            baud_count <= '0;
            tx         <= 1'b1;
            busy       <= 1'b0;
        end else if (!busy) begin
            tx <= 1'b1;
            if (start) begin
                data_q     <= data;
                bit_index  <= 4'd0;
                baud_count <= '0;
                tx         <= 1'b0;
                busy       <= 1'b1;
            end
        end else if (baud_count == CLKS_PER_BIT - 1) begin
            baud_count <= '0;
            case (bit_index)
                4'd0, 4'd1, 4'd2, 4'd3,
                4'd4, 4'd5, 4'd6, 4'd7: begin
                    tx        <= data_q[bit_index];
                    bit_index <= bit_index + 1'b1;
                end
                4'd8: begin
                    tx        <= 1'b1;
                    bit_index <= 4'd9;
                end
                default: begin
                    tx        <= 1'b1;
                    bit_index <= 4'd0;
                    busy      <= 1'b0;
                end
            endcase
        end else begin
            baud_count <= baud_count + 1'b1;
        end
    end

endmodule
