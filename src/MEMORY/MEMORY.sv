module MEM #(
    parameter int DEPTH = 4096,
    parameter int ADDR_WIDTH = (DEPTH > 1) ? $clog2(DEPTH) : 1,
    // Cycles from request acceptance to earliest response handshake.
    parameter int READ_LATENCY = 1,
    parameter int WRITE_LATENCY = 1
) (
    input logic clk,
    input logic reset,
    input logic [31:0] req_addr,
    input logic [31:0] req_wdata,
    input logic req_write,
    input logic req_valid,
    output logic req_ready,
    input logic resp_ready,
    output logic resp_valid,
    input logic [2:0] req_funct3,
    input logic prog_we,
    input logic [ADDR_WIDTH-1:0] prog_addr,
    input logic [31:0] prog_data,
    output logic [31:0] resp_rdata
);
    // Hold valid and request payload until accepted on valid && ready.
    // req_addr is a byte address; req_write selects store (1) or load (0).
    // Each accepted request produces one response, including a store ack
    // (resp_rdata is meaningful only for loads). Reset flushes the response.
    if (READ_LATENCY < 1 || WRITE_LATENCY < 1) begin : invalid_latency
        initial $fatal(1, "BRAM latencies must be at least one cycle");
    end

    // Access BRAM once at acceptance. Only delay the response; data and
    // load metadata stay registered until another request is accepted.
    localparam int MAX_LATENCY = READ_LATENCY > WRITE_LATENCY ? READ_LATENCY : WRITE_LATENCY;
    localparam int COUNT_WIDTH = MAX_LATENCY > 1 ? $clog2(MAX_LATENCY) : 1;
    logic [COUNT_WIDTH-1:0] wait_cycles;
    logic pending;

    assign resp_valid = !reset && pending && (wait_cycles == 0);
    wire resp_fire = resp_valid && resp_ready;
    assign req_ready = !reset && (!pending || resp_fire);
    wire req_fire = req_valid && req_ready;

    always_ff @(posedge clk) begin
        if (reset) begin
            pending <= 1'b0;
            wait_cycles <= '0;
        end else if (req_fire) begin
            // A retiring response can be replaced on the same edge.
            pending <= 1'b1;
            wait_cycles <= COUNT_WIDTH'((req_write ? WRITE_LATENCY : READ_LATENCY) - 1);
        end else if (wait_cycles != 0) begin
            wait_cycles <= wait_cycles - 1'b1;
        end else if (resp_fire) begin
            pending <= 1'b0;
        end
    end

    (* ram_style = "block" *) logic [31:0] memory [0:DEPTH-1];
    wire [ADDR_WIDTH-1:0] word_addr = reset ? prog_addr : req_addr[ADDR_WIDTH+1:2];

    function automatic logic [31:0] load_value(
        input logic [31:0] word,
        input logic [1:0] byte_offset,
        input logic [2:0] access_funct3
    );
        logic [7:0] selected_byte;
        begin
            case (byte_offset)
                2'd0: selected_byte = word[7:0];
                2'd1: selected_byte = word[15:8];
                2'd2: selected_byte = word[23:16];
                default: selected_byte = word[31:24];
            endcase

            case (access_funct3)
                3'b000: load_value = {{24{selected_byte[7]}}, selected_byte}; // LB
                3'b100: load_value = {24'd0, selected_byte};                 // LBU
                3'b001: begin                                                   // LH
                    if (byte_offset[1])
                        load_value = {{16{word[31]}}, word[31:16]};
                    else
                        load_value = {{16{word[15]}}, word[15:0]};
                end
                3'b101: begin                                                   // LHU
                    if (byte_offset[1])
                        load_value = {16'd0, word[31:16]};
                    else
                        load_value = {16'd0, word[15:0]};
                end
                default: load_value = word;                                    // LW
            endcase
        end
    endfunction

    logic [3:0] byte_we;
    logic [31:0] write_word;
    logic [31:0] raw_data;
    logic [1:0] offset_q;
    logic [2:0] funct3_q;

    // Replicate subwords so each enabled lane receives the correct byte.
    always_comb begin
        byte_we = 4'b0000;
        write_word = req_wdata;
        if (reset) begin
            byte_we = {4{prog_we}};
            write_word = prog_data;
        end else if (req_fire && req_write) begin
            case (req_funct3)
                3'b000: begin // SB
                    byte_we = 4'b0001 << req_addr[1:0];
                    write_word = {4{req_wdata[7:0]}};
                end
                3'b001: begin // SH
                    byte_we = req_addr[1] ? 4'b1100 : 4'b0011;
                    write_word = {2{req_wdata[15:0]}};
                end
                default: byte_we = 4'b1111; // SW
            endcase
        end
    end

    // Keep the synchronous RAM read free of formatting logic. Capture
    // its metadata on the same edge, holding both on idle or write cycles.
    always_ff @(posedge clk) begin
        for (int lane = 0; lane < 4; lane++) begin
            if (byte_we[lane])
                memory[word_addr][lane*8 +: 8] <= write_word[lane*8 +: 8];
        end
        if (req_fire && !req_write) begin
            raw_data <= memory[word_addr];
            offset_q <= req_addr[1:0];
            funct3_q <= req_funct3;
        end
    end

    assign resp_rdata = load_value(raw_data, offset_q, funct3_q);
endmodule
