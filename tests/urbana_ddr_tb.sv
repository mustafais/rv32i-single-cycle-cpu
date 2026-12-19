`timescale 1ns/1ps
// Drive the MIG pins through a transparent converter model. This checks
// the RTL connections and sequencing, not the vendor CDC implementation.
module urbana_ddr_tb;
    logic clk = 0;
    logic [3:0] buttons = 1;
    always #5 clk = !clk;
    CPU_urbana_top dut(.CLK_100MHZ(clk), .BTN(buttons), .SW(16'd0), .UART_RX(1'b1));
    initial #5000 $fatal(1, "Timeout");
    always @(negedge clk) begin
        #0.1;
        if (dut.mig_inst.sys_clk_i !== dut.clk_wiz_inst.clk_out2 ||
            dut.mig_inst.clk_ref_i !== dut.clk_wiz_inst.clk_out3 ||
            dut.axi_cdc.s_axi_aclk !== dut.clk_wiz_inst.clk_out1 ||
            dut.axi_cdc.m_axi_aclk !== dut.mig_inst.ui_clk)
            $fatal(1, "Clock routing");
    end
    initial begin
        force dut.mig_inst.s_axi_awready = 1;
        force dut.mig_inst.s_axi_wready = 1;
        force dut.mig_inst.s_axi_bvalid = 0;
        force dut.mig_inst.s_axi_bid = 0;
        force dut.mig_inst.s_axi_bresp = 0;
        force dut.mig_inst.s_axi_arready = 1;
        force dut.mig_inst.s_axi_rvalid = 0;
        force dut.mig_inst.s_axi_rid = 0;
        force dut.mig_inst.s_axi_rresp = 0;
        force dut.mig_inst.s_axi_rlast = 1;
        force dut.mig_inst.s_axi_rdata = 64'h0000002a_deadbeef;
        repeat (3) @(negedge dut.cpu_clk);
        buttons = 0;
        wait (dut.cpu_axi_resetn && dut.ui_axi_resetn);
        @(negedge dut.cpu_clk);
        dut.cpu_inst.imem_1.memory[0] = 32'h800000b7; // lui x1,0x80000
        dut.cpu_inst.imem_1.memory[1] = 32'h02a00113; // addi x2,x0,42
        dut.cpu_inst.imem_1.memory[2] = 32'h0020a223; // sw x2,4(x1)
        dut.cpu_inst.imem_1.memory[3] = 32'h0040a183; // lw x3,4(x1)
        dut.cpu_inst.imem_1.memory[4] = 32'h0000006f;
        force dut.loader_done = 1;
        wait (dut.ddr_req_valid);
        repeat (3) begin
            @(negedge dut.cpu_clk);
            if (dut.ddr_req_ready !== 0 || dut.mig_inst.s_axi_awvalid !== 0)
                $fatal(1, "Access before calibration");
        end
        dut.mig_inst.calibrated = 1;
        wait (dut.mig_inst.s_axi_awvalid && dut.mig_inst.s_axi_wvalid);
        @(negedge dut.cpu_clk);
        if (dut.mig_inst.s_axi_awaddr !== 0 || dut.mig_inst.s_axi_wstrb !== 8'hf0 ||
            dut.mig_inst.s_axi_wdata[63:32] !== 42) $fatal(1, "DDR store");
        wait (dut.mig_inst.s_axi_bready);
        force dut.mig_inst.s_axi_bvalid = 1;
        @(negedge dut.cpu_clk);
        @(negedge dut.cpu_clk);
        force dut.mig_inst.s_axi_bvalid = 0;
        wait (dut.mig_inst.s_axi_arvalid);
        if (dut.mig_inst.s_axi_araddr !== 0) $fatal(1, "DDR load address");
        wait (dut.mig_inst.s_axi_rready);
        force dut.mig_inst.s_axi_rvalid = 1;
        repeat (2) @(negedge dut.cpu_clk);
        force dut.mig_inst.s_axi_rvalid = 0;
        wait (dut.cpu_inst.register_1.regs[3] == 42);
        buttons = 1;
        #1;
        if (dut.axi_cdc.s_axi_aresetn || dut.axi_cdc.m_axi_aresetn ||
            dut.mig_inst.aresetn || !dut.mig_inst.sys_rst) $fatal(1,"Reset routing");
        $display("PASS: Urbana DDR clocks, reset, calibration and CPU store/load");
        $finish;
    end
endmodule
