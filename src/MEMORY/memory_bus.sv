// CPU data-memory bus.
//
// The CPU owns the request/control side of the interface.  This module owns
// the data-memory implementation and presents its registered load result back
// to the CPU through dmem_read_data.
module memory_bus #(
    parameter int DMEM_DEPTH = 4096,
    parameter int DMEM_ADDR_WIDTH = (DMEM_DEPTH > 1) ? $clog2(DMEM_DEPTH) : 1,
    parameter int CLK_FREQ_HZ = 50_000_000,
    parameter int UART_BAUD_RATE = 115_200,
    parameter int READ_LATENCY = 1,
    parameter int WRITE_LATENCY = 1,
    parameter bit DDR_ENABLE = 1'b1,
    parameter logic [31:0] DDR_BASE = 32'h8000_0000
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
    output logic        dmem_req_ready,
    output logic        dmem_resp_valid,
    output logic [31:0] dmem_read_data,
    output logic        dmem_resp_error,

    // CPU-clock side of the DDR bridge (or its clock-domain adapter).
    output logic        ddr_req_valid,
    input  logic        ddr_req_ready,
    output logic [31:0] ddr_req_addr,
    output logic        ddr_req_write,
    output logic [31:0] ddr_req_wdata,
    output logic [2:0]  ddr_req_funct3,
    input  logic        ddr_resp_valid,
    output logic        ddr_resp_ready,
    input  logic [31:0] ddr_resp_rdata,
    input  logic        ddr_resp_error
);

    localparam logic [31:0] DATA_RAM_START = 32'h0000_0000;
    localparam logic [31:0] DATA_RAM_END   = (DMEM_DEPTH * 4) - 1;
    localparam logic [31:0] LED_ADDR       = 32'h1000_0000;
    localparam logic [31:0] SWITCH_ADDR    = 32'h1000_0004;
    localparam logic [31:0] CYCLE_ADDR    = 32'h1000_0020;
    localparam logic [31:0] UART_TX_ADDR  = 32'h1000_0008;
    localparam logic [31:0] UART_RX_ADDR  = 32'h1000_000c;
    localparam logic [31:0] UART_STATUS_ADDR = 32'h1000_0010;
    logic [31:0] ram_read_data;
    logic [31:0] mmio_read_data;
    logic [31:0] uart_read_data;
    typedef enum logic [2:0] {
        RESPONSE_NONE, RESPONSE_RAM, RESPONSE_MMIO, RESPONSE_UART,
        RESPONSE_LOCAL, RESPONSE_DDR
    } response_select_t;
    response_select_t response_select;

    // The bridge translates the full CPU byte address into a 27-bit offset.
    wire ddr_select = DDR_ENABLE && dmem_addr >= DDR_BASE &&
                      (dmem_addr - DDR_BASE) < 32'h0800_0000;
    wire data_ram_select = !ddr_select && (dmem_addr >= DATA_RAM_START) &&
                           (dmem_addr <= DATA_RAM_END);
    wire mmio_select     = (dmem_addr == LED_ADDR) ||
                           (dmem_addr == SWITCH_ADDR) ||
                           (dmem_addr == CYCLE_ADDR);
    wire uart_select     = (dmem_addr == UART_TX_ADDR) ||
                           (dmem_addr == UART_RX_ADDR) ||
                           (dmem_addr == UART_STATUS_ADDR);
    // One outstanding request across all targets. WB always consumes a
    // valid response, so a replacement request may issue on the same edge.
    wire ram_req_ready, ram_resp_valid;
    wire slot_free = !reset && (response_select == RESPONSE_NONE || dmem_resp_valid);
    wire request = dmem_read_en || dmem_write_en;
    assign dmem_req_ready = slot_free && (ddr_select ? ddr_req_ready :
                                         data_ram_select ? ram_req_ready : 1'b1);
    assign ddr_req_valid = slot_free && request && ddr_select;
    assign ddr_req_addr = dmem_addr;
    assign ddr_req_write = dmem_write_en;
    assign ddr_req_wdata = dmem_write_data;
    assign ddr_req_funct3 = dmem_funct3;
    assign ddr_resp_ready = !reset && response_select == RESPONSE_DDR;
    assign dmem_resp_error = ddr_resp_ready && ddr_resp_valid && ddr_resp_error;

    wire ram_request = slot_free && request && data_ram_select;
    wire local_request = slot_free && request && !ddr_select && !data_ram_select;
    wire mmio_write_en = local_request && dmem_write_en && mmio_select;
    wire mmio_read_en  = local_request && dmem_read_en && mmio_select;
    wire uart_write_en = local_request && dmem_write_en && uart_select;
    wire uart_read_en  = local_request && dmem_read_en && uart_select;

    // Save the accepted target, not the live CPU address. Stores also
    // occupy the slot until acknowledged. Unmapped reads complete with zero.
    always_ff @(posedge clk) begin
        if (reset) response_select <= RESPONSE_NONE;
        else if (slot_free) begin
            if (!request || !dmem_req_ready) response_select <= RESPONSE_NONE;
            else if (ddr_select)             response_select <= RESPONSE_DDR;
            else if (data_ram_select)        response_select <= RESPONSE_RAM;
            else if (mmio_read_en)           response_select <= RESPONSE_MMIO;
            else if (uart_read_en)           response_select <= RESPONSE_UART;
            else                             response_select <= RESPONSE_LOCAL;
        end
    end

    always_comb begin
        case (response_select)
            RESPONSE_NONE: dmem_resp_valid = 0;
            RESPONSE_RAM:  dmem_resp_valid = !reset && ram_resp_valid;
            RESPONSE_DDR:  dmem_resp_valid = !reset && ddr_resp_valid;
            default:       dmem_resp_valid = !reset;
        endcase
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
        .ADDR_WIDTH(DMEM_ADDR_WIDTH),
        .READ_LATENCY(READ_LATENCY),
        .WRITE_LATENCY(WRITE_LATENCY)
    ) dmem (
        .clk       (clk),
        .reset     (reset),
        .req_valid (ram_request),
        .req_ready (ram_req_ready),
        .req_addr  (dmem_addr),
        .req_wdata (dmem_write_data),
        .req_write (dmem_write_en),
        .req_funct3(dmem_funct3),
        .resp_ready(1'b1),
        .resp_valid(ram_resp_valid),
        .prog_we   (mem_prog_we && mem_prog_data_select),
        .prog_addr (mem_prog_addr),
        .prog_data (mem_prog_data),
        .resp_rdata(ram_read_data)
    );

    always_comb begin
        case (response_select)
            RESPONSE_DDR:  dmem_read_data = ddr_resp_rdata;
            RESPONSE_RAM:  dmem_read_data = ram_read_data;
            RESPONSE_MMIO: dmem_read_data = mmio_read_data;
            RESPONSE_UART: dmem_read_data = uart_read_data;
            default:       dmem_read_data = 32'd0;
        endcase
    end

endmodule
