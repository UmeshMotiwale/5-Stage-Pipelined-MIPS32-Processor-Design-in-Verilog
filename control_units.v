`include "pipeline_mips32.v"

`ifndef CONTROL_UNITS_V
`define CONTROL_UNITS_V

// -----------------------------------------------------------
// Control Unit  (combinational, decoded in ID stage)
// -----------------------------------------------------------
module control_unit (
    input  wire [5:0] opcode,
    output reg         reg_write,   // write to register file in WB
    output reg         mem_read,    // load
    output reg         mem_write,   // store
    output reg         mem_to_reg,  // WB mux: 1 = data from memory
    output reg         alu_src,     // 1 = second ALU operand is immediate
    output reg         reg_dst,     // 1 = destination reg is rd (R-type), 0 = rt (I-type)
    output reg         branch,      // is a branch instruction
    output reg         branch_ne,   // 1 = BNEQZ, 0 = BEQZ
    output reg         halt
);
    always @(*) begin
        // defaults
        reg_write = 0; mem_read = 0; mem_write = 0; mem_to_reg = 0;
        alu_src = 0; reg_dst = 0; branch = 0; branch_ne = 0; halt = 0;

        case (opcode)
            `ADD, `SUB, `AND, `OR, `MUL, `SLT: begin
                reg_write = 1; reg_dst = 1;               // R-type
            end
            `ADDI, `SUBI, `SLTI: begin
                reg_write = 1; alu_src = 1;                // I-type ALU imm
            end
            `LW: begin
                reg_write = 1; alu_src = 1; mem_read = 1; mem_to_reg = 1;
            end
            `SW: begin
                alu_src = 1; mem_write = 1;
            end
            `BEQZ: begin
                branch = 1; branch_ne = 0;
            end
            `BNEQZ: begin
                branch = 1; branch_ne = 1;
            end
            `HLT: begin
                halt = 1;
            end
            default: ; // NOP / unrecognized
        endcase
    end
endmodule

// -----------------------------------------------------------
// Hazard Detection Unit  -> stalls IF and ID on load-use hazard
// -----------------------------------------------------------
module hazard_unit (
    input  wire        id_ex_mem_read,
    input  wire [4:0]  id_ex_rt,
    input  wire [4:0]  if_id_rs,
    input  wire [4:0]  if_id_rt,
    output reg          pc_write,
    output reg          if_id_write,
    output reg          stall_bubble   // insert NOP into ID/EX
);
    always @(*) begin
        if (id_ex_mem_read &&
            ((id_ex_rt == if_id_rs) || (id_ex_rt == if_id_rt)) &&
            (id_ex_rt != 5'd0)) begin
            // load-use hazard: freeze PC and IF/ID, bubble ID/EX
            pc_write     = 0;
            if_id_write  = 0;
            stall_bubble = 1;
        end else begin
            pc_write     = 1;
            if_id_write  = 1;
            stall_bubble = 0;
        end
    end
endmodule

// -----------------------------------------------------------
// Forwarding Unit -> resolves RAW hazards into the EX stage
// -----------------------------------------------------------
module forwarding_unit (
    input  wire [4:0] id_ex_rs,
    input  wire [4:0] id_ex_rt,
    input  wire [4:0] ex_mem_rd,
    input  wire        ex_mem_reg_write,
    input  wire [4:0] mem_wb_rd,
    input  wire        mem_wb_reg_write,
    output reg  [1:0] forward_a,   // 00: reg file, 10: EX/MEM, 01: MEM/WB
    output reg  [1:0] forward_b
);
    always @(*) begin
        forward_a = 2'b00;
        forward_b = 2'b00;

        // EX hazard (highest priority - most recent result)
        if (ex_mem_reg_write && (ex_mem_rd != 5'd0) && (ex_mem_rd == id_ex_rs))
            forward_a = 2'b10;
        else if (mem_wb_reg_write && (mem_wb_rd != 5'd0) && (mem_wb_rd == id_ex_rs))
            forward_a = 2'b01;

        if (ex_mem_reg_write && (ex_mem_rd != 5'd0) && (ex_mem_rd == id_ex_rt))
            forward_b = 2'b10;
        else if (mem_wb_reg_write && (mem_wb_rd != 5'd0) && (mem_wb_rd == id_ex_rt))
            forward_b = 2'b01;
    end
endmodule

`endif
