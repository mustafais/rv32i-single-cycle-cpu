module CPU #(
    parameter int IMEM_DEPTH = 4096,
    parameter int DMEM_DEPTH = 4096,
    parameter int IMEM_ADDR_WIDTH = (IMEM_DEPTH > 1) ? $clog2(IMEM_DEPTH) : 1,
    parameter int DMEM_ADDR_WIDTH = (DMEM_DEPTH > 1) ? $clog2(DMEM_DEPTH) : 1,
    parameter int PROG_ADDR_WIDTH = (IMEM_ADDR_WIDTH > DMEM_ADDR_WIDTH)
                                    ? IMEM_ADDR_WIDTH : DMEM_ADDR_WIDTH
) (
    input logic clk,
    input logic reset,
    output logic [31:0] imem_addr,
    input logic mem_prog_we,
    input logic mem_prog_data_select,
    input logic [PROG_ADDR_WIDTH-1:0] mem_prog_addr,
    input logic [31:0] mem_prog_data,
    input logic [31:0] dmem_read_data,
    output logic [31:0] dmem_addr,
    output logic [31:0] dmem_write_data,
    output logic dmem_write_en,
    output logic dmem_read_en,
    output logic [2:0] dmem_funct3,
    output logic [31:0] imem_value
);

// The instruction RAM output register is the instruction half of IF/ID.
logic [31:0] pc_value, instruction, ifid_pc, fetched_instruction;
logic ifid_valid;

typedef struct packed {
    logic valid;
    logic [31:0] pc, operand1, operand2, immediate;
    logic [4:0] rs1, rs2, rd;
    logic [2:0] funct3;
    logic [3:0] alu_op;
    logic alu_src, alu_src_a, lui;
    logic reg_write, mem_read, mem_write, mem_to_reg;
    logic branch, jump, jalr;
} idex_t;
typedef struct packed {
    logic valid;
    logic [31:0] result, store_data;
    logic [4:0] rd;
    logic [2:0] funct3;
    logic reg_write, mem_read, mem_write, mem_to_reg;
} exmem_t;
typedef struct packed {
    logic valid;
    logic [31:0] result;
    logic [4:0] rd;
    logic reg_write, mem_to_reg;
} memwb_t;
idex_t idex;
exmem_t exmem;
memwb_t memwb;

// ID: decode the instruction and read its source operands.
wire [6:0] opcode = instruction[6:0];
wire [4:0] rs1_addr = instruction[19:15];
wire [4:0] rs2_addr = instruction[24:20];
wire [4:0] rd_addr = instruction[11:7];
logic ALU_src, ALU_srcA, Mem_to_Reg, Reg_Write;
logic Mem_Read, Mem_Write, Branch, Jump, jalr;
logic [1:0] ALU_op_src;
logic [2:0] imm_src;
logic [3:0] decoded_alu_op;
logic [31:0] imm_out, rd1, rd2;
logic uses_rs1, uses_rs2, load_stall;
logic [31:0] write_data;
logic register_write_en;

control_unit control_unit_1 (
    .opcode(opcode), .ALU_src(ALU_src), .ALU_srcA(ALU_srcA),
    .Mem_to_Reg(Mem_to_Reg), .Reg_Write(Reg_Write),
    .Mem_Read(Mem_Read), .Mem_Write(Mem_Write), .Branch(Branch),
    .ALU_op_src(ALU_op_src), .imm_src(imm_src), .Jump(Jump), .jalr(jalr)
);
imed imed_1(.imed_in(instruction), .imm_src(imm_src), .imed_out(imm_out));
ALU_control_unit ALU_control_unit_1(
    .ALU_op_src(ALU_op_src), .funct({instruction[30], instruction[14:12]}),
    .ALU_op(decoded_alu_op)
);
Register register_1 (
    .clk(clk), .rs1(rs1_addr), .rs2(rs2_addr), .rd(memwb.rd),
    .write_data(write_data), .reg_write(register_write_en), .rd1(rd1), .rd2(rd2)
);

always_comb begin
    uses_rs1 = 1'b0;
    uses_rs2 = 1'b0;
    case (opcode)
        7'b0110011, 7'b0100011, 7'b1100011: begin
            uses_rs1 = 1'b1;
            uses_rs2 = 1'b1;
        end
        7'b0010011, 7'b0000011, 7'b1100111: uses_rs1 = 1'b1;
        default: begin end
    endcase
end
assign load_stall = ifid_valid && idex.valid && idex.mem_read &&
                    idex.rd != 0 &&
                    ((uses_rs1 && rs1_addr == idex.rd) ||
                     (uses_rs2 && rs2_addr == idex.rd));

// EX: bypass muxes feed ALU operands, branch comparisons, and store data.
// Select 0 = ID/EX operand, 1 = MEM/WB, 2 = EX/MEM (newest wins).
logic [1:0] forward_a, forward_b;
logic [31:0] ex_rs1, ex_rs2, alu_operand1, alu_operand2;
logic [31:0] ALU_result, ex_result, redirect_pc;
logic out_zero, negative, overflow, carry, branch_taken, redirect;
always_comb begin
    forward_a = 0;
    forward_b = 0;
    if (memwb.valid && memwb.reg_write && memwb.rd != 0) begin
        if (memwb.rd == idex.rs1) forward_a = 1;
        if (memwb.rd == idex.rs2) forward_b = 1;
    end
    // A load's EX/MEM result is an address, not its returned data.
    if (exmem.valid && exmem.reg_write && !exmem.mem_to_reg && exmem.rd != 0) begin
        if (exmem.rd == idex.rs1) forward_a = 2;
        if (exmem.rd == idex.rs2) forward_b = 2;
    end
    case (forward_a)
        2: ex_rs1 = exmem.result;
        1: ex_rs1 = write_data;
        default: ex_rs1 = idex.operand1;
    endcase
    case (forward_b)
        2: ex_rs2 = exmem.result;
        1: ex_rs2 = write_data;
        default: ex_rs2 = idex.operand2;
    endcase
end
assign alu_operand1 = idex.lui ? 32'd0 : (idex.alu_src_a ? idex.pc : ex_rs1);
assign alu_operand2 = idex.alu_src ? idex.immediate : ex_rs2;
ALU ALU_1 (
    .op_field1(alu_operand1), .op_field2(alu_operand2), .ALU_op(idex.alu_op),
    .ALU_result(ALU_result), .out_zero(out_zero), .negative(negative),
    .overflow(overflow), .carry(carry)
);
PC_src PC_src_1 (
    .rd1(ex_rs1), .rd2(ex_rs2), .funct3(idex.funct3),
    .Branch(idex.branch), .Jump(idex.jump), .PCSrc(branch_taken)
);
assign redirect = idex.valid && branch_taken;
assign redirect_pc = idex.jalr ? {ALU_result[31:1], 1'b0} : idex.pc + idex.immediate;
assign ex_result = idex.jump ? idex.pc + 32'd4 : ALU_result;

// Both BRAM outputs advance on the same edge as their pipeline metadata.
assign imem_addr = pc_value;
assign instruction = ifid_valid ? fetched_instruction : 32'd0;
assign imem_value = instruction;
assign dmem_addr = exmem.result;
assign dmem_write_data = exmem.store_data;
assign dmem_write_en = !reset && exmem.valid && exmem.mem_write;
assign dmem_read_en = !reset && exmem.valid && exmem.mem_read;
assign dmem_funct3 = exmem.funct3;
imem #(
    .DEPTH(IMEM_DEPTH),
    .ADDR_WIDTH(IMEM_ADDR_WIDTH)
) imem_1 (
    .clk(clk), .addr(pc_value), .fetch_en(!reset && !load_stall && !redirect),
    .prog_we(reset && mem_prog_we && !mem_prog_data_select),
    .prog_addr(mem_prog_addr[IMEM_ADDR_WIDTH-1:0]), .prog_data(mem_prog_data),
    .instruction(fetched_instruction)
);
// The data RAM output register supplies the WB load value directly.
assign write_data = memwb.mem_to_reg ? dmem_read_data : memwb.result;
assign register_write_en = !reset && memwb.valid && memwb.reg_write;

// Pipeline state resets synchronously so values driving BRAM address/control
// pins do not use asynchronously reset registers.
always_ff @(posedge clk) begin
    if (reset) begin
        pc_value <= 0;
        ifid_pc <= 0;
        ifid_valid <= 0;
        idex <= '0;
        exmem <= '0;
        memwb <= '0;
    end else begin
        memwb.valid <= exmem.valid;
        memwb.result <= exmem.result;
        memwb.rd <= exmem.rd;
        memwb.reg_write <= exmem.reg_write;
        memwb.mem_to_reg <= exmem.mem_to_reg;

        exmem.valid <= idex.valid;
        exmem.result <= ex_result;
        exmem.store_data <= ex_rs2;
        exmem.rd <= idex.rd;
        exmem.funct3 <= idex.funct3;
        exmem.reg_write <= idex.reg_write;
        exmem.mem_read <= idex.mem_read;
        exmem.mem_write <= idex.mem_write;
        exmem.mem_to_reg <= idex.mem_to_reg;

        if (redirect) begin
            pc_value <= redirect_pc;
            ifid_valid <= 0;
            // Flush by invalidating the stage; payload fields are don't-care.
            idex.valid <= 0;
        end else if (load_stall) begin
            // Hold IF/ID and fetch PC; older instructions keep advancing.
            // Insert a bubble without clearing the unused payload fields.
            idex.valid <= 0;
        end else begin
            pc_value <= pc_value + 32'd4;
            ifid_pc <= pc_value;
            ifid_valid <= 1;
            idex.valid <= ifid_valid;
            idex.pc <= ifid_pc;
            // WB and ID share an edge: bypass the register-file write here too.
            idex.operand1 <= (register_write_en && memwb.rd != 0 && memwb.rd == rs1_addr)
                             ? write_data : rd1;
            idex.operand2 <= (register_write_en && memwb.rd != 0 && memwb.rd == rs2_addr)
                             ? write_data : rd2;
            idex.immediate <= imm_out;
            idex.rs1 <= rs1_addr;
            idex.rs2 <= rs2_addr;
            idex.rd <= rd_addr;
            idex.funct3 <= instruction[14:12];
            idex.alu_op <= decoded_alu_op;
            idex.alu_src <= ALU_src;
            idex.alu_src_a <= ALU_srcA;
            idex.lui <= opcode == 7'b0110111;
            idex.reg_write <= Reg_Write;
            idex.mem_read <= Mem_Read;
            idex.mem_write <= Mem_Write;
            idex.mem_to_reg <= Mem_to_Reg;
            idex.branch <= Branch;
            idex.jump <= Jump;
            idex.jalr <= jalr;
        end
    end
end
endmodule
