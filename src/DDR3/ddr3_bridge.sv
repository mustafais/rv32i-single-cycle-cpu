// Single outstanding RV32 request -> Urbana MIG AXI4 master.
// Clock this bridge with the CPU bus. The AXI clock converter crosses
// to MIG ui_clk; init_calib_complete must already be synchronized here.
// Route only DDR requests here; req_addr is the full CPU byte address.
module ddr3_bridge #(
    parameter logic [31:0] DDR_BASE = 32'h8000_0000
) (
    input logic clk,
    input logic reset,
    input logic init_calib_complete,
    input logic req_valid,
    output logic req_ready,
    input logic [31:0] req_addr,
    input logic req_write,
    input logic [31:0] req_wdata,
    input logic [2:0] req_funct3,
    output logic resp_valid,
    input logic resp_ready,
    output logic [31:0] resp_rdata,
    output logic resp_error,

    output logic [3:0] m_axi_awid,
    output logic [26:0] m_axi_awaddr,
    output logic [7:0] m_axi_awlen,
    output logic [2:0] m_axi_awsize,
    output logic [1:0] m_axi_awburst,
    output logic m_axi_awlock,
    output logic [3:0] m_axi_awcache,
    output logic [2:0] m_axi_awprot,
    output logic [3:0] m_axi_awqos,
    output logic m_axi_awvalid,
    input logic m_axi_awready,

    output logic [63:0] m_axi_wdata,
    output logic [7:0] m_axi_wstrb,
    output logic m_axi_wlast,
    output logic m_axi_wvalid,
    input logic m_axi_wready,
    input logic [3:0] m_axi_bid,
    input logic [1:0] m_axi_bresp,
    input logic m_axi_bvalid,
    output logic m_axi_bready,

    output logic [3:0] m_axi_arid,
    output logic [26:0] m_axi_araddr,
    output logic [7:0] m_axi_arlen,
    output logic [2:0] m_axi_arsize,
    output logic [1:0] m_axi_arburst,
    output logic m_axi_arlock,
    output logic [3:0] m_axi_arcache,
    output logic [2:0] m_axi_arprot,
    output logic [3:0] m_axi_arqos,
    output logic m_axi_arvalid,
    input logic m_axi_arready,

    input logic [3:0] m_axi_rid,
    input logic [63:0] m_axi_rdata,
    input logic [1:0] m_axi_rresp,
    input logic m_axi_rlast,
    input logic m_axi_rvalid,
    output logic m_axi_rready
);
    if (DDR_BASE[2:0] != 0) begin : invalid_base
        initial $fatal(1, "DDR_BASE must be eight-byte aligned");
    end

    typedef enum logic [2:0] {IDLE, READ_ADDR, READ_DATA, WRITE_SEND,
                              WRITE_ACK, RESPONSE} state_t;
    state_t state;
    logic [26:0] addr_q;
    logic [2:0] funct3_q;
    logic aw_pending, w_pending;
    wire [31:0] offset = req_addr - DDR_BASE;

    // One aligned eight-byte INCR beat, non-exclusive, ID zero.
    assign m_axi_awid = 0;
    assign m_axi_awaddr = {addr_q[26:3], 3'b000};
    assign m_axi_awlen = 0;
    assign m_axi_awsize = 3;
    assign m_axi_awburst = 1;
    assign m_axi_awlock = 0;
    assign m_axi_awcache = 0;
    assign m_axi_awprot = 0;
    assign m_axi_awqos = 0;
    assign m_axi_wlast = 1;
    assign m_axi_arid = 0;
    assign m_axi_araddr = m_axi_awaddr;
    assign m_axi_arlen = 0;
    assign m_axi_arsize = 3;
    assign m_axi_arburst = 1;
    assign m_axi_arlock = 0;
    assign m_axi_arcache = 0;
    assign m_axi_arprot = 0;
    assign m_axi_arqos = 0;

    assign req_ready = !reset && init_calib_complete && state == IDLE;
    assign resp_valid = !reset && state == RESPONSE;
    assign m_axi_arvalid = !reset && state == READ_ADDR;
    assign m_axi_rready = !reset && state == READ_DATA;
    assign m_axi_awvalid = !reset && state == WRITE_SEND && aw_pending;
    assign m_axi_wvalid = !reset && state == WRITE_SEND && w_pending;
    assign m_axi_bready = !reset && state == WRITE_ACK;

    // Reject unsupported or misaligned accesses instead of wrapping into
    // another lane. SB/SH/SW replicate data; only strobed lanes change.
    logic legal;
    logic [7:0] strobes;
    logic [63:0] store_data;
    always_comb begin
        legal = req_addr >= DDR_BASE && offset[31:27] == 0;
        strobes = 0;
        store_data = 0;
        case (req_funct3)
            3'b000, 3'b100: begin
                legal = legal && !(req_write && req_funct3[2]);
                strobes = 8'h01 << offset[2:0];
                store_data = {8{req_wdata[7:0]}};
            end
            3'b001, 3'b101: begin
                legal = legal && !offset[0] && !(req_write && req_funct3[2]);
                strobes = 8'h03 << offset[2:0];
                store_data = {4{req_wdata[15:0]}};
            end
            3'b010: begin
                legal = legal && offset[1:0] == 0;
                strobes = offset[2] ? 8'hf0 : 8'h0f;
                store_data = {2{req_wdata}};
            end
            default: legal = 0;
        endcase
    end

    wire [31:0] word_data = addr_q[2] ? m_axi_rdata[63:32] : m_axi_rdata[31:0];
    wire [15:0] half_data = addr_q[1] ? word_data[31:16] : word_data[15:0];
    wire [7:0] byte_data = addr_q[0] ? half_data[15:8] : half_data[7:0];
    logic [31:0] load_data;
    always_comb begin
        case (funct3_q)
            3'b000: load_data = {{24{byte_data[7]}}, byte_data};
            3'b100: load_data = {24'd0, byte_data};
            3'b001: load_data = {{16{half_data[15]}}, half_data};
            3'b101: load_data = {16'd0, half_data};
            default: load_data = word_data;
        endcase
    end

    always_ff @(posedge clk) begin
        if (reset) begin
            state <= IDLE;
            aw_pending <= 0;
            w_pending <= 0;
            resp_error <= 0;
            resp_rdata <= 0;
        end else case (state)
            IDLE: if (req_valid && req_ready) begin
                addr_q <= offset[26:0];
                funct3_q <= req_funct3;
                resp_rdata <= 0;
                resp_error <= !legal;
                if (!legal) state <= RESPONSE;
                else if (req_write) begin
                    m_axi_wdata <= store_data;
                    m_axi_wstrb <= strobes;
                    aw_pending <= 1;
                    w_pending <= 1;
                    state <= WRITE_SEND;
                end else state <= READ_ADDR;
            end
            READ_ADDR: if (m_axi_arready) state <= READ_DATA;
            READ_DATA: if (m_axi_rvalid) begin
                // Drain a malformed multi-beat reply through RLAST.
                if (!m_axi_rlast || m_axi_rresp != 0 || m_axi_rid != 0)
                    resp_error <= 1;
                else if (!resp_error) resp_rdata <= load_data;
                if (m_axi_rlast) state <= RESPONSE;
            end
            WRITE_SEND: begin
                // AW and W can complete in either order. Never replay one
                // channel while waiting for the other.
                if (m_axi_awready) aw_pending <= 0;
                if (m_axi_wready) w_pending <= 0;
                if ((!aw_pending || m_axi_awready) && (!w_pending || m_axi_wready))
                    state <= WRITE_ACK;
            end
            WRITE_ACK: if (m_axi_bvalid) begin
                resp_error <= m_axi_bresp != 0 || m_axi_bid != 0;
                state <= RESPONSE;
            end
            RESPONSE: if (resp_ready) state <= IDLE;
            default: state <= IDLE;
        endcase
    end
endmodule
