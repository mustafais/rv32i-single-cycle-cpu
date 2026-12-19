`timescale 1ns/1ps
module memory_handshake_tb #(
    parameter int READ_LATENCY = 1,
    parameter int WRITE_LATENCY = 1
);
    logic clk = 0, reset = 1, prog_we = 1;
    logic prog_addr = 0;
    logic [31:0] prog_data = 32'h12345678;
    logic req_valid = 0, req_write = 0, resp_ready = 0;
    logic [31:0] req_addr = 0, req_wdata = 32'hdeadbeef;
    logic [2:0] req_funct3 = 3'b010;
    wire req_ready, resp_valid;
    wire [31:0] resp_rdata;
    always #5 clk = ~clk;
    MEM #(.DEPTH(2), .READ_LATENCY(READ_LATENCY), .WRITE_LATENCY(WRITE_LATENCY)) dut (.*);

    // Called at the falling edge after acceptance.
    task automatic check_delay(input integer latency);
        repeat (latency - 1) begin
            if ({req_ready, resp_valid} !== 2'b00) $fatal(1, "Early response or ready");
            @(negedge clk);
        end
        if (resp_valid !== 1) $fatal(1, "Late response");
    endtask

    task automatic check_store(input logic [2:0] size, input logic [1:0] offset,
                               input logic [31:0] data, input logic [3:0] lanes,
                               input logic [31:0] expected);
        req_valid = 1;
        req_write = 1;
        req_addr = {30'd0, offset};
        req_funct3 = size;
        req_wdata = data;
        resp_ready = 0;
        @(posedge clk);
        if (req_ready !== 1 || dut.byte_we !== lanes)
            $fatal(1, "Wrong store mask: expected %b got %b", lanes, dut.byte_we);
        @(negedge clk);
        req_valid = 0;
        check_delay(WRITE_LATENCY);
        repeat (2) begin
            if (dut.byte_we !== 0 || resp_valid !== 1 || req_ready !== 0)
                $fatal(1, "Store repeated or acknowledgement lost");
            @(negedge clk);
        end
        resp_ready = 1;
        req_valid = 1;
        req_write = 0;
        req_addr = 0;
        req_funct3 = 3'b010;
        @(negedge clk);
        req_valid = 0;
        check_delay(READ_LATENCY);
        if (resp_rdata !== expected)
            $fatal(1, "Store mask %b: expected %h got %h", lanes, expected, resp_rdata);
        @(negedge clk);
    endtask

    initial begin
        @(negedge clk);
        if ({req_ready, resp_valid} !== 2'b00) $fatal(1, "Reset");
        reset = 0;
        prog_we = 0;
        req_valid = 1;
        @(negedge clk);
        req_write = 1;
        check_delay(READ_LATENCY);
        repeat (3) begin
            if ({req_ready, resp_valid} !== 2'b01 || resp_rdata !== prog_data)
                $fatal(1, "Load response not held");
            if (dut.memory[0] !== prog_data) $fatal(1, "Unaccepted store");
            @(negedge clk);
        end
        resp_ready = 1;
        @(negedge clk);
        req_valid = 0;
        check_delay(WRITE_LATENCY);
        if (resp_valid !== 1 || dut.memory[0] !== req_wdata)
            $fatal(1, "Missing store or acknowledgement");
        req_write = 0;
        req_valid = 1;
        @(negedge clk);
        req_valid = 0;
        check_delay(READ_LATENCY);
        if (resp_valid !== 1 || resp_rdata !== req_wdata) $fatal(1, "Readback");
        req_valid = 0;
        @(negedge clk);
        if (resp_valid !== 0) $fatal(1, "Extra response");
        check_store(0, 0, 32'hffff0011, 4'b0001, 32'hdeadbe11);
        check_store(0, 1, 32'hffff0022, 4'b0010, 32'hdead2211);
        check_store(0, 2, 32'hffff0033, 4'b0100, 32'hde332211);
        check_store(0, 3, 32'hffff0044, 4'b1000, 32'h44332211);
        check_store(1, 0, 32'hffffabcd, 4'b0011, 32'h4433abcd);
        check_store(1, 2, 32'hffff9876, 4'b1100, 32'h9876abcd);
        check_store(2, 0, 32'hcafebabe, 4'b1111, 32'hcafebabe);
        // Reset cancels an outstanding response without clearing BRAM.
        req_valid = 1;
        resp_ready = 0;
        @(negedge clk);
        reset = 1;
        req_valid = 0;
        @(negedge clk);
        reset = 0;
        repeat (READ_LATENCY + 1) begin
            @(negedge clk);
            if ({req_ready, resp_valid} !== 2'b10) $fatal(1, "Stale response");
        end
        $display("PASS: RAM handshake read=%0d write=%0d", READ_LATENCY, WRITE_LATENCY);
        $finish;
    end
endmodule
