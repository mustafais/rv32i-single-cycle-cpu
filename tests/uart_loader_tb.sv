`timescale 1ns/1ps

module uart_loader_tb;
    localparam int IMEM_DEPTH = 2;
    localparam int DMEM_DEPTH = 2;
    localparam int ADDR_WIDTH = 1;

    logic clk = 1'b0;
    always #5 clk = ~clk;
    logic reset = 1'b1;
    logic [7:0] rx_data = 8'd0;
    logic rx_valid = 1'b0;
    wire prog_we;
    wire [ADDR_WIDTH-1:0] prog_addr;
    wire [31:0] prog_data;
    wire prog_data_select;
    wire done;
    logic [31:0] imem [0:IMEM_DEPTH-1];
    logic [31:0] dmem [0:DMEM_DEPTH-1];

    uart_loader #(.IMEM_DEPTH(IMEM_DEPTH), .DMEM_DEPTH(DMEM_DEPTH)) dut (.*);

    always @(posedge clk) begin
        if (prog_we)
            if (prog_data_select)
                dmem[prog_addr] <= prog_data;
            else
                imem[prog_addr] <= prog_data;
    end

    task automatic send_byte(input logic [7:0] value);
        @(negedge clk);
        rx_data  = value;
        rx_valid = 1'b1;
        @(negedge clk);
        rx_valid = 1'b0;
    endtask

    integer i;
    initial begin
        for (i = 0; i < IMEM_DEPTH; i = i + 1) imem[i] = 32'd0;
        for (i = 0; i < DMEM_DEPTH; i = i + 1) dmem[i] = 32'd0;

        repeat (2) @(posedge clk);
        reset = 1'b0;

        send_byte(8'h78); send_byte(8'h56); send_byte(8'h34); send_byte(8'h12);
        send_byte(8'hEF); send_byte(8'hCD); send_byte(8'hAB); send_byte(8'h90);
        send_byte(8'h01); send_byte(8'h23); send_byte(8'h45); send_byte(8'h67);
        send_byte(8'hA5); send_byte(8'hB6); send_byte(8'hC7); send_byte(8'hD8);

        @(posedge clk);
        if (!done) $fatal(1, "loader did not finish");
        if (imem[0] !== 32'h12345678 || imem[1] !== 32'h90ABCDEF ||
            dmem[0] !== 32'h67452301 || dmem[1] !== 32'hD8C7B6A5)
            $fatal(1, "little-endian word assembly/programming failed");

        // Extra bytes after the fixed-length image must not write memory.
        send_byte(8'h00); send_byte(8'h00); send_byte(8'h00); send_byte(8'h00);
        if (imem[0] !== 32'h12345678) $fatal(1, "loader accepted data after done");
        $display("PASS: UART loader IMEM/DMEM selection, little-endian assembly, BRAM writes and fixed length");
        $finish;
    end
endmodule
