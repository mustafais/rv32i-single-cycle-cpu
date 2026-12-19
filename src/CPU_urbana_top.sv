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
    output logic        UART_TX
);

    logic cpu_clk;
    logic clk_locked;

    // Configure clk_wiz_0 so clk_out1 is 50 MHz. The UART timing parameters
    // and all clock-dependent UART processes use this generated clock.
    // The Clocking Wizard reset is asynchronous, as required by the IP.
    // Its locked output is included in the reset synchronizer below so that
    // reset is not released until the generated clock is stable.
    clk_wiz_0 clk_wiz_inst (
        .clk_in1  (CLK_100MHZ),
        .reset    (BTN[0]),
        .clk_out1 (cpu_clk),
        .locked   (clk_locked)
    );

    // Asynchronously assert reset, but synchronously deassert it.  The
    // ASYNC_REG attribute lets Vivado place these flops as a reset
    // synchronizer.
    (* ASYNC_REG = "TRUE" *) logic [1:0] reset_sync = 2'b11;
    always_ff @(posedge cpu_clk or posedge BTN[0] or negedge clk_locked) begin
        if (BTN[0] || !clk_locked)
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

    assign cpu_reset = reset_synchronized | !loader_done;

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

    // LED and SW are memory-mapped peripherals owned by memory_bus.
    memory_bus dmem_bus (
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
        .SW                    (SW),
        .uart_rx               (UART_RX),
        .LED                   (LED),
        .uart_tx               (UART_TX),
        .dmem_read_data        (dmem_read_data)
    );

endmodule
