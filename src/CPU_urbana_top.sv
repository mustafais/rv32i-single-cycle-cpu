// Urbana FPGA wrapper for the CPU core.
//
// The core has a programming interface rather than an automatic memory-file
// loader.  This wrapper loads program.hex and memory.hex into those interfaces
// during startup, while keeping the core in reset.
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
    localparam int BOOT_CYCLES = MEMORY_DEPTH * 2;

    logic [31:0] program_rom [0:MEMORY_DEPTH-1];
    logic [31:0] data_rom    [0:MEMORY_DEPTH-1];

    logic [$clog2(BOOT_CYCLES)-1:0] boot_index = '0;
    logic       boot_active = 1'b1;
    logic       cpu_reset;
    integer     i;

    logic [31:0] imem_addr;
    logic [31:0] dmem_read_data;
    logic [31:0] dmem_addr;
    logic [31:0] dmem_write_data;
    logic        dmem_write_en;
    logic        dmem_read_en;
    logic [31:0] imem_value;

    initial begin
        for (i = 0; i < MEMORY_DEPTH; i = i + 1) begin
            program_rom[i] = 32'd0;
            data_rom[i]    = 32'd0;
        end
        $readmemh("program.mem", program_rom);
        $readmemh("memory.mem", data_rom);
    end

    // The initial boot_active value starts one memory load at FPGA power-up.
    // Later button resets reset the CPU/peripherals but preserve the loaded
    // instruction and data memories; they do not restart this loader.
    always_ff @(posedge cpu_clk) begin
        if (boot_active) begin
            if (boot_index == BOOT_CYCLES - 1) begin
                boot_active <= 1'b0;
            end else begin
            boot_index <= boot_index + 1'b1;
            end
        end
    end

    assign cpu_reset = reset_synchronized | boot_active;

    CPU cpu_inst (
        .clk                   (cpu_clk),
        .reset                 (cpu_reset),
        .imem_addr             (imem_addr),
        .mem_prog_we           (boot_active),
        .mem_prog_data_select  (boot_index >= MEMORY_DEPTH),
        .mem_prog_addr         (boot_index[MEMORY_ADDR_WIDTH-1:0]),
        .mem_prog_data         ((boot_index >= MEMORY_DEPTH)
                                ? data_rom[boot_index[MEMORY_ADDR_WIDTH-1:0]]
                                : program_rom[boot_index[MEMORY_ADDR_WIDTH-1:0]]),
        .dmem_addr              (dmem_addr),
        .dmem_write_data        (dmem_write_data),
        .dmem_write_en          (dmem_write_en),
        .dmem_read_en           (dmem_read_en),
        .dmem_read_data         (dmem_read_data),
        .imem_value             (imem_value)
    );

    // LED and SW are memory-mapped peripherals owned by memory_bus.
    memory_bus dmem_bus (
        .clk                   (cpu_clk),
        .reset                 (cpu_reset),
        .dmem_addr             (dmem_addr),
        .dmem_write_data       (dmem_write_data),
        .dmem_write_en         (dmem_write_en),
        .dmem_read_en          (dmem_read_en),
        .mem_prog_we           (boot_active),
        .mem_prog_data_select  (boot_index >= MEMORY_DEPTH),
        .mem_prog_addr         (boot_index[MEMORY_ADDR_WIDTH-1:0]),
        .mem_prog_data         ((boot_index >= MEMORY_DEPTH)
                                ? data_rom[boot_index[MEMORY_ADDR_WIDTH-1:0]]
                                : program_rom[boot_index[MEMORY_ADDR_WIDTH-1:0]]),
        .SW                    (SW),
        .uart_rx               (UART_RX),
        .LED                   (LED),
        .uart_tx               (UART_TX),
        .dmem_read_data        (dmem_read_data)
    );

endmodule
