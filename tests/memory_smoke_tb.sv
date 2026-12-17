`timescale 1ns/1ps
module memory_smoke_tb;
    logic clk = 0;
    always #5 clk = ~clk;
    logic reset = 1;
    logic mem_prog_we = 0, mem_prog_data_select = 0;
    logic [5:0] mem_prog_addr = 0;
    logic [31:0] mem_prog_data = 0;
    wire [31:0] imem_addr, imem_value, dmem_addr, dmem_write_data, dmem_read_data;
    wire dmem_write_en, dmem_read_en;
    wire [2:0] dmem_funct3;
    logic [15:0] SW = 0;
    wire [15:0] LED;
    logic uart_rx = 1'b1;
    wire uart_tx;
    CPU #(.IMEM_DEPTH(64), .DMEM_DEPTH(64)) dut (.*);
    memory_bus #(.DMEM_DEPTH(64)) dmem_bus (.*);
    integer stores = 0, reads = 0;

    task program_word(input bit data_select, input integer addr, input logic [31:0] value);
        @(negedge clk);
        mem_prog_we = 1;
        mem_prog_data_select = data_select;
        mem_prog_addr = addr;
        mem_prog_data = value;
        @(posedge clk); #1;
    endtask

    always @(posedge clk) begin
        if (!reset && dmem_write_en) stores = stores + 1;
        if (!reset && dmem_read_en) reads = reads + 1;
    end

    initial begin
        // Dependent arithmetic, store/load, load-use dependency, taken branch,
        // JAL and JALR links/targets, plus the last word in both array memorys.
        program_word(0, 0, 32'h00500093); // addi x1,x0,5
        program_word(0, 1, 32'h00308113); // addi x2,x1,3
        program_word(0, 2, 32'h00202023); // sw x2,0(x0)
        program_word(0, 3, 32'h00002183); // lw x3,0(x0)
        program_word(0, 4, 32'h00218233); // add x4,x3,x2
        program_word(0, 5, 32'h00420463); // beq x4,x4,+8
        program_word(0, 6, 32'h06300213); // skipped
        program_word(0, 7, 32'h008002ef); // jal x5,+8 (link 32)
        program_word(0, 8, 32'h06300213); // skipped
        program_word(0, 9, 32'h03000313); // addi x6,x0,48
        program_word(0,10, 32'h000303e7); // jalr x7,0(x6) (link 44)
        program_word(0,11, 32'h06300213); // skipped
        program_word(0,12, 32'h0fc02403); // lw x8,252(x0)
        program_word(0,13, 32'h00140493); // addi x9,x8,1
        program_word(0,14, 32'h0e902e23); // sw x9,252(x0)
        program_word(0,15, 32'h0fc00513); // addi x10,x0,252
        program_word(0,16, 32'h00050067); // jalr x0,0(x10)
        program_word(0,63,32'h0000006f); // jal x0,0
        program_word(1,0, 32'hdeadbeef);
        program_word(1,63,32'd41);
        // No instruction may execute during programming.
        if (dut.register_1.regs[1] !== 0 || imem_addr !== 0)
            $fatal(1, "CPU executed during reset");
        @(negedge clk);
        mem_prog_we = 0;
        reset = 0;
        repeat (60) @(negedge clk);
        if (imem_addr !== 252) $fatal(1,"Bad final PC: %h",imem_addr);
        if (dut.register_1.regs[1] !== 5 || dut.register_1.regs[2] !== 8 ||
            dut.register_1.regs[3] !== 8 || dut.register_1.regs[4] !== 16 ||
            dut.register_1.regs[5] !== 32 || dut.register_1.regs[7] !== 44 ||
            dut.register_1.regs[8] !== 41 || dut.register_1.regs[9] !== 42)
            $fatal(1,"Register/writeback/branch mismatch");
        if (dmem_bus.dmem.memory[0] !== 8 || dmem_bus.dmem.memory[63] !== 42)
            $fatal(1,"Data array memory mismatch");
        if (stores != 2 || reads != 2) $fatal(1,"Repeated/missing array memory accesses");
        // Programming requests outside reset must not overwrite array memory.
        mem_prog_we = 1;
        mem_prog_data_select = 0;
        mem_prog_addr = 63;
        mem_prog_data = 0;
        repeat (4) @(negedge clk);
        if (dut.imem_1.memory[63] !== 32'h0000006f)
            $fatal(1,"Programming permitted outside reset");
        mem_prog_we = 0;
        reset = 1;
        repeat (2) @(negedge clk);
        if (imem_addr !== 0 || dmem_write_en || dmem_read_en)
            $fatal(1,"Reset failed");
        if (dmem_bus.dmem.memory[63] !== 42) $fatal(1,"Reset cleared array memory");
        $display("PASS: array memory fetch, loads/stores, dependencies, branches, jumps, programming and reset");
        $finish;
    end
    initial begin
        #10000;
        $fatal(1,"Timeout");
    end
endmodule
