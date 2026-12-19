`timescale 1ns/1ps
module ddr3_bridge_tb;
    logic clk = 0;
    logic reset = 0;
    logic init_calib_complete = 0;
    logic req_valid = 0;
    wire req_ready;
    logic [31:0] req_addr = 0;
    logic req_write = 0;
    logic [31:0] req_wdata = 0;
    logic [2:0] req_funct3 = 0;
    wire resp_valid;
    logic resp_ready = 0;
    wire [31:0] resp_rdata;
    wire resp_error;
    wire [3:0] m_axi_awid;
    wire [26:0] m_axi_awaddr;
    wire [7:0] m_axi_awlen;
    wire [2:0] m_axi_awsize;
    wire [1:0] m_axi_awburst;
    wire m_axi_awlock;
    wire [3:0] m_axi_awcache;
    wire [2:0] m_axi_awprot;
    wire [3:0] m_axi_awqos;
    wire m_axi_awvalid;
    logic m_axi_awready = 0;
    wire [63:0] m_axi_wdata;
    wire [7:0] m_axi_wstrb;
    wire m_axi_wlast;
    wire m_axi_wvalid;
    logic m_axi_wready = 0;
    logic [3:0] m_axi_bid = 0;
    logic [1:0] m_axi_bresp = 0;
    logic m_axi_bvalid = 0;
    wire m_axi_bready;
    wire [3:0] m_axi_arid;
    wire [26:0] m_axi_araddr;
    wire [7:0] m_axi_arlen;
    wire [2:0] m_axi_arsize;
    wire [1:0] m_axi_arburst;
    wire m_axi_arlock;
    wire [3:0] m_axi_arcache;
    wire [2:0] m_axi_arprot;
    wire [3:0] m_axi_arqos;
    wire m_axi_arvalid;
    logic m_axi_arready = 0;
    logic [3:0] m_axi_rid = 0;
    logic [63:0] m_axi_rdata = 0;
    logic [1:0] m_axi_rresp = 0;
    logic m_axi_rlast = 0;
    logic m_axi_rvalid = 0;
    wire m_axi_rready;
    ddr3_bridge dut (.*);
    always #5 clk = ~clk;
    initial #30000 $fatal(1, "Timeout");
    localparam logic [31:0] BASE = 32'h8000_0000;
    localparam logic [63:0] BEAT = 64'h80fe_7f01_ffff_1234;

    task automatic tick;
        @(negedge clk);
    endtask

    task automatic issue(input logic wr, input logic [31:0] addr, input logic [2:0] size);
        if (req_ready !== 1) $fatal(1, "Not ready");
        req_valid = 1;
        req_addr = addr;
        req_write = wr;
        req_funct3 = size;
        req_wdata = 32'hdead_beef;
        tick();
        req_valid = 0;
        req_addr = 'x;
        req_wdata = 'x;
        req_funct3 = 'x;
        req_write = 'x;
    endtask

    task automatic consume(input logic [31:0] expected, input logic err);
        repeat (3) begin
            if ({resp_valid,resp_error,resp_rdata} !== {1'b1,err,expected} ||
                {req_ready,m_axi_arvalid,m_axi_awvalid,m_axi_wvalid} !== 0)
                $fatal(1, "Bad response %h err=%b expected %h err=%b",resp_rdata,resp_error,expected,err);
            tick();
        end
        resp_ready = 1;
        tick();
        resp_ready = 0;
        if (resp_valid !== 0 || req_ready !== 1) $fatal(1, "Response replay");
    endtask

    task automatic load(input logic [31:0] addr, input logic [2:0] size,
                        input logic [31:0] expected, input logic err);
        issue(0,addr,size);
        repeat (3) begin
            if (m_axi_arvalid !== 1 || m_axi_araddr !== {addr[26:3],3'b0} ||
                m_axi_arsize !== 3 || m_axi_arburst !== 1 || m_axi_arlen !== 0 ||
                m_axi_arid !== 0 || resp_valid || req_ready)
                $fatal(1, "AR mismatch");
            tick();
        end
        m_axi_arready = 1;
        tick();
        m_axi_arready = 0;
        repeat (2) begin
            if (m_axi_arvalid || !m_axi_rready || resp_valid) $fatal(1, "Early read");
            tick();
        end
        m_axi_rvalid = 1;
        m_axi_rlast = 1;
        m_axi_rdata = BEAT;
        m_axi_rresp = err ? 2 : 0;
        tick();
        m_axi_rvalid = 0;
        m_axi_rdata = 'x;
        consume(expected,err);
    endtask

    task automatic store(input logic [2:0] lane, input logic [2:0] size,
                         input logic [7:0] mask, input logic [63:0] data,
                         input integer ordering, input logic err);
        issue(1,BASE+32'h120+lane,size);
        for (integer n = 0; n <= 3; n++) begin
            m_axi_awready = n >= (ordering == 1 ? 3 : 1);
            m_axi_wready = n >= (ordering == 2 ? 3 : 1);
            if (m_axi_awvalid !== (n <= (ordering == 1 ? 3 : 1)) ||
                m_axi_wvalid !== (n <= (ordering == 2 ? 3 : 1)) ||
                m_axi_awaddr !== 27'h120 || m_axi_awsize !== 3 ||
                m_axi_awburst !== 1 || m_axi_awlen !== 0 || m_axi_awid !== 0 ||
                m_axi_wstrb !== mask || m_axi_wdata !== data || !m_axi_wlast ||
                resp_valid || req_ready) $fatal(1, "Write mismatch lane %d cycle %d",lane,n);
            tick();
        end
        m_axi_awready = 0;
        m_axi_wready = 0;
        if (!m_axi_bready || resp_valid) $fatal(1, "Expected B wait");
        m_axi_bvalid = 1;
        m_axi_bresp = err ? 2 : 0;
        tick();
        m_axi_bvalid = 0;
        consume(0,err);
    endtask

    initial begin
        reset = 1;
        tick();
        reset = 0;
        req_valid = 1;
        repeat (3) begin
            tick();
            if (req_ready || m_axi_arvalid || m_axi_awvalid) $fatal(1, "Before calibration");
        end
        req_valid = 0;
        init_calib_complete = 1;
        tick();
        load(BASE,2,32'hffff1234,0);
        load(32'h87ff_fffc,2,32'h80fe7f01,0);
        load(BASE+7,0,32'hffffff80,0);
        load(BASE+6,4,32'hfe,0);
        load(BASE+6,1,32'hffff80fe,0);
        load(BASE+2,5,32'hffff,0);
        load(BASE,2,0,1);
        for (integer i=0; i<8; i++)
            store(i,0,8'h01<<i,{8{8'hef}},i%3,0);
        for (integer i=0; i<8; i+=2)
            store(i,1,8'h03<<i,{4{16'hbeef}},i%3,0);
        store(0,2,8'h0f,{2{32'hdeadbeef}},1,0);
        store(4,2,8'hf0,{2{32'hdeadbeef}},2,1);
        issue(1,BASE+7,1); consume(0,1);
        issue(0,BASE+2,2); consume(0,1);
        issue(0,32'h88000000,2); consume(0,1);
        issue(1,32'h10000000,2); consume(0,1);
        issue(1,BASE,4); consume(0,1);
        $display("PASS: DDR3 AXI lanes, address range, independent AW/W, backpressure and errors");
        $finish;
    end
endmodule
