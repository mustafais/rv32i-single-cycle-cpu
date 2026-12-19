`timescale 1ns/1ps
// CPU_top integration test. Memory initialization uses only the programming
// pins; hierarchical references are used only to observe/check results.
module cpu_memory_tb;
    logic clk = 0;
    always #5 clk = ~clk;
    logic reset = 1;
    logic mem_prog_we = 0, mem_prog_data_select = 0;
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
    memory_bus #(.DDR_ENABLE(1'b0), .DMEM_DEPTH(64)) dmem_bus (
        .ddr_req_valid(), .ddr_req_ready(1'b0), .ddr_req_addr(), .ddr_req_write(),
        .ddr_req_wdata(), .ddr_req_funct3(), .ddr_resp_valid(1'b0), .ddr_resp_ready(),
        .ddr_resp_rdata(32'd0), .ddr_resp_error(1'b0), .dmem_resp_error(),
        .*
    );

    logic [31:0] program_words [0:63];
    logic [31:0] expected_memory [0:63];
    logic [31:0] expected_addr [0:9];
    logic [31:0] expected_data [0:9];
    logic expected_write [0:9];
    integer accesses = 0;
    integer fetches = 0;
    bit fetched_last_word = 0;
    integer i;
    bit checking = 0;

    function automatic [31:0] lw(input integer rd, input integer rs1, input integer offset);
        lw = {12'(offset), 5'(rs1), 3'b010, 5'(rd), 7'b0000011};
    endfunction
    function automatic [31:0] sw(input integer rs2, input integer rs1, input integer offset);
        sw = {7'(offset >> 5), 5'(rs2), 5'(rs1), 3'b010, 5'(offset), 7'b0100011};
    endfunction
    task automatic check_word(input string label_text, input logic [31:0] actual,
                              input logic [31:0] expected);
        if (actual !== expected)
            $fatal(1, "%s: got %08h expected %08h", label_text, actual, expected);
    endtask
    task automatic program_word(input bit data_select, input integer addr,
                                input logic [31:0] value);
        @(negedge clk);
        mem_prog_we = 1;
        mem_prog_data_select = data_select;
        mem_prog_addr = 6'(addr);
        mem_prog_data = value;
        @(posedge clk); #1;
    endtask
    task automatic expect_access(input integer n, input bit write_enable,
                                 input integer addr, input logic [31:0] value);
        expected_write[n] = write_enable;
        expected_addr[n] = addr;
        expected_data[n] = value;
    endtask

    // Sample requests before the array memory's NBA update; inspect results afterward.
    always @(posedge clk) begin
        if (reset) begin
            if (dmem_read_en !== 0 || dmem_write_en !== 0 || dut.register_write_en !== 0)
                $fatal(1, "CPU side effects during reset/programming");
        end else if (checking) begin
            if (dmem_read_en === 1 && dmem_write_en === 1)
                $fatal(1, "Simultaneous read and write");
            if ((dmem_read_en !== 0 && dmem_read_en !== 1) ||
                (dmem_write_en !== 0 && dmem_write_en !== 1))
                $fatal(1, "Unknown memory enables");
            if (dmem_read_en || dmem_write_en) begin
                if (accesses >= 10) $fatal(1, "Unexpected extra memory transaction");
                check_word("transaction address", dmem_addr, expected_addr[accesses]);
                if (dmem_write_en !== expected_write[accesses])
                    $fatal(1, "Wrong transaction type at access %0d", accesses);
                if (dmem_write_en) begin
                    check_word("store data", dmem_write_data, expected_data[accesses]);
                    expected_memory[dmem_addr[7:2]] = expected_data[accesses];
                end else begin
                    #1;
                    check_word("array memory load result", dut.write_data, expected_data[accesses]);
                    if (!dut.memwb.valid || !dut.memwb.mem_to_reg)
                        $fatal(1, "Load data not paired with MEM/WB controls");
                end
                accesses = accesses + 1;
            end
        end
    end

    // Compare consumed responses, not speculative requests killed by redirects.
    always @(posedge clk) begin : check_fetch
        logic [5:0] sampled_addr;
        if (!reset && checking && dut.ifid_valid && dut.imem_resp_ready) begin
            sampled_addr = dut.ifid_pc[7:2];
            if (sampled_addr == 63) fetched_last_word = 1;
            check_word("instruction fetch", imem_value, program_words[sampled_addr]);
            fetches = fetches + 1;
        end
    end

    initial begin
        for (i = 0; i < 64; i = i + 1) begin
            program_words[i] = 32'h00000013; // nop
            expected_memory[i] = 32'ha5000000 ^ (32'(i) * 32'h01010101);
        end
        expected_memory[0] = 32'h89abcdef;
        expected_memory[1] = 32'h76543210;
        expected_memory[63] = 32'hfedcba98;
        program_words[0] = lw(1, 0, 0);
        program_words[1] = lw(2, 0, 4); // consecutive loads must not reuse stale data
        program_words[2] = sw(1, 0, 8); // immediate load-use store
        program_words[3] = sw(2, 0, 12);
        program_words[4] = lw(3, 0, 8);
        program_words[5] = lw(4, 0, 12);
        program_words[6] = lw(5, 0, 252); // highest valid data word
        program_words[7] = sw(1, 0, 252);
        program_words[8] = lw(6, 0, 252);
        program_words[9] = 32'h01000393; // addi x7,x0,16
        program_words[10] = sw(2, 7, -4); // base + negative offset
        program_words[11] = 32'h0fc00413; // addi x8,x0,252
        program_words[12] = 32'h00040067; // jalr x0,0(x8)
        program_words[63] = 32'h0000006f; // last instruction word: loop
        expect_access(0, 0, 0, 32'h89abcdef);
        expect_access(1, 0, 4, 32'h76543210);
        expect_access(2, 1, 8, 32'h89abcdef);
        expect_access(3, 1, 12, 32'h76543210);
        expect_access(4, 0, 8, 32'h89abcdef);
        expect_access(5, 0, 12, 32'h76543210);
        expect_access(6, 0, 252, 32'hfedcba98);
        expect_access(7, 1, 252, 32'h89abcdef);
        expect_access(8, 0, 252, 32'h89abcdef);
        expect_access(9, 1, 12, 32'h76543210);

        // Initialize every word, so unintended writes anywhere are detectable.
        for (i = 0; i < 64; i = i + 1) begin
            program_word(0, i, program_words[i]);
            program_word(1, i, expected_memory[i]);
        end
        // Disabled programming must leave both memories unchanged.
        @(negedge clk);
        mem_prog_we = 0;
        mem_prog_addr = 0;
        mem_prog_data = 0;
        repeat (2) @(negedge clk);
        for (i = 0; i < 64; i = i + 1) begin
            check_word("instruction programming", dut.imem_1.memory[i], program_words[i]);
            check_word("data programming", dmem_bus.dmem.memory[i], expected_memory[i]);
        end
        reset = 0;
        checking = 1;
        repeat (60) @(negedge clk);
        if (accesses != 10) $fatal(1, "Expected 10 accesses, got %0d", accesses);
        if (!fetched_last_word) $fatal(1, "Last instruction word never fetched");
        check_word("x1", dut.register_1.regs[1], 32'h89abcdef);
        check_word("x2", dut.register_1.regs[2], 32'h76543210);
        check_word("x3", dut.register_1.regs[3], 32'h89abcdef);
        check_word("x4", dut.register_1.regs[4], 32'h76543210);
        check_word("x5", dut.register_1.regs[5], 32'hfedcba98);
        check_word("x6", dut.register_1.regs[6], 32'h89abcdef);

        // Neither array memory may accept programming while execution is enabled.
        mem_prog_we = 1;
        mem_prog_addr = 63;
        mem_prog_data = 0;
        mem_prog_data_select = 0;
        repeat (4) @(negedge clk);
        mem_prog_data_select = 1;
        repeat (4) @(negedge clk);
        mem_prog_we = 0;
        reset = 1;
        checking = 0;
        repeat (2) @(negedge clk);
        check_word("reset PC", imem_addr, 0);
        for (i = 0; i < 64; i = i + 1) begin
            check_word($sformatf("instruction word %0d retained", i), dut.imem_1.memory[i], program_words[i]);
            check_word($sformatf("data word %0d retained", i), dmem_bus.dmem.memory[i], expected_memory[i]);
        end
        $display("PASS: CPU memory programming, fetch, LW/SW data/address/timing, boundaries, isolation and reset retention");
        $finish;
    end
    initial begin
        #30000;
        $fatal(1, "CPU memory test timed out");
    end
endmodule
