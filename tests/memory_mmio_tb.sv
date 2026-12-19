`timescale 1ns/1ps
module memory_mmio_tb;
    logic clk = 0, reset = 1;
    always #5 clk = ~clk;
    logic [31:0] dmem_addr = 0, dmem_write_data = 0;
    logic dmem_read_en = 0, dmem_write_en = 0;
    wire dmem_req_ready, dmem_resp_valid;
    logic [2:0] dmem_funct3 = 2;
    logic mem_prog_we = 0, mem_prog_data_select = 0;
    logic [2:0] mem_prog_addr = 0;
    logic [31:0] mem_prog_data = 0;
    logic [15:0] SW = 16'h8123;
    logic uart_rx = 1;
    wire uart_tx;
    wire [15:0] LED;
    wire [31:0] dmem_read_data;
    wire ddr_req_valid, ddr_req_write, ddr_resp_ready, dmem_resp_error;
    wire [31:0] ddr_req_addr, ddr_req_wdata;
    wire [2:0] ddr_req_funct3;
    logic ddr_req_ready = 0, ddr_resp_valid = 0, ddr_resp_error = 0;
    logic [31:0] ddr_resp_rdata = 0;
    memory_bus #(.DMEM_DEPTH(8)) dut (.*);

    localparam logic [31:0] BASE = 32'h1000_0000;

    task automatic access_bus(input logic wr, input logic [31:0] addr,
                              input logic [2:0] size, input logic [31:0] value);
        dmem_addr = addr;
        dmem_write_en = wr;
        dmem_read_en = !wr;
        dmem_write_data = wr ? value : 0;
        dmem_funct3 = size;
        @(posedge clk);
        if (ddr_req_valid !== 0 || dmem_req_ready !== 1)
            $fatal(1, "Local transaction misrouted at %h", addr);
        if (addr >= BASE && dut.dmem.req_valid !== 0)
            $fatal(1, "Peripheral access reached RAM at %h", addr);
        @(negedge clk);
        if (!wr && dmem_read_data !== value)
            $fatal(1, "Read %h: expected %h got %h", addr, value, dmem_read_data);
    endtask

    task automatic access_ddr(input logic wr, input logic [31:0] addr);
        dmem_addr = addr;
        dmem_write_en = wr;
        dmem_read_en = !wr;
        dmem_funct3 = 0;
        dmem_write_data = 32'hac;
        repeat (2) begin
            @(posedge clk);
            if (ddr_req_valid !== 1 || dmem_req_ready !== 0 || dut.dmem.req_valid ||
                ddr_req_addr !== addr || ddr_req_write !== wr ||
                ddr_req_wdata !== 32'hac || ddr_req_funct3 !== 0)
                $fatal(1, "DDR request under backpressure");
            @(negedge clk);
        end
        ddr_req_ready = 1;
        @(posedge clk);
        if (!dmem_req_ready || !ddr_req_valid) $fatal(1, "DDR acceptance");
        @(negedge clk);
        // Present a younger LED store while DDR is outstanding.
        dmem_addr = BASE;
        dmem_write_en = 1;
        dmem_read_en = 0;
        repeat (3) begin
            @(posedge clk);
            if (dmem_req_ready || dmem_resp_valid || ddr_req_valid ||
                !ddr_resp_ready || dut.mmio_write_en || dut.dmem.req_valid)
                $fatal(1, "DDR request overtaken or repeated");
            @(negedge clk);
        end
        ddr_resp_valid = 1;
        ddr_resp_error = wr;
        ddr_resp_rdata = wr ? 0 : 32'hffffffac;
        @(posedge clk);
        if (!dmem_resp_valid || !ddr_resp_ready || dmem_resp_error !== wr ||
            dmem_read_data !== ddr_resp_rdata || !dmem_req_ready || !dut.mmio_write_en)
            $fatal(1, "DDR response or same-cycle handoff lost");
        @(negedge clk);
        ddr_resp_valid = 0;
        ddr_req_ready = 0;
        dmem_write_en = 0;
        if (LED !== 16'hac || !dmem_resp_valid || ddr_resp_ready || dmem_resp_error)
            $fatal(1, "MMIO response after DDR");
    endtask

    initial begin
        @(negedge clk);
        reset = 0;
        access_bus(0, BASE + 32, 2, 0);
        access_bus(1, BASE + 32, 2, 32'hffffffff); // counter is read-only
        access_bus(0, BASE + 32, 2, 2);
        access_bus(1, 0, 2, 32'h12345678);
        access_bus(1, BASE, 2, 32'hffffabcd);
        access_bus(0, 0, 2, 32'h12345678);
        access_bus(0, BASE, 2, 32'habcd);
        access_bus(1, 1, 0, 32'hee);
        access_bus(1, BASE + 4, 2, 0); // switches are read-only
        access_bus(0, BASE + 4, 2, 32'h8123);
        access_bus(0, 0, 2, 32'h1234ee78);
        access_bus(0, BASE + 16, 2, 0);
        access_bus(1, BASE + 8, 0, 32'h55);
        access_bus(0, BASE + 16, 2, 1); // TX busy
        access_bus(0, BASE + 12, 2, 0);
        access_bus(1, BASE + 20, 2, 32'hffffffff);
        access_bus(0, BASE + 20, 2, 0);
        access_bus(0, BASE, 2, 32'habcd);
        if (LED !== 16'habcd) $fatal(1, "Unrelated transaction changed LED");
        access_bus(0, 32'h7fff_ffff, 2, 0);
        access_ddr(0, 32'h8000_0000);
        access_ddr(1, 32'h87ff_ffff);
        access_bus(0, 32'h8800_0000, 2, 0);
        access_bus(0, 0, 2, 32'h1234ee78);
        $display("PASS: DDR decode, stalled requests, response routing and errors");
        $display("PASS: RAM/MMIO isolation and registered peripheral responses");
        $finish;
    end
endmodule
