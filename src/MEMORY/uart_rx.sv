// 8N1 UART receiver.
module uart_rx #(
    parameter int CLK_FREQ_HZ = 50_000_000,
    parameter int BAUD_RATE   = 115_200
) (
    input  logic       clk,
    input  logic       reset,
    input  logic       rx,
    output logic [7:0] data,
    output logic       data_valid
);

    localparam int CLKS_PER_BIT = CLK_FREQ_HZ / BAUD_RATE;
    localparam int BAUD_COUNT_WIDTH = (CLKS_PER_BIT > 1) ? $clog2(CLKS_PER_BIT) : 1;

    (* ASYNC_REG = "TRUE" *)
    logic rx_meta, rx_sync;
    logic [7:0] data_q;
    logic [3:0] bit_index;
    logic [BAUD_COUNT_WIDTH-1:0] baud_count;
    typedef enum logic [1:0] {IDLE, START_BIT, DATA_BITS, STOP_BIT} state_t;
    state_t state;

    always_ff @(posedge clk) begin
        if (reset) begin
            rx_meta    <= 1'b1;
            rx_sync    <= 1'b1;
            data_q     <= 8'd0;
            data       <= 8'd0;
            data_valid <= 1'b0;
            bit_index  <= 4'd0;
            baud_count <= '0;
            state      <= IDLE;
        end else begin
            rx_meta    <= rx;
            rx_sync    <= rx_meta;
            data_valid <= 1'b0;

            case (state)
                IDLE: begin
                    if (!rx_sync) begin
                        baud_count <= (CLKS_PER_BIT / 2) - 1;
                        state      <= START_BIT;
                    end
                end
                START_BIT: begin
                    if (baud_count == 0) begin
                        if (!rx_sync) begin
                            baud_count <= CLKS_PER_BIT - 1;
                            bit_index  <= 4'd0;
                            state      <= DATA_BITS;
                        end else begin
                            state <= IDLE;
                        end
                    end else begin
                        baud_count <= baud_count - 1'b1;
                    end
                end
                DATA_BITS: begin
                    if (baud_count == 0) begin
                        data_q[bit_index] <= rx_sync;
                        baud_count <= CLKS_PER_BIT - 1;
                        if (bit_index == 4'd7)
                            state <= STOP_BIT;
                        else
                            bit_index <= bit_index + 1'b1;
                    end else begin
                        baud_count <= baud_count - 1'b1;
                    end
                end
                default: begin
                    if (baud_count == 0) begin
                        if (rx_sync) begin
                            data       <= data_q;
                            data_valid <= 1'b1;
                        end
                        state <= IDLE;
                    end else begin
                        baud_count <= baud_count - 1'b1;
                    end
                end
            endcase
        end
    end

endmodule
