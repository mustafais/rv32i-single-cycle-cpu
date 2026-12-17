`timescale 1ns/1ps

// UART MMIO integration test.
//
// The production configuration is 50 MHz / 115200 baud.  This test uses the
// same RTL with a 1 MHz clock and 250 kbaud so that one UART bit is four clock
// cycles while retaining the integer clock-divider behavior.
module uart_tb;
    localparam int CLK_FREQ_HZ = 1_000_000;
    localparam int BAUD_RATE   = 250_000;
    // Explicit simulation periods avoid sub-nanosecond rounding with the
    // testbench timescale.  Their ratio still models 1 MHz / 250 kbaud.
    localparam time CLK_PERIOD = 1ns;
    localparam time BIT_PERIOD = 4ns;

    localparam logic [31:0] UART_TX_ADDR     = 32'h1000_0008;
    localparam logic [31:0] UART_RX_ADDR     = 32'h1000_000c;
    localparam logic [31:0] UART_STATUS_ADDR = 32'h1000_0010;

    logic clk = 1'b0;
    always #0.5 clk = ~clk;

    logic reset = 1'b1;
    logic [31:0] addr = '0;
    logic [31:0] write_data = '0;
    logic write_en = 1'b0;
    logic read_en = 1'b0;
    logic uart_rx = 1'b1;
    wire uart_tx;
    wire [31:0] read_data;

    uart_mmio #(
        .CLK_FREQ_HZ (CLK_FREQ_HZ),
        .BAUD_RATE   (BAUD_RATE)
    ) dut (.*);

    task automatic mmio_write(input logic [31:0] write_addr,
                               input logic [31:0] value);
        @(negedge clk);
        addr       = write_addr;
        write_data = value;
        write_en   = 1'b1;
        @(negedge clk);
        write_en   = 1'b0;
        addr       = '0;
        write_data = '0;
    endtask

    task automatic mmio_read(input logic [31:0] read_addr,
                              output logic [31:0] value);
        @(negedge clk);
        addr     = read_addr;
        read_en  = 1'b1;
        @(negedge clk);
        value    = read_data;
        read_en  = 1'b0;
        addr     = '0;
    endtask

    task automatic check(input string name, input logic actual,
                         input logic expected);
        if (actual !== expected)
            $fatal(1, "%s: got %b expected %b", name, actual, expected);
    endtask

    task automatic check_byte(input string name, input logic [7:0] actual,
                              input logic [7:0] expected);
        if (actual !== expected)
            $fatal(1, "%s: got %02h expected %02h", name, actual, expected);
    endtask

    task automatic send_uart_byte(input logic [7:0] value);
        integer bit_number;
        uart_rx = 1'b0; // start bit
        #(BIT_PERIOD);
        for (bit_number = 0; bit_number < 8; bit_number = bit_number + 1) begin
            uart_rx = value[bit_number];
            #(BIT_PERIOD);
        end
        uart_rx = 1'b1; // stop bit
        #(BIT_PERIOD);
    endtask

    task automatic check_uart_tx(input logic [7:0] expected);
        integer bit_number;
        // The line must be idle before the MMIO write starts a frame.
        check("TX idle", uart_tx, 1'b1);
        mmio_write(UART_TX_ADDR, {24'd0, expected});

        // A frame is: start, eight data bits LSB first, and stop.
        #(BIT_PERIOD / 2);
        check("TX start bit", uart_tx, 1'b0);
        for (bit_number = 0; bit_number < 8; bit_number = bit_number + 1) begin
            #(BIT_PERIOD);
            check($sformatf("TX data bit %0d", bit_number),
                  uart_tx, expected[bit_number]);
        end
        #(BIT_PERIOD);
        check("TX stop bit", uart_tx, 1'b1);
        #(BIT_PERIOD);
        check("TX complete", dut.tx_busy, 1'b0);
    endtask

    logic [31:0] status;
    logic [31:0] received;

    initial begin
        repeat (2) @(posedge clk);
        reset = 1'b0;

        // TX: verify 8N1 framing and that a write while busy is ignored.
        fork
            check_uart_tx(8'hA5);
            begin
                @(negedge clk);
                mmio_write(UART_TX_ADDR, 32'h0000_003C);
            end
        join
        mmio_read(UART_STATUS_ADDR, status);
        check("TX busy cleared", status[0], 1'b0);

        // RX: send a complete 8N1 frame and verify status, data, and clear.
        send_uart_byte(8'h3C);
        // Allow the synchronizer and stop-bit sample to complete before the
        // status read is issued.
        repeat (4) @(posedge clk);
        mmio_read(UART_STATUS_ADDR, status);
        check("RX available asserted", status[1], 1'b1);
        check("No overrun on first byte", status[2], 1'b0);
        send_uart_byte(8'h91);
        repeat (4) @(posedge clk);
        repeat (2) begin
            mmio_read(UART_STATUS_ADDR, status);
            check_byte("Unread byte and sticky overrun", status[7:0], 8'h06);
        end

        // Read the original byte on the edge MMIO accepts the next frame.
        fork
            send_uart_byte(8'hA7);
            begin
                @(posedge dut.rx_valid);
                mmio_read(UART_RX_ADDR, received);
            end
        join
        check_byte("RX data", received[7:0], 8'h3C);
        mmio_read(UART_STATUS_ADDR, status);
        check_byte("Refilled without overrun", status[7:0], 8'h02);
        mmio_read(UART_RX_ADDR, received);
        check_byte("Refill data", received[7:0], 8'hA7);
        mmio_read(UART_STATUS_ADDR, status);
        check("RX available cleared", status[1], 1'b0);

        $display("PASS: UART MMIO TX 8N1 framing, busy rejection, RX overrun, oldest-byte retention and simultaneous refill");
        $finish;
    end

    initial begin
        #(100 * BIT_PERIOD);
        $fatal(1, "UART test timeout");
    end
endmodule
