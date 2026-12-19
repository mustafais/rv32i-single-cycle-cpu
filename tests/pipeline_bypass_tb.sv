`timescale 1ns/1ps
module pipeline_bypass_tb #(
    parameter int READ_LATENCY = 1, WRITE_LATENCY = 1, BLOCK_CYCLES = 0
);
    logic clk = 0;
    always #5 clk = ~clk;
    logic reset = 1, mem_prog_we = 0, mem_prog_data_select = 0;
    logic [5:0] mem_prog_addr = 0;
    logic [31:0] mem_prog_data = 0;
    wire [31:0] imem_addr, imem_value, dmem_addr, dmem_write_data, dmem_read_data;
    wire dmem_write_en, dmem_read_en;
    wire dmem_req_ready, dmem_resp_valid;
    wire [2:0] dmem_funct3;
    logic [15:0] SW = 0;
    wire [15:0] LED;
    logic uart_rx = 1'b1;
    wire uart_tx;
    CPU #(.IMEM_DEPTH(64), .DMEM_DEPTH(64)) dut (.*);
    // Inject request backpressure independently of BRAM response latency.
    integer blocked = 0, waits = 0, loads = 0, load_writes = 0;
    wire bus_ready;
    wire block_request = dmem_write_en && blocked < BLOCK_CYCLES;
    assign dmem_req_ready = bus_ready && !block_request;
    memory_bus #(.DDR_ENABLE(1'b0), .DMEM_DEPTH(64), .READ_LATENCY(READ_LATENCY),
                 .WRITE_LATENCY(WRITE_LATENCY)) dmem_bus (
        .ddr_req_valid(), .ddr_req_ready(1'b0), .ddr_req_addr(), .ddr_req_write(),
        .ddr_req_wdata(), .ddr_req_funct3(), .ddr_resp_valid(1'b0), .ddr_resp_ready(),
        .ddr_resp_rdata(32'd0), .ddr_resp_error(1'b0), .dmem_resp_error(),
        .dmem_req_ready(bus_ready), .dmem_write_en(dmem_write_en && !block_request), .*
    );
    logic [31:0] program_words [0:63];
    integer i, stalls = 0, stores = 0;
    bit priority_seen = 0, load_bypass_seen = 0;
    function automatic [31:0] addi(input integer rd, rs1, imm);
        addi = {12'(imm), 5'(rs1), 3'b000, 5'(rd), 7'b0010011};
    endfunction
    function automatic [31:0] add(input integer rd, rs1, rs2);
        add = {7'd0, 5'(rs2), 5'(rs1), 3'b000, 5'(rd), 7'b0110011};
    endfunction
    task automatic program_word(input bit data_select, input integer addr,
                                input logic [31:0] value);
        @(negedge clk);
        mem_prog_we = 1;
        mem_prog_data_select = data_select;
        mem_prog_addr = 6'(addr);
        mem_prog_data = value;
        @(posedge clk); #1;
    endtask
    task automatic check_reg(input integer regnum, input logic [31:0] expected);
        if (dut.register_1.regs[regnum] !== expected)
            $fatal(1, "x%0d got %h expected %h", regnum, dut.register_1.regs[regnum], expected);
    endtask
    always @(posedge clk) if (!reset) begin
        if (block_request) blocked <= blocked + 1;
        if (dut.response_wait) begin
            waits = waits + 1;
            if (dut.register_write_en || dmem_write_en || dmem_read_en || dut.redirect)
                $fatal(1, "Side effect during response wait");
        end
        if (dut.register_write_en && dut.memwb.mem_to_reg) load_writes = load_writes + 1;
        if (dmem_read_en && dmem_req_ready) loads = loads + 1;
        if (!dut.mem_stall && dut.load_stall) stalls = stalls + 1;
        if (dmem_write_en) begin
            if (dmem_req_ready) stores = stores + 1;
            if (dmem_addr !== 4 || dmem_write_data !== 22)
                $fatal(1, "Wrong-path store or bad store forwarding");
        end
        if (dut.idex.valid && dut.idex.pc == 8) begin
            if (dut.forward_a !== 2 || dut.forward_b !== 2 ||
                dut.ex_rs1 !== 2 || dut.ex_rs2 !== 2)
                $fatal(1, "EX/MEM must override older MEM/WB value on both operands");
            priority_seen = 1;
        end
        if (!dut.mem_stall && dut.idex.valid && dut.idex.pc == 24) begin
            if (dut.forward_a !== 1 || dut.forward_b !== 1 ||
                dut.ex_rs1 !== 11 || dut.ex_rs2 !== 11)
                $fatal(1, "Load result was not forwarded from MEM/WB");
            load_bypass_seen = 1;
        end
    end
    initial begin
        for (i = 0; i < 64; i = i + 1) program_words[i] = 32'h00000013;
        program_words[0] = addi(1,0,1);
        program_words[1] = addi(1,0,2);
        program_words[2] = add(2,1,1);
        program_words[3] = addi(0,0,99);
        program_words[4] = addi(3,0,7); // x0 must never be forwarded
        program_words[5] = 32'h00002203; // lw x4,0(x0)
        program_words[6] = add(5,4,4);
        program_words[7] = 32'h00502223; // sw x5,4(x0)
        program_words[8] = 32'h00402303; // lw x6,4(x0)
        program_words[9] = 32'h00530663; // beq x6,x5,+12
        program_words[10] = 32'h00002423; // wrong-path sw x0,8(x0)
        program_words[11] = 32'h00002423;
        program_words[12] = addi(7,0,64);
        program_words[13] = 32'h00038467; // jalr x8,0(x7)
        program_words[14] = 32'h00002423;
        program_words[15] = 32'h00002423;
        program_words[16] = addi(9,8,1); // forwarded JALR link
        program_words[17] = addi(10,0,5);
        program_words[20] = add(11,10,10); // WB-to-ID read/write collision
        program_words[21] = 32'h0000006f;
        for (i = 0; i < 64; i = i + 1) program_word(0,i,program_words[i]);
        program_word(1,0,11);
        program_word(1,1,0);
        program_word(1,2,32'hdeadbeef);
        @(negedge clk);
        mem_prog_we = 0;
        reset = 0;
        repeat (60) @(negedge clk);
        check_reg(0,0); check_reg(1,2); check_reg(2,4); check_reg(3,7);
        check_reg(4,11); check_reg(5,22); check_reg(6,22);
        check_reg(8,56); check_reg(9,57); check_reg(11,10);
        if (blocked != BLOCK_CYCLES || waits != 2*(READ_LATENCY-1) + WRITE_LATENCY-1 ||
            loads != 2 || load_writes != 2)
            $fatal(1, "blocked=%0d waits=%0d loads=%0d writebacks=%0d", blocked, waits, loads, load_writes);
        if (stalls != 2 || stores != 1 || !priority_seen || !load_bypass_seen)
            $fatal(1, "Missing forwarding/stall coverage: stalls=%0d stores=%0d", stalls, stores);
        if (dmem_bus.dmem.memory[1] !== 22 || dmem_bus.dmem.memory[2] !== 32'hdeadbeef)
            $fatal(1, "Store/flush memory mismatch");
        $display("PASS: bypass priority, both EX operands, load-use stalls, store/branch/JALR forwarding, flush, x0, WB-to-ID");
        $finish;
    end
    initial begin
        #10000;
        $fatal(1,"Timeout");
    end
endmodule
