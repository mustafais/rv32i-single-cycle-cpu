// Memory-mapped peripherals for the CPU data bus.
//
//   0x1000_0000: LED register, read/write
//   0x1000_0004: switch register, read-only
//
// MMIO read responses are registered so they have the same one-cycle timing
// as the synchronous data RAM read response.
module mmio (
    input  logic        clk,
    input  logic        reset,
    input  logic [31:0] addr,
    input  logic [31:0] write_data,
    input  logic        write_en,
    input  logic        read_en,
    input  logic [15:0] SW,
    output logic [15:0] LED,
    output logic [31:0] read_data
);

    localparam logic [31:0] LED_ADDR    = 32'h1000_0000;
    localparam logic [31:0] SWITCH_ADDR = 32'h1000_0004;

    wire led_access    = addr == LED_ADDR;
    wire switch_access = addr == SWITCH_ADDR;
    wire mmio_read     = read_en && (led_access || switch_access);

    always_ff @(posedge clk) begin
        if (reset) begin
            LED       <= 16'd0;
            read_data <= 32'd0;
        end else begin
            if (write_en && led_access)
                LED <= write_data[15:0];

            if (mmio_read) begin
                if (led_access)
                    read_data <= {16'd0, LED};
                else
                    read_data <= {16'd0, SW};
            end
        end
    end

endmodule
