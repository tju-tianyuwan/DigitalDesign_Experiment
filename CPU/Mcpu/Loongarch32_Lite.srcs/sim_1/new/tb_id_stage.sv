`include "defines.v"
`timescale 1ns/1ps

/* ID 级模块级测试：17 条指令逐条译码比对
 * 指令编码取自 loongarch32r-linux-gnusf-objdump 反汇编真值
 * 期望的 src2：立即数类为扩展后的立即数，寄存器类为 rd2=0x22222222
 */
module tb_id_stage;

    reg               valid_i;
    reg  [`INST_ADDR_BUS] pc_i;
    reg  [`INST_BUS]      inst_i;
    reg  [`REG_BUS]       rd1, rd2;

    wire                  valid_o;
    wire [`INST_ADDR_BUS] pc_o;
    wire [`ALUTYPE_BUS]   alutype;
    wire [`ALUOP_BUS]     aluop;
    wire [`REG_BUS]       src1, src2;
    wire [`REG_ADDR_BUS]  wa;
    wire                  wreg;
    wire                  mem_read, mem_write;
    wire [`MEMW_BUS]      mem_width;
    wire                  wb_sel;
    wire                  branch, beq;
    wire [`INST_ADDR_BUS] br_target;
    wire [`REG_ADDR_BUS]  ra1, ra2;
    wire                  use_rs1, use_rs2;
    wire [`INST_ADDR_BUS] dbg;

    integer errs = 0;
    integer i;

    id_stage dut (
        .id_valid_i(valid_i), .id_pc_i(pc_i), .id_inst_i(inst_i),
        .rd1(rd1), .rd2(rd2),
        .id_valid_o(valid_o), .id_pc_o(pc_o),
        .id_alutype_o(alutype), .id_aluop_o(aluop),
        .id_src1_o(src1), .id_src2_o(src2),
        .id_wa_o(wa), .id_wreg_o(wreg),
        .id_mem_read_o(mem_read), .id_mem_write_o(mem_write),
        .id_mem_width_o(mem_width), .id_wb_sel_o(wb_sel),
        .id_branch_o(branch), .id_beq_o(beq),
        .id_branch_target_o(br_target),
        .ra1(ra1), .ra2(ra2),
        .id_use_rs1_o(use_rs1), .id_use_rs2_o(use_rs2),
        .debug_wb_pc(dbg)
    );

    // 小端重排：把真实编码翻转成指令存储器给出的形式
    function automatic [`INST_BUS] bswap(input [`INST_BUS] w);
        bswap = {w[7:0], w[15:8], w[23:16], w[31:24]};
    endfunction

    // 期望值表
    localparam N = 18;
    reg [31:0] w_tab   [0:N-1];
    reg [2:0]  at_tab  [0:N-1];
    reg [7:0]  op_tab  [0:N-1];
    reg [0:0]  wr_tab  [0:N-1];
    reg [0:0]  mr_tab  [0:N-1];
    reg [0:0]  mw_tab  [0:N-1];
    reg [1:0]  wid_tab [0:N-1];
    reg [0:0]  wbs_tab [0:N-1];
    reg [4:0]  r1_tab  [0:N-1];
    reg [4:0]  r2_tab  [0:N-1];
    reg [31:0] s2_tab  [0:N-1];
    reg [0:0]  br_tab  [0:N-1];
    reg [0:0]  beq_tab [0:N-1];
    reg [31:0] tgt_tab [0:N-1];
    reg [8*24-1:0] nm_tab [0:N-1];

    initial begin
        //                    指令编码      alutype        aluop   wreg mread mwrite width     wbsel  ra1 ra2  src2            br beq  分支目标
        w_tab[0]=32'h02819004; at_tab[0]=`ARITH; op_tab[0]=`LoongArch32_ADDI_W;  wr_tab[0]=1; mr_tab[0]=0; mw_tab[0]=0; wid_tab[0]=`MW_NONE; wbs_tab[0]=0; r1_tab[0]=0;  r2_tab[0]=0;  s2_tab[0]=32'd100;        br_tab[0]=0; beq_tab[0]=0; nm_tab[0]="addi.w";
        w_tab[1]=32'h00101085; at_tab[1]=`ARITH; op_tab[1]=`LoongArch32_ADD_W;   wr_tab[1]=1; mr_tab[1]=0; mw_tab[1]=0; wid_tab[1]=`MW_NONE; wbs_tab[1]=0; r1_tab[1]=4;  r2_tab[1]=4;  s2_tab[1]=32'h22222222;   br_tab[1]=0; beq_tab[1]=0; nm_tab[1]="add.w";
        w_tab[2]=32'h142468a6; at_tab[2]=`MOVE;  op_tab[2]=`LoongArch32_LU12I_W; wr_tab[2]=1; mr_tab[2]=0; mw_tab[2]=0; wid_tab[2]=`MW_NONE; wbs_tab[2]=0; r1_tab[2]=0;  r2_tab[2]=0;  s2_tab[2]=32'h12345000;   br_tab[2]=0; beq_tab[2]=0; nm_tab[2]="lu12i.w";
        w_tab[3]=32'h1c000007; at_tab[3]=`ARITH; op_tab[3]=`LoongArch32_PCADDU12I;wr_tab[3]=1;mr_tab[3]=0; mw_tab[3]=0; wid_tab[3]=`MW_NONE; wbs_tab[3]=0; r1_tab[3]=0;  r2_tab[3]=0;  s2_tab[3]=32'h0;          br_tab[3]=0; beq_tab[3]=0; nm_tab[3]="pcaddu12i";
        w_tab[4]=32'h00151488; at_tab[4]=`LOGIC; op_tab[4]=`LoongArch32_OR;      wr_tab[4]=1; mr_tab[4]=0; mw_tab[4]=0; wid_tab[4]=`MW_NONE; wbs_tab[4]=0; r1_tab[4]=4;  r2_tab[4]=5;  s2_tab[4]=32'h22222222;   br_tab[4]=0; beq_tab[4]=0; nm_tab[4]="or";
        w_tab[5]=32'h03bffc09; at_tab[5]=`LOGIC; op_tab[5]=`LoongArch32_ORI;     wr_tab[5]=1; mr_tab[5]=0; mw_tab[5]=0; wid_tab[5]=`MW_NONE; wbs_tab[5]=0; r1_tab[5]=0;  r2_tab[5]=0;  s2_tab[5]=32'h00000fff;   br_tab[5]=0; beq_tab[5]=0; nm_tab[5]="ori";
        w_tab[6]=32'h0343fc8a; at_tab[6]=`LOGIC; op_tab[6]=`LoongArch32_ANDI;    wr_tab[6]=1; mr_tab[6]=0; mw_tab[6]=0; wid_tab[6]=`MW_NONE; wbs_tab[6]=0; r1_tab[6]=4;  r2_tab[6]=0;  s2_tab[6]=32'h000000ff;   br_tab[6]=0; beq_tab[6]=0; nm_tab[6]="andi";
        w_tab[7]=32'h0015948b; at_tab[7]=`LOGIC; op_tab[7]=`LoongArch32_XOR;     wr_tab[7]=1; mr_tab[7]=0; mw_tab[7]=0; wid_tab[7]=`MW_NONE; wbs_tab[7]=0; r1_tab[7]=4;  r2_tab[7]=5;  s2_tab[7]=32'h22222222;   br_tab[7]=0; beq_tab[7]=0; nm_tab[7]="xor";
        w_tab[8]=32'h58001085; at_tab[8]=`ARITH; op_tab[8]=`LoongArch32_SUBU;    wr_tab[8]=0; mr_tab[8]=0; mw_tab[8]=0; wid_tab[8]=`MW_NONE; wbs_tab[8]=0; r1_tab[8]=4;  r2_tab[8]=5;  s2_tab[8]=32'h22222222;   br_tab[8]=1; beq_tab[8]=1; nm_tab[8]="beq";
        w_tab[9]=32'h5ffff085; at_tab[9]=`ARITH; op_tab[9]=`LoongArch32_SUBU;    wr_tab[9]=0; mr_tab[9]=0; mw_tab[9]=0; wid_tab[9]=`MW_NONE; wbs_tab[9]=0; r1_tab[9]=4;  r2_tab[9]=5;  s2_tab[9]=32'h22222222;   br_tab[9]=1; beq_tab[9]=0; nm_tab[9]="bne";
        w_tab[10]=32'h298000a4; at_tab[10]=`ARITH; op_tab[10]=`LoongArch32_ST_W; wr_tab[10]=0; mr_tab[10]=0; mw_tab[10]=1; wid_tab[10]=`MW_WORD; wbs_tab[10]=0; r1_tab[10]=5; r2_tab[10]=4; s2_tab[10]=32'h0;        br_tab[10]=0; beq_tab[10]=0; nm_tab[10]="st.w";
        w_tab[11]=32'h28801086; at_tab[11]=`ARITH; op_tab[11]=`LoongArch32_LD_W; wr_tab[11]=1; mr_tab[11]=1; mw_tab[11]=0; wid_tab[11]=`MW_WORD; wbs_tab[11]=1; r1_tab[11]=4; r2_tab[11]=0; s2_tab[11]=32'd4;       br_tab[11]=0; beq_tab[11]=0; nm_tab[11]="ld.w";
        w_tab[12]=32'h290004a4; at_tab[12]=`ARITH; op_tab[12]=`LoongArch32_ST_B; wr_tab[12]=0; mr_tab[12]=0; mw_tab[12]=1; wid_tab[12]=`MW_BYTE; wbs_tab[12]=0; r1_tab[12]=5; r2_tab[12]=4; s2_tab[12]=32'd1;       br_tab[12]=0; beq_tab[12]=0; nm_tab[12]="st.b";
        w_tab[13]=32'h283ffc86; at_tab[13]=`ARITH; op_tab[13]=`LoongArch32_LD_B; wr_tab[13]=1; mr_tab[13]=1; mw_tab[13]=0; wid_tab[13]=`MW_BYTE; wbs_tab[13]=1; r1_tab[13]=4; r2_tab[13]=0; s2_tab[13]=32'hffffffff; br_tab[13]=0; beq_tab[13]=0; nm_tab[13]="ld.b";
        w_tab[14]=32'h0012148c; at_tab[14]=`ARITH; op_tab[14]=`LoongArch32_SLT;   wr_tab[14]=1; mr_tab[14]=0; mw_tab[14]=0; wid_tab[14]=`MW_NONE; wbs_tab[14]=0; r1_tab[14]=4; r2_tab[14]=5; s2_tab[14]=32'h22222222; br_tab[14]=0; beq_tab[14]=0; nm_tab[14]="slt";
        w_tab[15]=32'h0012948d; at_tab[15]=`ARITH; op_tab[15]=`LoongArch32_SLTU;  wr_tab[15]=1; mr_tab[15]=0; mw_tab[15]=0; wid_tab[15]=`MW_NONE; wbs_tab[15]=0; r1_tab[15]=4; r2_tab[15]=5; s2_tab[15]=32'h22222222; br_tab[15]=0; beq_tab[15]=0; nm_tab[15]="sltu";
        w_tab[16]=32'h0017148e; at_tab[16]=`SHIFT; op_tab[16]=`LoongArch32_SLL;   wr_tab[16]=1; mr_tab[16]=0; mw_tab[16]=0; wid_tab[16]=`MW_NONE; wbs_tab[16]=0; r1_tab[16]=4; r2_tab[16]=5; s2_tab[16]=32'h22222222; br_tab[16]=0; beq_tab[16]=0; nm_tab[16]="sll.w";
        w_tab[17]=32'h00000000; at_tab[17]=`NOP;   op_tab[17]=8'h00;              wr_tab[17]=0; mr_tab[17]=0; mw_tab[17]=0; wid_tab[17]=`MW_NONE; wbs_tab[17]=0; r1_tab[17]=0; r2_tab[17]=0; s2_tab[17]=32'h22222222; br_tab[17]=0; beq_tab[17]=0; nm_tab[17]="unknown";

        valid_i = 1'b1; pc_i = 32'h8000_0000;
        rd1 = 32'h1111_1111; rd2 = 32'h2222_2222;

        // 分支目标：beq +16 -> pc+16；bne -16 -> pc-16
        for (i = 0; i < N; i = i + 1) tgt_tab[i] = pc_i;
        tgt_tab[8]  = 32'h8000_0010;
        tgt_tab[9]  = 32'h7fff_fff0;

        for (i = 0; i < N; i = i + 1) begin
            inst_i = bswap(w_tab[i]);
            #1;
            if (valid_o !== (w_tab[i] != 32'h0)) begin errs=errs+1;
                $display("FAIL  %0s: valid=%b", nm_tab[i], valid_o); end
            if (aluop !== op_tab[i]) begin errs=errs+1;
                $display("FAIL  %0s: aluop=0x%02x 期望 0x%02x", nm_tab[i], aluop, op_tab[i]); end
            if (alutype !== at_tab[i]) begin errs=errs+1;
                $display("FAIL  %0s: alutype=%b 期望 %b", nm_tab[i], alutype, at_tab[i]); end
            if (wreg !== wr_tab[i]) begin errs=errs+1;
                $display("FAIL  %0s: wreg=%b 期望 %b", nm_tab[i], wreg, wr_tab[i]); end
            if (mem_read !== mr_tab[i]) begin errs=errs+1;
                $display("FAIL  %0s: mem_read=%b", nm_tab[i], mem_read); end
            if (mem_write !== mw_tab[i]) begin errs=errs+1;
                $display("FAIL  %0s: mem_write=%b", nm_tab[i], mem_write); end
            if (mem_width !== wid_tab[i]) begin errs=errs+1;
                $display("FAIL  %0s: mem_width=%b 期望 %b", nm_tab[i], mem_width, wid_tab[i]); end
            if (wb_sel !== wbs_tab[i]) begin errs=errs+1;
                $display("FAIL  %0s: wb_sel=%b", nm_tab[i], wb_sel); end
            if (ra1 !== r1_tab[i]) begin errs=errs+1;
                $display("FAIL  %0s: ra1=%0d 期望 %0d", nm_tab[i], ra1, r1_tab[i]); end
            if (ra2 !== r2_tab[i]) begin errs=errs+1;
                $display("FAIL  %0s: ra2=%0d 期望 %0d", nm_tab[i], ra2, r2_tab[i]); end
            if (src2 !== s2_tab[i]) begin errs=errs+1;
                $display("FAIL  %0s: src2=0x%08x 期望 0x%08x", nm_tab[i], src2, s2_tab[i]); end
            if (branch !== br_tab[i]) begin errs=errs+1;
                $display("FAIL  %0s: branch=%b", nm_tab[i], branch); end
            if (beq !== beq_tab[i]) begin errs=errs+1;
                $display("FAIL  %0s: beq=%b", nm_tab[i], beq); end
            if (br_target !== tgt_tab[i]) begin errs=errs+1;
                $display("FAIL  %0s: br_target=0x%08x 期望 0x%08x", nm_tab[i], br_target, tgt_tab[i]); end
            if (pc_o !== pc_i) begin errs=errs+1; $display("FAIL  %0s: pc not passed", nm_tab[i]); end
            $display("checked %-9s ra1=%0d ra2=%0d imm=0x%08x", nm_tab[i], ra1, ra2, src2);
        end

        if (errs == 0) $display("\nALL PASS: 0 failed");
        else           $display("\nFAILED: %0d errors", errs);
        $finish;
    end

endmodule
