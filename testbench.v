`include "pipeline_top.v"
`timescale 1ns/1ps

module testbench;

    reg clk, reset;

    pipeline_top DUT (.clk(clk), .reset(reset));

    // ---------------- clock generation ----------------
    initial clk = 0;
    always #5 clk = ~clk;

    // ---------------- program load ----------------
    // Sample program (deliberately creates a load-use hazard and an
    // R-type-after-R-type RAW hazard to exercise forwarding + stalling):
    //
    //  ADDI R1, R0, 5        R1 = 5
    //  ADDI R2, R0, 10       R2 = 10
    //  ADD  R3, R1, R2       R3 = 15          (RAW, forwarded from EX/MEM)
    //  SW   R3, 0(R0)        MEM[0] = 15
    //  LW   R4, 0(R0)        R4 = 15
    //  SUB  R5, R4, R1       R5 = 10          (load-use hazard -> 1 stall)
    //  BEQZ R0, DONE         always taken (R0 == 0)
    //  ADDI R9, R0, 99       (in branch-delay slot; should be flushed/skipped)
    // DONE:
    //  ADDI R6, R0, 1
    //  HLT

    initial begin
        // ADDI R1,R0,5   -> opcode 000110, rs=00000, rt=00001, imm=5
        DUT.instr_mem[0]  = {6'b000110, 5'd0, 5'd1, 16'd5};
        // ADDI R2,R0,10
        DUT.instr_mem[1]  = {6'b000110, 5'd0, 5'd2, 16'd10};
        // ADD R3,R1,R2   -> opcode 000000, rs=1, rt=2, rd=3
        DUT.instr_mem[2]  = {6'b000000, 5'd1, 5'd2, 5'd3, 11'b0};
        // SW R3,0(R0)    -> opcode 001010, rs=0(base), rt=3(data), imm=0
        DUT.instr_mem[3]  = {6'b001010, 5'd0, 5'd3, 16'd0};
        // LW R4,0(R0)    -> opcode 001001, rs=0(base), rt=4(dest), imm=0
        DUT.instr_mem[4]  = {6'b001001, 5'd0, 5'd4, 16'd0};
        // SUB R5,R4,R1   -> load-use hazard on R4
        DUT.instr_mem[5]  = {6'b000001, 5'd4, 5'd1, 5'd5, 11'b0};
        // BEQZ R0, +1 (skip next instr)  -> opcode 001011, rs=0, imm=1 (word offset from pc+4)
        DUT.instr_mem[6]  = {6'b001011, 5'd0, 5'd0, 16'd1};
        // ADDI R9,R0,99  (should be flushed - branch-delay slot, not executed)
        DUT.instr_mem[7]  = {6'b000110, 5'd0, 5'd9, 16'd99};
        // DONE: ADDI R6,R0,1
        DUT.instr_mem[8]  = {6'b000110, 5'd0, 5'd6, 16'd1};
        // HLT
        DUT.instr_mem[9]  = {6'b111111, 26'b0};
    end

    // ---------------- reset & run ----------------
    integer cycle;
    initial begin
        reset = 1;
        cycle = 0;
        #12 reset = 0;

        // run for enough cycles to drain the pipeline
        repeat (25) begin
            @(posedge clk);
            cycle = cycle + 1;
            $display("Cycle %0d | PC=%0d | IF/ID instr=%h | stall=%b | branch_taken=%b",
                      cycle, DUT.pc, DUT.if_id_instr, DUT.stall_bubble, DUT.branch_taken);
        end

        $display("\n--------- Final Register File ----------");
        $display("R1 = %0d (expect 5)",  DUT.RF.regs[1]);
        $display("R2 = %0d (expect 10)", DUT.RF.regs[2]);
        $display("R3 = %0d (expect 15)", DUT.RF.regs[3]);
        $display("R4 = %0d (expect 15)", DUT.RF.regs[4]);
        $display("R5 = %0d (expect 10)", DUT.RF.regs[5]);
        $display("R6 = %0d (expect 1)",  DUT.RF.regs[6]);
        $display("R9 = %0d (expect 0, branch-delay slot flushed)", DUT.RF.regs[9]);
        $display("MEM[0] = %0d (expect 15)", DUT.data_mem[0]);

        $finish;
    end

    // waveform dump for GTKWave / EDA Playground
    initial begin
        $dumpfile("pipeline_wave.vcd");
        $dumpvars(0, testbench);
    end

endmodule
