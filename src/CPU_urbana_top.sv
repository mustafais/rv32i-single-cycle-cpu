// Urbana FPGA wrapper for the CPU core.
//
// The wrapper receives a fixed-size instruction image over UART during
// startup, while keeping the CPU in reset.
module CPU_urbana_top (
    input  logic        CLK_100MHZ,
    input  logic [15:0] SW,
    input  logic [3:0]  BTN,
    output logic [15:0] LED,
    input  logic        UART_RX,
    output logic        UART_TX,
    inout wire [15:0] ddr3_dq,
    inout wire [1:0] ddr3_dqs_p,
    inout wire [1:0] ddr3_dqs_n,
    output wire [12:0] ddr3_addr,
    output wire [2:0] ddr3_ba,
    output wire ddr3_ras_n,
    output wire ddr3_cas_n,
    output wire ddr3_we_n,
    output wire ddr3_reset_n,
    output wire [0:0] ddr3_ck_p,
    output wire [0:0] ddr3_ck_n,
    output wire [0:0] ddr3_cke,
    output wire [1:0] ddr3_dm,
    output wire [0:0] ddr3_odt
);

    logic cpu_clk;
    logic clk_locked;

    wire mig_sys_clk, mig_ref_clk, ui_clk, ui_clk_sync_rst;
    wire init_calib_complete;
    wire board_reset = BTN[0] || !clk_locked;

    // 100 MHz input: 50 MHz CPU, 333.333 MHz system, 200 MHz reference.
    clk_wiz_0 clk_wiz_inst (
        .clk_in1  (CLK_100MHZ),
        .reset    (BTN[0]),
        .clk_out1 (cpu_clk),
        .clk_out2 (mig_sys_clk),
        .clk_out3 (mig_ref_clk),
        .locked   (clk_locked)
    );

    // Asynchronously assert reset, but synchronously deassert it.  The
    // ASYNC_REG attribute lets Vivado place these flops as a reset
    // synchronizer.
    (* ASYNC_REG = "TRUE" *) logic [1:0] reset_sync = 2'b11;
    always_ff @(posedge cpu_clk or posedge board_reset) begin
        if (board_reset)
            reset_sync <= 2'b11;
        else
            reset_sync <= {reset_sync[0], 1'b0};
    end

    logic reset_synchronized;
    assign reset_synchronized = reset_sync[1];

    localparam int MEMORY_DEPTH = 4096;
    localparam int MEMORY_ADDR_WIDTH = $clog2(MEMORY_DEPTH);

    logic [7:0] loader_rx_data;
    logic       loader_rx_valid;
    logic       loader_prog_we;
    logic [MEMORY_ADDR_WIDTH-1:0] loader_prog_addr;
    logic [31:0] loader_prog_data;
    logic       loader_prog_data_select;
    logic       loader_done;
    logic       cpu_reset;

    logic [31:0] imem_addr;
    logic [31:0] dmem_read_data;
    logic [31:0] dmem_addr;
    logic [31:0] dmem_write_data;
    logic        dmem_write_en;
    logic        dmem_req_ready, dmem_resp_valid;
    logic        dmem_read_en;
    logic [2:0]  dmem_funct3;
    logic [31:0] imem_value;

    // The loader has its own receiver so it can consume the upload while the
    // CPU-side UART MMIO block is held in reset.
    uart_rx #(
        .CLK_FREQ_HZ (50_000_000),
        .BAUD_RATE   (115_200)
    ) loader_uart_rx (
        .clk        (cpu_clk),
        .reset      (reset_synchronized),
        .rx         (UART_RX),
        .data       (loader_rx_data),
        .data_valid (loader_rx_valid)
    );

    uart_loader #(
        .IMEM_DEPTH (MEMORY_DEPTH),
        .DMEM_DEPTH (MEMORY_DEPTH),
        .ADDR_WIDTH (MEMORY_ADDR_WIDTH)
    ) instruction_loader (
        .clk       (cpu_clk),
        .reset     (reset_synchronized),
        .rx_data   (loader_rx_data),
        .rx_valid  (loader_rx_valid),
        .prog_we   (loader_prog_we),
        .prog_addr (loader_prog_addr),
        .prog_data (loader_prog_data),
        .prog_data_select (loader_prog_data_select),
        .done      (loader_done)
    );

    // Reset both converter domains together, then release on each local
    // clock. MIG sys_rst must not depend on its own UI reset or calibration.
    wire axi_reset = board_reset || ui_clk_sync_rst;
    (* ASYNC_REG = "TRUE" *) logic [15:0] cpu_release = '0, ui_release = '0;
    always_ff @(posedge cpu_clk or posedge axi_reset) begin
        if (axi_reset) cpu_release <= '0;
        else cpu_release <= {cpu_release[14:0], 1'b1};
    end
    always_ff @(posedge ui_clk or posedge axi_reset) begin
        if (axi_reset) ui_release <= '0;
        else ui_release <= {ui_release[14:0], 1'b1};
    end
    wire cpu_axi_resetn = cpu_release[15];
    wire ui_axi_resetn = ui_release[15];

    // Only status crosses directly; all payloads cross via AXI.
    (* ASYNC_REG = "TRUE" *) logic [1:0] calib_sync;
    always_ff @(posedge cpu_clk) begin
        if (!cpu_axi_resetn) calib_sync <= 0;
        else calib_sync <= {calib_sync[0], init_calib_complete};
    end

    assign cpu_reset = reset_synchronized || !loader_done || !cpu_axi_resetn;

    CPU cpu_inst (
        .clk                   (cpu_clk),
        .reset                 (cpu_reset),
        .imem_addr             (imem_addr),
        .mem_prog_we           (loader_prog_we),
        .mem_prog_data_select  (loader_prog_data_select),
        .mem_prog_addr         (loader_prog_addr),
        .mem_prog_data         (loader_prog_data),
        .dmem_req_ready         (dmem_req_ready),
        .dmem_resp_valid        (dmem_resp_valid),
        .dmem_addr              (dmem_addr),
        .dmem_write_data        (dmem_write_data),
        .dmem_write_en          (dmem_write_en),
        .dmem_read_en           (dmem_read_en),
        .dmem_funct3            (dmem_funct3),
        .dmem_read_data         (dmem_read_data),
        .imem_value             (imem_value)
    );

    // Synchronize each independent slide switch before MMIO samples it.
    (* ASYNC_REG = "TRUE" *)
    logic [15:0] sw_meta, sw_sync;
    always_ff @(posedge cpu_clk) begin
        sw_meta <= SW;
        sw_sync <= sw_meta;
    end

    // LED and SW are memory-mapped peripherals owned by memory_bus.
    localparam logic [31:0] DDR_BASE = 32'h8000_0000;
    wire ddr_req_valid, ddr_req_ready, ddr_req_write;
    wire [31:0] ddr_req_addr, ddr_req_wdata, ddr_resp_rdata;
    wire [2:0] ddr_req_funct3;
    wire ddr_resp_valid, ddr_resp_ready, ddr_resp_error;
    memory_bus #(.DDR_ENABLE(1'b1), .DDR_BASE(DDR_BASE)) dmem_bus (
        .ddr_req_valid(ddr_req_valid),
        .ddr_req_ready(ddr_req_ready),
        .ddr_req_addr(ddr_req_addr),
        .ddr_req_write(ddr_req_write),
        .ddr_req_wdata(ddr_req_wdata),
        .ddr_req_funct3(ddr_req_funct3),
        .ddr_resp_valid(ddr_resp_valid),
        .ddr_resp_ready(ddr_resp_ready),
        .ddr_resp_rdata(ddr_resp_rdata),
        .ddr_resp_error(ddr_resp_error),
        .dmem_resp_error(), // CPU currently has no access-fault input.
        .clk                   (cpu_clk),
        .reset                 (cpu_reset),
        .dmem_req_ready         (dmem_req_ready),
        .dmem_resp_valid        (dmem_resp_valid),
        .dmem_addr             (dmem_addr),
        .dmem_write_data       (dmem_write_data),
        .dmem_write_en         (dmem_write_en),
        .dmem_read_en          (dmem_read_en),
        .dmem_funct3          (dmem_funct3),
        .mem_prog_we           (loader_prog_we),
        .mem_prog_data_select  (loader_prog_data_select),
        .mem_prog_addr         (loader_prog_addr),
        .mem_prog_data         (loader_prog_data),
        .SW                    (sw_sync),
        .uart_rx               (UART_RX),
        .LED                   (LED),
        .uart_tx               (UART_TX),
        .dmem_read_data        (dmem_read_data)
    );

    // AXI4: 27-bit byte addresses, 64-bit data, 4-bit IDs.
    wire [3:0] cpu_axi_awid, ui_axi_awid;
    wire [26:0] cpu_axi_awaddr, ui_axi_awaddr;
    wire [7:0] cpu_axi_awlen, ui_axi_awlen;
    wire [2:0] cpu_axi_awsize, ui_axi_awsize;
    wire [1:0] cpu_axi_awburst, ui_axi_awburst;
    wire cpu_axi_awlock, ui_axi_awlock;
    wire [3:0] cpu_axi_awcache, ui_axi_awcache;
    wire [2:0] cpu_axi_awprot, ui_axi_awprot;
    wire [3:0] cpu_axi_awqos, ui_axi_awqos;
    wire cpu_axi_awvalid, ui_axi_awvalid;
    wire cpu_axi_awready, ui_axi_awready;
    wire [63:0] cpu_axi_wdata, ui_axi_wdata;
    wire [7:0] cpu_axi_wstrb, ui_axi_wstrb;
    wire cpu_axi_wlast, ui_axi_wlast;
    wire cpu_axi_wvalid, ui_axi_wvalid;
    wire cpu_axi_wready, ui_axi_wready;
    wire cpu_axi_bready, ui_axi_bready;
    wire [3:0] cpu_axi_bid, ui_axi_bid;
    wire [1:0] cpu_axi_bresp, ui_axi_bresp;
    wire cpu_axi_bvalid, ui_axi_bvalid;
    wire [3:0] cpu_axi_arid, ui_axi_arid;
    wire [26:0] cpu_axi_araddr, ui_axi_araddr;
    wire [7:0] cpu_axi_arlen, ui_axi_arlen;
    wire [2:0] cpu_axi_arsize, ui_axi_arsize;
    wire [1:0] cpu_axi_arburst, ui_axi_arburst;
    wire cpu_axi_arlock, ui_axi_arlock;
    wire [3:0] cpu_axi_arcache, ui_axi_arcache;
    wire [2:0] cpu_axi_arprot, ui_axi_arprot;
    wire [3:0] cpu_axi_arqos, ui_axi_arqos;
    wire cpu_axi_arvalid, ui_axi_arvalid;
    wire cpu_axi_arready, ui_axi_arready;
    wire cpu_axi_rready, ui_axi_rready;
    wire [3:0] cpu_axi_rid, ui_axi_rid;
    wire [63:0] cpu_axi_rdata, ui_axi_rdata;
    wire [1:0] cpu_axi_rresp, ui_axi_rresp;
    wire cpu_axi_rlast, ui_axi_rlast;
    wire cpu_axi_rvalid, ui_axi_rvalid;

    ddr3_bridge #(.DDR_BASE(DDR_BASE)) bridge_inst (
        .clk(cpu_clk),
        .reset(!cpu_axi_resetn),
        .init_calib_complete(calib_sync[1]),
        .req_valid(ddr_req_valid),
        .req_ready(ddr_req_ready),
        .req_addr(ddr_req_addr),
        .req_write(ddr_req_write),
        .req_wdata(ddr_req_wdata),
        .req_funct3(ddr_req_funct3),
        .resp_valid(ddr_resp_valid),
        .resp_ready(ddr_resp_ready),
        .resp_rdata(ddr_resp_rdata),
        .resp_error(ddr_resp_error),
        .m_axi_awid(cpu_axi_awid),
        .m_axi_awaddr(cpu_axi_awaddr),
        .m_axi_awlen(cpu_axi_awlen),
        .m_axi_awsize(cpu_axi_awsize),
        .m_axi_awburst(cpu_axi_awburst),
        .m_axi_awlock(cpu_axi_awlock),
        .m_axi_awcache(cpu_axi_awcache),
        .m_axi_awprot(cpu_axi_awprot),
        .m_axi_awqos(cpu_axi_awqos),
        .m_axi_awvalid(cpu_axi_awvalid),
        .m_axi_awready(cpu_axi_awready),
        .m_axi_wdata(cpu_axi_wdata),
        .m_axi_wstrb(cpu_axi_wstrb),
        .m_axi_wlast(cpu_axi_wlast),
        .m_axi_wvalid(cpu_axi_wvalid),
        .m_axi_wready(cpu_axi_wready),
        .m_axi_bready(cpu_axi_bready),
        .m_axi_bid(cpu_axi_bid),
        .m_axi_bresp(cpu_axi_bresp),
        .m_axi_bvalid(cpu_axi_bvalid),
        .m_axi_arid(cpu_axi_arid),
        .m_axi_araddr(cpu_axi_araddr),
        .m_axi_arlen(cpu_axi_arlen),
        .m_axi_arsize(cpu_axi_arsize),
        .m_axi_arburst(cpu_axi_arburst),
        .m_axi_arlock(cpu_axi_arlock),
        .m_axi_arcache(cpu_axi_arcache),
        .m_axi_arprot(cpu_axi_arprot),
        .m_axi_arqos(cpu_axi_arqos),
        .m_axi_arvalid(cpu_axi_arvalid),
        .m_axi_arready(cpu_axi_arready),
        .m_axi_rready(cpu_axi_rready),
        .m_axi_rid(cpu_axi_rid),
        .m_axi_rdata(cpu_axi_rdata),
        .m_axi_rresp(cpu_axi_rresp),
        .m_axi_rlast(cpu_axi_rlast),
        .m_axi_rvalid(cpu_axi_rvalid)
    );

    axi_clock_converter_0 axi_cdc (
        .s_axi_aclk(cpu_clk),
        .s_axi_aresetn(cpu_axi_resetn),
        .m_axi_aclk(ui_clk),
        .m_axi_aresetn(ui_axi_resetn),
        .s_axi_awid(cpu_axi_awid),
        .s_axi_awaddr(cpu_axi_awaddr),
        .s_axi_awlen(cpu_axi_awlen),
        .s_axi_awsize(cpu_axi_awsize),
        .s_axi_awburst(cpu_axi_awburst),
        .s_axi_awlock(cpu_axi_awlock),
        .s_axi_awcache(cpu_axi_awcache),
        .s_axi_awprot(cpu_axi_awprot),
        .s_axi_awqos(cpu_axi_awqos),
        .s_axi_awvalid(cpu_axi_awvalid),
        .s_axi_awready(cpu_axi_awready),
        .s_axi_wdata(cpu_axi_wdata),
        .s_axi_wstrb(cpu_axi_wstrb),
        .s_axi_wlast(cpu_axi_wlast),
        .s_axi_wvalid(cpu_axi_wvalid),
        .s_axi_wready(cpu_axi_wready),
        .s_axi_bready(cpu_axi_bready),
        .s_axi_bid(cpu_axi_bid),
        .s_axi_bresp(cpu_axi_bresp),
        .s_axi_bvalid(cpu_axi_bvalid),
        .s_axi_arid(cpu_axi_arid),
        .s_axi_araddr(cpu_axi_araddr),
        .s_axi_arlen(cpu_axi_arlen),
        .s_axi_arsize(cpu_axi_arsize),
        .s_axi_arburst(cpu_axi_arburst),
        .s_axi_arlock(cpu_axi_arlock),
        .s_axi_arcache(cpu_axi_arcache),
        .s_axi_arprot(cpu_axi_arprot),
        .s_axi_arqos(cpu_axi_arqos),
        .s_axi_arvalid(cpu_axi_arvalid),
        .s_axi_arready(cpu_axi_arready),
        .s_axi_rready(cpu_axi_rready),
        .s_axi_rid(cpu_axi_rid),
        .s_axi_rdata(cpu_axi_rdata),
        .s_axi_rresp(cpu_axi_rresp),
        .s_axi_rlast(cpu_axi_rlast),
        .s_axi_rvalid(cpu_axi_rvalid),
        .m_axi_awid(ui_axi_awid),
        .m_axi_awaddr(ui_axi_awaddr),
        .m_axi_awlen(ui_axi_awlen),
        .m_axi_awsize(ui_axi_awsize),
        .m_axi_awburst(ui_axi_awburst),
        .m_axi_awlock(ui_axi_awlock),
        .m_axi_awcache(ui_axi_awcache),
        .m_axi_awprot(ui_axi_awprot),
        .m_axi_awqos(ui_axi_awqos),
        .m_axi_awvalid(ui_axi_awvalid),
        .m_axi_awready(ui_axi_awready),
        .m_axi_wdata(ui_axi_wdata),
        .m_axi_wstrb(ui_axi_wstrb),
        .m_axi_wlast(ui_axi_wlast),
        .m_axi_wvalid(ui_axi_wvalid),
        .m_axi_wready(ui_axi_wready),
        .m_axi_bready(ui_axi_bready),
        .m_axi_bid(ui_axi_bid),
        .m_axi_bresp(ui_axi_bresp),
        .m_axi_bvalid(ui_axi_bvalid),
        .m_axi_arid(ui_axi_arid),
        .m_axi_araddr(ui_axi_araddr),
        .m_axi_arlen(ui_axi_arlen),
        .m_axi_arsize(ui_axi_arsize),
        .m_axi_arburst(ui_axi_arburst),
        .m_axi_arlock(ui_axi_arlock),
        .m_axi_arcache(ui_axi_arcache),
        .m_axi_arprot(ui_axi_arprot),
        .m_axi_arqos(ui_axi_arqos),
        .m_axi_arvalid(ui_axi_arvalid),
        .m_axi_arready(ui_axi_arready),
        .m_axi_rready(ui_axi_rready),
        .m_axi_rid(ui_axi_rid),
        .m_axi_rdata(ui_axi_rdata),
        .m_axi_rresp(ui_axi_rresp),
        .m_axi_rlast(ui_axi_rlast),
        .m_axi_rvalid(ui_axi_rvalid)
    );

    mig_7series_0 mig_inst (
        .sys_clk_i(mig_sys_clk),
        .clk_ref_i(mig_ref_clk),
        .sys_rst(board_reset),
        .ui_clk(ui_clk),
        .ui_clk_sync_rst(ui_clk_sync_rst),
        .aresetn(ui_axi_resetn),
        .mmcm_locked(),
        .init_calib_complete(init_calib_complete),
        .ddr3_dq(ddr3_dq),
        .ddr3_dqs_p(ddr3_dqs_p),
        .ddr3_dqs_n(ddr3_dqs_n),
        .ddr3_addr(ddr3_addr),
        .ddr3_ba(ddr3_ba),
        .ddr3_ras_n(ddr3_ras_n),
        .ddr3_cas_n(ddr3_cas_n),
        .ddr3_we_n(ddr3_we_n),
        .ddr3_reset_n(ddr3_reset_n),
        .ddr3_ck_p(ddr3_ck_p),
        .ddr3_ck_n(ddr3_ck_n),
        .ddr3_cke(ddr3_cke),
        .ddr3_dm(ddr3_dm),
        .ddr3_odt(ddr3_odt),
        .s_axi_awid(ui_axi_awid),
        .s_axi_awaddr(ui_axi_awaddr),
        .s_axi_awlen(ui_axi_awlen),
        .s_axi_awsize(ui_axi_awsize),
        .s_axi_awburst(ui_axi_awburst),
        .s_axi_awlock(ui_axi_awlock),
        .s_axi_awcache(ui_axi_awcache),
        .s_axi_awprot(ui_axi_awprot),
        .s_axi_awqos(ui_axi_awqos),
        .s_axi_awvalid(ui_axi_awvalid),
        .s_axi_awready(ui_axi_awready),
        .s_axi_wdata(ui_axi_wdata),
        .s_axi_wstrb(ui_axi_wstrb),
        .s_axi_wlast(ui_axi_wlast),
        .s_axi_wvalid(ui_axi_wvalid),
        .s_axi_wready(ui_axi_wready),
        .s_axi_bready(ui_axi_bready),
        .s_axi_bid(ui_axi_bid),
        .s_axi_bresp(ui_axi_bresp),
        .s_axi_bvalid(ui_axi_bvalid),
        .s_axi_arid(ui_axi_arid),
        .s_axi_araddr(ui_axi_araddr),
        .s_axi_arlen(ui_axi_arlen),
        .s_axi_arsize(ui_axi_arsize),
        .s_axi_arburst(ui_axi_arburst),
        .s_axi_arlock(ui_axi_arlock),
        .s_axi_arcache(ui_axi_arcache),
        .s_axi_arprot(ui_axi_arprot),
        .s_axi_arqos(ui_axi_arqos),
        .s_axi_arvalid(ui_axi_arvalid),
        .s_axi_arready(ui_axi_arready),
        .s_axi_rready(ui_axi_rready),
        .s_axi_rid(ui_axi_rid),
        .s_axi_rdata(ui_axi_rdata),
        .s_axi_rresp(ui_axi_rresp),
        .s_axi_rlast(ui_axi_rlast),
        .s_axi_rvalid(ui_axi_rvalid)
    );
endmodule
