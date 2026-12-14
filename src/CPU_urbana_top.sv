// Urbana FPGA wrapper for the CPU core.
//
// The core has a programming interface rather than an automatic memory-file
// loader.  This wrapper loads program.hex and memory.hex into those interfaces
// during startup, while keeping the core in reset.
module CPU_urbana_top (
    input  logic        CLK_100MHZ,
    input  logic [15:0] SW,
    input  logic [3:0]  BTN,
    output logic [15:0] LED
);

    logic [31:0] program_rom [0:63];
    logic [31:0] data_rom    [0:63];

    logic [6:0] boot_index = 7'd0;
    logic       boot_active = 1'b1;
    logic       cpu_reset;
    integer     i;

    logic [31:0] imem_addr;
    logic [31:0] dmem_addr;
    logic [31:0] dmem_write_data;
    logic        dmem_write_en;
    logic        dmem_read_en;
    logic [31:0] imem_value;

    initial begin
        for (i = 0; i < 64; i = i + 1) begin
            program_rom[i] = 32'd0;
            data_rom[i]    = 32'd0;
        end
        $readmemh("program.mem", program_rom);
        $readmemh("memory.mem", data_rom);
    end

    // BTN[0] is the user reset.  Releasing it starts a fresh 128-cycle load.
    // The register initial values provide the FPGA power-up boot sequence.
    always_ff @(posedge CLK_100MHZ) begin
        if (BTN[0]) begin
            boot_index  <= 7'd0;
            boot_active <= 1'b1;
        end else if (boot_active) begin
            if (boot_index == 7'd127) begin
                boot_active <= 1'b0;
            end else begin
                boot_index <= boot_index + 7'd1;
            end
        end
    end

    assign cpu_reset = BTN[0] | boot_active;

    CPU cpu_inst (
        .clk                   (CLK_100MHZ),
        .reset                 (cpu_reset),
        .imem_addr             (imem_addr),
        .mem_prog_we           (boot_active),
        .mem_prog_data_select  (boot_index >= 7'd64),
        .mem_prog_addr         (boot_index[5:0]),
        .mem_prog_data         ((boot_index >= 7'd64)
                                ? data_rom[boot_index[5:0]]
                                : program_rom[boot_index[5:0]]),
        .dmem_addr              (dmem_addr),
        .dmem_write_data        (dmem_write_data),
        .dmem_write_en          (dmem_write_en),
        .dmem_read_en           (dmem_read_en),
        .imem_value             (imem_value)
    );

    // SW[0] selects the debug value: PC address or current instruction.
    // LED[15] indicates that the startup memory loader is still active.
    always_comb begin
        if (boot_active)
            LED = {1'b1, boot_index, 8'b0};
        else if (SW[0])
            LED = {1'b0, imem_addr[16:2]};
        else
            LED = {1'b0, imem_value[14:0]};
    end

endmodule
