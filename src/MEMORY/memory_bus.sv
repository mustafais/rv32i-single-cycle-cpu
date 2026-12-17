// CPU data-memory bus.
//
// The CPU owns the request/control side of the interface.  This module owns
// the data-memory implementation and presents its registered load result back
// to the CPU through dmem_read_data.
module memory_bus #(
    parameter int DMEM_DEPTH = 4096,
    parameter int DMEM_ADDR_WIDTH = (DMEM_DEPTH > 1) ? $clog2(DMEM_DEPTH) : 1,
    parameter int CLK_FREQ_HZ = 50_000_000,
    parameter int UART_BAUD_RATE = 115_200
) (
    input  logic        clk,
    input  logic        reset,
    input  logic [31:0] dmem_addr,
    input  logic [31:0] dmem_write_data,
    input  logic        dmem_write_en,
    input  logic        dmem_read_en,
    input  logic [2:0]  dmem_funct3,
    input  logic        mem_prog_we,
    input  logic        mem_prog_data_select,
    input  logic [DMEM_ADDR_WIDTH-1:0] mem_prog_addr,
    input  logic [31:0] mem_prog_data,
    input  logic [15:0] SW,
    input  logic        uart_rx,
    output logic [15:0] LED,
    output logic        uart_tx,
    output logic [31:0] dmem_read_data
);

    localparam logic [31:0] DATA_RAM_START = 32'h0000_0000;
    localparam logic [31:0] DATA_RAM_END   = (DMEM_DEPTH * 4) - 1;
    localparam logic [31:0] LED_ADDR       = 32'h1000_0000;
    localparam logic [31:0] SWITCH_ADDR    = 32'h1000_0004;
    localparam logic [31:0] UART_TX_ADDR  = 32'h1000_0008;
    localparam logic [31:0] UART_RX_ADDR  = 32'h1000_000c;
    localparam logic [31:0] UART_STATUS_ADDR = 32'h1000_0010;
    logic [31:0] ram_read_data;
    logic [31:0] mmio_read_data;
    logic [31:0] uart_read_data;
    typedef enum logic [1:0] {
        RESPONSE_NONE  = 2'b00,
        RESPONSE_RAM   = 2'b01,
        RESPONSE_MMIO  = 2'b10,
        RESPONSE_UART  = 2'b11
    } response_select_t;
    response_select_t response_select;

    // Address decode and device-specific transaction enables.
    wire data_ram_select = (dmem_addr >= DATA_RAM_START) &&
                           (dmem_addr <= DATA_RAM_END);
    wire mmio_select     = (dmem_addr == LED_ADDR) ||
                           (dmem_addr == SWITCH_ADDR);
    wire uart_select     = (dmem_addr == UART_TX_ADDR) ||
                           (dmem_addr == UART_RX_ADDR) ||
                           (dmem_addr == UART_STATUS_ADDR);
    wire ram_write_en    = dmem_write_en && data_ram_select;
    wire ram_read_en     = dmem_read_en && data_ram_select;
    wire mmio_write_en   = dmem_write_en && mmio_select;
    wire mmio_read_en    = dmem_read_en && mmio_select;
    wire uart_write_en   = dmem_write_en && uart_select;
    wire uart_read_en    = dmem_read_en && uart_select;

    // Both devices return read data one clock after the request. Register the
    // response source when the request occurs so the current address cannot
    // affect selection of the previous response.
    always_ff @(posedge clk) begin
        if (reset) begin
            response_select <= RESPONSE_NONE;
        end else begin
            case ({ram_read_en, mmio_read_en, uart_read_en})
                3'b100: response_select <= RESPONSE_RAM;
                3'b010: response_select <= RESPONSE_MMIO;
                3'b001: response_select <= RESPONSE_UART;
                default: response_select <= RESPONSE_NONE;
            endcase
        end
    end

    mmio mmio_1 (
        .clk        (clk),
        .reset      (reset),
        .addr       (dmem_addr),
        .write_data (dmem_write_data),
        .write_en   (mmio_write_en),
        .read_en    (mmio_read_en),
        .SW         (SW),
        .LED        (LED),
        .read_data  (mmio_read_data)
    );

    uart_mmio #(
        .CLK_FREQ_HZ (CLK_FREQ_HZ),
        .BAUD_RATE   (UART_BAUD_RATE)
    ) uart_mmio_1 (
        .clk        (clk),
        .reset      (reset),
        .addr       (dmem_addr),
        .write_data (dmem_write_data),
        .write_en   (uart_write_en),
        .read_en    (uart_read_en),
        .uart_rx    (uart_rx),
        .uart_tx    (uart_tx),
        .read_data  (uart_read_data)
    );

    MEM #(
        .DEPTH(DMEM_DEPTH),
        .ADDR_WIDTH(DMEM_ADDR_WIDTH)
    ) dmem (
        .clk       (clk),
        .reset     (reset),
        .addr      (dmem_addr),
        .WriteData (dmem_write_data),
        .MemWrite  (ram_write_en),
        .MemRead   (ram_read_en),
        .funct3    (dmem_funct3),
        .prog_we   (mem_prog_we && mem_prog_data_select),
        .prog_addr (mem_prog_addr),
        .prog_data (mem_prog_data),
        .ReadData  (ram_read_data)
    );

    always_comb begin
        case (response_select)
            RESPONSE_RAM:  dmem_read_data = ram_read_data;
            RESPONSE_MMIO: dmem_read_data = mmio_read_data;
            RESPONSE_UART: dmem_read_data = uart_read_data;
            default:       dmem_read_data = 32'd0;
        endcase
    end

endmodule
