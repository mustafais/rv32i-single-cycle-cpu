module imem #(
    parameter int DEPTH = 4096,
    parameter int ADDR_WIDTH = (DEPTH > 1) ? $clog2(DEPTH) : 1,
    parameter int READ_LATENCY = 1
) (
    input logic clk,
    input logic reset,
    input logic flush,
    input logic req_valid,
    output logic req_ready,
    input logic [31:0] req_addr,
    output logic resp_valid,
    input logic resp_ready,
    input logic prog_we,
    input logic [ADDR_WIDTH-1:0] prog_addr,
    input logic [31:0] prog_data,
    output logic [31:0] instruction
);
    if (READ_LATENCY < 1) begin : invalid_latency
        initial $fatal(1, "IMEM read latency must be at least one cycle");
    end

    // One outstanding fetch. The BRAM output doubles as a response buffer.
    // A redirect cancels both delayed and already-valid wrong-path reads.
    localparam int COUNT_WIDTH = READ_LATENCY > 1 ? $clog2(READ_LATENCY) : 1;
    logic [COUNT_WIDTH-1:0] wait_cycles;
    logic pending;
    assign resp_valid = !reset && !flush && pending && wait_cycles == 0;
    assign req_ready = !reset && !flush && !prog_we &&
                       (!pending || (resp_valid && resp_ready));
    wire req_fire = req_valid && req_ready;

    always_ff @(posedge clk) begin
        if (reset || flush) begin
            pending <= 0;
            wait_cycles <= '0;
        end else if (req_fire) begin
            pending <= 1;
            wait_cycles <= COUNT_WIDTH'(READ_LATENCY - 1);
        end else if (wait_cycles != 0) begin
            wait_cycles <= wait_cycles - 1'b1;
        end else if (resp_valid && resp_ready) begin
            pending <= 0;
        end
    end

    (* ram_style = "block" *) logic [31:0] memory [0:DEPTH-1];
    wire [ADDR_WIDTH-1:0] word_addr = prog_we ? prog_addr : req_addr[ADDR_WIDTH+1:2];
    always_ff @(posedge clk) begin
        if (prog_we) memory[word_addr] <= prog_data;
        else if (req_fire) instruction <= memory[word_addr];
    end
endmodule
