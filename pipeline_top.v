`include "pipeline_mips32.v"
`include "control_units.v"

`ifndef PIPELINE_TOP_V
`define PIPELINE_TOP_V

module pipeline_top (
    input  wire clk,
    input  wire reset
);

    // ---------------- Instruction & Data Memory -----------------
    reg [31:0] instr_mem [0:255];
    reg [31:0] data_mem  [0:255];

    // =================================================================
    //  IF STAGE
    // =================================================================
    reg  [31:0] pc;
    wire [31:0] pc_plus4 = pc + 32'd4;
    wire [31:0] instr_if = instr_mem[pc[9:2]];

    wire        pc_write, if_id_write, stall_bubble;
    wire        branch_taken;
    wire [31:0] branch_target;

    wire [31:0] next_pc = branch_taken ? branch_target : pc_plus4;

    always @(posedge clk or posedge reset) begin
        if (reset)
            pc <= 32'b0;
        else if (pc_write)
            pc <= next_pc;
    end

    // ---------------- IF/ID pipeline register -----------------
    reg [31:0] if_id_instr, if_id_pc4;
    always @(posedge clk or posedge reset) begin
        if (reset || branch_taken) begin
            if_id_instr <= 32'b0;          // flush on taken branch
            if_id_pc4   <= 32'b0;
        end else if (if_id_write) begin
            if_id_instr <= instr_if;
            if_id_pc4   <= pc_plus4;
        end
    end

    // =================================================================
    //  ID STAGE
    // =================================================================
    wire [5:0] opcode_id = if_id_instr[31:26];
    wire [4:0] rs_id     = if_id_instr[25:21];
    wire [4:0] rt_id     = if_id_instr[20:16];
    wire [4:0] rd_id     = if_id_instr[15:11];
    wire [15:0] imm_id   = if_id_instr[15:0];
    wire [31:0] imm_ext  = {{16{imm_id[15]}}, imm_id};

    wire        reg_write_id, mem_read_id, mem_write_id, mem_to_reg_id;
    wire        alu_src_id, reg_dst_id, branch_id, branch_ne_id, halt_id;

    control_unit CU (
        .opcode(opcode_id), .reg_write(reg_write_id), .mem_read(mem_read_id),
        .mem_write(mem_write_id), .mem_to_reg(mem_to_reg_id), .alu_src(alu_src_id),
        .reg_dst(reg_dst_id), .branch(branch_id), .branch_ne(branch_ne_id), .halt(halt_id)
    );

    wire [31:0] rs_data_id, rt_data_id;
    wire        reg_write_wb;
    wire [4:0]  wb_addr;
    wire [31:0] wb_data;

    reg_file RF (
        .clk(clk), .we(reg_write_wb), .rs_addr(rs_id), .rt_addr(rt_id),
        .wr_addr(wb_addr), .wr_data(wb_data),
        .rs_data(rs_data_id), .rt_data(rt_data_id)
    );

    // Branch resolved early (in ID) to minimise branch penalty
    assign branch_target = if_id_pc4 + (imm_ext << 2);
    assign branch_taken  = branch_id &&
                            (branch_ne_id ? (rs_data_id != 32'b0) : (rs_data_id == 32'b0));

    hazard_unit HU (
        .id_ex_mem_read(mem_read_ex), .id_ex_rt(rt_ex),
        .if_id_rs(rs_id), .if_id_rt(rt_id),
        .pc_write(pc_write), .if_id_write(if_id_write), .stall_bubble(stall_bubble)
    );

    // ---------------- ID/EX pipeline register -----------------
    reg reg_write_ex_r, mem_read_ex_r, mem_write_ex_r, mem_to_reg_ex_r;
    reg alu_src_ex_r, reg_dst_ex_r;
    reg [31:0] rs_data_ex_r, rt_data_ex_r, imm_ex_r;
    reg [4:0]  rs_ex_r, rt_ex_r, rd_ex_r;
    reg [5:0]  opcode_ex_r;

    always @(posedge clk or posedge reset) begin
        if (reset || stall_bubble) begin
            reg_write_ex_r <= 0; mem_read_ex_r <= 0; mem_write_ex_r <= 0;
            mem_to_reg_ex_r <= 0; alu_src_ex_r <= 0; reg_dst_ex_r <= 0;
            opcode_ex_r <= 6'b0;
            rs_data_ex_r <= 0; rt_data_ex_r <= 0; imm_ex_r <= 0;
            rs_ex_r <= 0; rt_ex_r <= 0; rd_ex_r <= 0;
        end else begin
            reg_write_ex_r  <= reg_write_id;
            mem_read_ex_r   <= mem_read_id;
            mem_write_ex_r  <= mem_write_id;
            mem_to_reg_ex_r <= mem_to_reg_id;
            alu_src_ex_r    <= alu_src_id;
            reg_dst_ex_r    <= reg_dst_id;
            opcode_ex_r     <= opcode_id;
            rs_data_ex_r    <= rs_data_id;
            rt_data_ex_r    <= rt_data_id;
            imm_ex_r        <= imm_ext;
            rs_ex_r         <= rs_id;
            rt_ex_r         <= rt_id;
            rd_ex_r         <= rd_id;
        end
    end

    // =================================================================
    //  EX STAGE
    // =================================================================
    wire reg_write_ex  = reg_write_ex_r;
    wire mem_read_ex   = mem_read_ex_r;
    wire mem_write_ex  = mem_write_ex_r;
    wire mem_to_reg_ex = mem_to_reg_ex_r;
    wire [4:0] rt_ex   = rt_ex_r;

    wire [4:0] dest_reg_ex = reg_dst_ex_r ? rd_ex_r : rt_ex_r;

    wire [1:0] forward_a, forward_b;
    forwarding_unit FU (
        .id_ex_rs(rs_ex_r), .id_ex_rt(rt_ex_r),
        .ex_mem_rd(dest_reg_mem), .ex_mem_reg_write(reg_write_mem),
        .mem_wb_rd(wb_addr),      .mem_wb_reg_write(reg_write_wb),
        .forward_a(forward_a), .forward_b(forward_b)
    );

    wire [31:0] alu_in_a_pre = (forward_a == 2'b10) ? ex_mem_alu_result :
                               (forward_a == 2'b01) ? wb_data : rs_data_ex_r;
    wire [31:0] alu_in_b_pre = (forward_b == 2'b10) ? ex_mem_alu_result :
                               (forward_b == 2'b01) ? wb_data : rt_data_ex_r;

    wire [31:0] alu_b = alu_src_ex_r ? imm_ex_r : alu_in_b_pre;
    wire [31:0] alu_result_ex;
    wire        alu_zero_ex;

    alu ALU (
        .a(alu_in_a_pre), .b(alu_b), .opcode(opcode_ex_r),
        .result(alu_result_ex), .zero(alu_zero_ex)
    );

    // ---------------- EX/MEM pipeline register -----------------
    reg reg_write_mem_r, mem_read_mem_r, mem_write_mem_r, mem_to_reg_mem_r;
    reg [31:0] alu_result_mem_r, store_data_mem_r;
    reg [4:0]  dest_reg_mem_r;

    always @(posedge clk or posedge reset) begin
        if (reset) begin
            reg_write_mem_r <= 0; mem_read_mem_r <= 0; mem_write_mem_r <= 0;
            mem_to_reg_mem_r <= 0; alu_result_mem_r <= 0; store_data_mem_r <= 0;
            dest_reg_mem_r <= 0;
        end else begin
            reg_write_mem_r  <= reg_write_ex;
            mem_read_mem_r   <= mem_read_ex;
            mem_write_mem_r  <= mem_write_ex;
            mem_to_reg_mem_r <= mem_to_reg_ex;
            alu_result_mem_r <= alu_result_ex;
            store_data_mem_r <= alu_in_b_pre;   // value to store (forwarded)
            dest_reg_mem_r   <= dest_reg_ex;
        end
    end

    // =================================================================
    //  MEM STAGE
    // =================================================================
    wire reg_write_mem   = reg_write_mem_r;
    wire mem_read_mem    = mem_read_mem_r;
    wire mem_write_mem   = mem_write_mem_r;
    wire mem_to_reg_mem  = mem_to_reg_mem_r;
    wire [31:0] ex_mem_alu_result = alu_result_mem_r;
    wire [4:0]  dest_reg_mem      = dest_reg_mem_r;

    wire [31:0] mem_read_data = data_mem[ex_mem_alu_result[9:2]];

    always @(posedge clk) begin
        if (mem_write_mem)
            data_mem[ex_mem_alu_result[9:2]] <= store_data_mem_r;
    end

    // ---------------- MEM/WB pipeline register -----------------
    reg reg_write_wb_r, mem_to_reg_wb_r;
    reg [31:0] alu_result_wb_r, mem_data_wb_r;
    reg [4:0]  dest_reg_wb_r;

    always @(posedge clk or posedge reset) begin
        if (reset) begin
            reg_write_wb_r <= 0; mem_to_reg_wb_r <= 0;
            alu_result_wb_r <= 0; mem_data_wb_r <= 0; dest_reg_wb_r <= 0;
        end else begin
            reg_write_wb_r  <= reg_write_mem;
            mem_to_reg_wb_r <= mem_to_reg_mem;
            alu_result_wb_r <= ex_mem_alu_result;
            mem_data_wb_r   <= mem_read_data;
            dest_reg_wb_r   <= dest_reg_mem;
        end
    end

    // =================================================================
    //  WB STAGE
    // =================================================================
    assign reg_write_wb = reg_write_wb_r;
    assign wb_addr       = dest_reg_wb_r;
    assign wb_data        = mem_to_reg_wb_r ? mem_data_wb_r : alu_result_wb_r;

    // ------------- simple HLT detection (stops the testbench) --------
    wire halted = halt_id;

endmodule

`endif
