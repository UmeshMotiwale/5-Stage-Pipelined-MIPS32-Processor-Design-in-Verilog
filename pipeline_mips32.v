// =============================================================
//  5-Stage Pipelined MIPS32 Processor  (IF - ID - EX - MEM - WB)
//  Based on the reduced MIPS32 ISA taught in
//  "Hardware Modeling using Verilog" (NPTEL, IIT Kharagpur)
//
//  Instruction format (32-bit):
//    R-type : opcode[31:26] rs[25:21] rt[20:16] rd[15:11] unused[10:0]
//    I-type : opcode[31:26] rs[25:21] rt[20:16] immediate[15:0]
//
//  Opcodes implemented:
//    ADD 000000  SUB 000001  AND 000010  OR  000011
//    MUL 000100  SLT 000101
//    ADDI 000110  SUBI 000111  SLTI 001000
//    LW  001001  SW  001010
//    BEQZ 001011  BNEQZ 001100
//    HLT 111111
// =============================================================
`ifndef PIPELINE_MIPS32_V
`define PIPELINE_MIPS32_V

`define ADD   6'b000000
`define SUB   6'b000001
`define AND   6'b000010
`define OR    6'b000011
`define MUL   6'b000100
`define SLT   6'b000101
`define ADDI  6'b000110
`define SUBI  6'b000111
`define SLTI  6'b001000
`define LW    6'b001001
`define SW    6'b001010
`define BEQZ  6'b001011
`define BNEQZ 6'b001100
`define HLT   6'b111111

// -----------------------------------------------------------
// Register File : 32 x 32-bit registers, R0 hardwired to 0
// -----------------------------------------------------------
module reg_file (
    input  wire        clk,
    input  wire         we,
    input  wire  [4:0]  rs_addr,
    input  wire  [4:0]  rt_addr,
    input  wire  [4:0]  wr_addr,
    input  wire  [31:0] wr_data,
    output wire  [31:0] rs_data,
    output wire  [31:0] rt_data
);
    reg [31:0] regs [0:31];
    integer i;

    initial begin
        for (i = 0; i < 32; i = i + 1)
            regs[i] = 32'b0;
    end

    assign rs_data = (rs_addr == 5'd0) ? 32'b0 : regs[rs_addr];
    assign rt_data = (rt_addr == 5'd0) ? 32'b0 : regs[rt_addr];

    always @(posedge clk) begin
        if (we && wr_addr != 5'd0)
            regs[wr_addr] <= wr_data;
    end
endmodule

// -----------------------------------------------------------
// ALU
// -----------------------------------------------------------
module alu (
    input  wire [31:0] a,
    input  wire [31:0] b,
    input  wire [5:0]  opcode,
    output reg  [31:0] result,
    output wire        zero
);
    always @(*) begin
        case (opcode)
            `ADD, `ADDI, `LW, `SW : result = a + b;
            `SUB, `SUBI           : result = a - b;
            `AND                  : result = a & b;
            `OR                   : result = a | b;
            `MUL                  : result = a * b;
            `SLT, `SLTI           : result = (a < b) ? 32'd1 : 32'd0;
            default               : result = 32'b0;
        endcase
    end
    assign zero = (a == 32'b0);
endmodule

`endif
