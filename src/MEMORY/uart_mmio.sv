// UART memory-mapped peripheral.
//
//   0x1000_0008: TX data, write-only
//   0x1000_000c: RX data, read-only
//   0x1000_0010: status, read-only (bit 0 = TX busy, bit 1 = RX available,
//                                    bit 2 = RX overrun)
// Reading RX data clears overrun. A concurrent arrival refills the buffer.
module uart_mmio #(
    parameter int CLK_FREQ_HZ = 50_000_000,
    parameter int BAUD_RATE   = 115_200
) (
    input  logic        clk,
    input  logic        reset,
    input  logic [31:0] addr,
    input  logic [31:0] write_data,
    input  logic        write_en,
    input  logic        read_en,
    input  logic        uart_rx,
    output logic        uart_tx,
    output logic [31:0] read_data
);

    localparam logic [31:0] UART_TX_ADDR     = 32'h1000_0008;
    localparam logic [31:0] UART_RX_ADDR     = 32'h1000_000c;
    localparam logic [31:0] UART_STATUS_ADDR = 32'h1000_0010;

    logic [7:0] rx_data;
    logic       rx_valid;
    logic [7:0] rx_data_q;
    logic       rx_available;
    logic       rx_overrun;
    logic       tx_busy;

    wire tx_write = write_en && (addr == UART_TX_ADDR) && !tx_busy;
    wire rx_read  = read_en && (addr == UART_RX_ADDR);

    uart_tx #(
        .CLK_FREQ_HZ(CLK_FREQ_HZ),
        .BAUD_RATE  (BAUD_RATE)
    ) tx_inst (
        .clk   (clk),
        .reset (reset),
        .data  (write_data[7:0]),
        .start (tx_write),
        .tx    (uart_tx),
        .busy  (tx_busy)
    );

    uart_rx #(
        .CLK_FREQ_HZ(CLK_FREQ_HZ),
        .BAUD_RATE  (BAUD_RATE)
    ) rx_inst (
        .clk        (clk),
        .reset      (reset),
        .rx         (uart_rx),
        .data       (rx_data),
        .data_valid (rx_valid)
    );

    always_ff @(posedge clk) begin
        if (reset) begin
            rx_data_q    <= 8'd0;
            rx_available <= 1'b0;
            rx_overrun   <= 1'b0;
            read_data    <= 32'd0;
        end else begin
            if (rx_read)
                rx_overrun <= 1'b0;
            else if (rx_valid && rx_available)
                rx_overrun <= 1'b1;

            if (rx_valid && (!rx_available || rx_read)) begin
                rx_data_q    <= rx_data;
                rx_available <= 1'b1;
            end else if (rx_read) begin
                rx_available <= 1'b0;
            end

            if (rx_read) begin
                read_data <= {24'd0, rx_data_q};
            end else if (read_en && (addr == UART_STATUS_ADDR)) begin
                read_data <= {29'd0, rx_overrun, rx_available, tx_busy};
            end
        end
    end

endmodule
