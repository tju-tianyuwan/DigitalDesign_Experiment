`include "defines.v"

/*------------------------------------------------------------------
 * ID 级：译码 + 操作数准备 + 分支目标计算
 *   覆盖 17 条指令：14 条必做 + 3 条自选（slt / sltu / sll.w）
 *   必做：addi.w add.w lu12i.w pcaddu12i or ori andi xor beq bne st.w ld.w st.b ld.b
 *   自选：slt  sltu  sll.w（若组内改选，只改本节三处译码与 defines 编码）
 *   注：指令字按工程既有小端方式先做字节重排。
 *------------------------------------------------------------------*/
module id_stage(

    input  wire                   id_valid_i,
    input  wire [`INST_ADDR_BUS]  id_pc_i,
    input  wire [`INST_BUS     ]  id_inst_i,
    input  wire [`REG_BUS      ]  rd1,
    input  wire [`REG_BUS      ]  rd2,

    // 送至 ID/EXE 级间寄存器
    output wire                   id_valid_o,
    output wire [`INST_ADDR_BUS]  id_pc_o,
    output wire [`ALUTYPE_BUS  ]  id_alutype_o,
    output wire [`ALUOP_BUS    ]  id_aluop_o,
    output wire [`REG_BUS      ]  id_src1_o,
    output wire [`REG_BUS      ]  id_src2_o,
    output wire [`REG_ADDR_BUS ]  id_wa_o,
    output wire                   id_wreg_o,
    output wire                   id_mem_read_o,
    output wire                   id_mem_write_o,
    output wire [`MEMW_BUS     ]  id_mem_width_o,
    output wire                   id_wb_sel_o,
    output wire                   id_branch_o,
    output wire                   id_beq_o,
    output wire [`INST_ADDR_BUS]  id_branch_target_o,

    // 送寄存器堆与冒险检测
    output wire [`REG_ADDR_BUS ]  ra1,
    output wire [`REG_ADDR_BUS ]  ra2,
    output wire                   id_use_rs1_o,
    output wire                   id_use_rs2_o,

    output wire [`INST_ADDR_BUS]  debug_wb_pc
    );

    /*---------------- 0. 小端字节重排与字段提取 ----------------*/
    wire [`INST_BUS] inst;
    assign inst = {id_inst_i[7:0], id_inst_i[15:8], id_inst_i[23:16], id_inst_i[31:24]};

    wire [16:0] op3r   = inst[31:15];   // 3R 型操作码
    wire [9:0]  opi12  = inst[31:22];   // 2RI12 型操作码
    wire [6:0]  opi20  = inst[31:25];   // 1RI20 型操作码
    wire [5:0]  opbr   = inst[31:26];   // 分支型操作码

    wire [4:0]  rd     = inst[4 : 0];
    wire [4:0]  rj     = inst[9 : 5];
    wire [4:0]  rk     = inst[14:10];
    wire [11:0] imm12  = inst[21:10];
    wire [19:0] imm20  = inst[24:5];
    wire [15:0] offs16 = inst[25:10];

    /*---------------- 1. 第一级译码：指令识别 ----------------*/
    // ---- 3R 型 ----
    wire inst_add_w  = (op3r == 17'h00020);
    wire inst_slt    = (op3r == 17'h00024);   // 自选
    wire inst_sltu   = (op3r == 17'h00025);   // 自选
    wire inst_or     = (op3r == 17'h0002a);
    wire inst_xor    = (op3r == 17'h0002b);
    wire inst_sll_w  = (op3r == 17'h0002e);   // 自选（objdump 真值 0x0017148E）

    // ---- 2RI12 型 ----
    wire inst_addi_w = (opi12 == 10'h00a);
    wire inst_andi   = (opi12 == 10'h00d);
    wire inst_ori    = (opi12 == 10'h00e);
    wire inst_ld_b   = (opi12 == 10'h0a0);
    wire inst_ld_w   = (opi12 == 10'h0a2);
    wire inst_st_b   = (opi12 == 10'h0a4);
    wire inst_st_w   = (opi12 == 10'h0a6);

    // ---- 1RI20 型（opcode 取 [31:25] 共 7 位：lu12i.w=0001010，pcaddu12i=0001110）----
    wire inst_lu12i  = (opi20 == 7'h0a);
    wire inst_pcadd  = (opi20 == 7'h0e);

    // ---- 分支型 ----
    wire inst_beq    = (opbr  == 6'h16);
    wire inst_bne    = (opbr  == 6'h17);

    wire inst_3r     = inst_add_w | inst_or | inst_xor | inst_slt | inst_sltu | inst_sll_w;
    wire inst_ld     = inst_ld_w | inst_ld_b;
    wire inst_st     = inst_st_w | inst_st_b;
    wire inst_br     = inst_beq  | inst_bne;

    // 未知指令：全部控制信号置 0，不写寄存器、不访存，等价于气泡
    wire inst_known  = inst_3r | inst_addi_w | inst_andi | inst_ori | inst_ld | inst_st
                     | inst_lu12i | inst_pcadd | inst_br;

    /*---------------- 2. 第二级译码：控制信号 ----------------*/
    wire inst_arith  = inst_add_w | inst_addi_w | inst_pcadd
                     | inst_ld | inst_st | inst_br | inst_slt | inst_sltu;
    wire inst_logic  = inst_andi | inst_ori | inst_or | inst_xor;
    wire inst_shift  = inst_sll_w;
    wire inst_move   = inst_lu12i;
    wire inst_immsel = inst_addi_w | inst_andi | inst_ori | inst_ld | inst_st
                     | inst_lu12i | inst_pcadd;

    // 操作类型 alutype（NOP/ARITH/LOGIC/MOVE/SHIFT）
    assign id_alutype_o = inst_shift ? `SHIFT :
                          inst_logic ? `LOGIC :
                          inst_move  ? `MOVE  :
                          inst_arith ? `ARITH : `NOP;

    // 内部操作码 aluop
    assign id_aluop_o = ({8{inst_add_w }} & `LoongArch32_ADD_W )
                      | ({8{inst_addi_w}} & `LoongArch32_ADDI_W)
                      | ({8{inst_lu12i }} & `LoongArch32_LU12I_W)
                      | ({8{inst_pcadd }} & `LoongArch32_PCADDU12I)
                      | ({8{inst_or    }} & `LoongArch32_OR    )
                      | ({8{inst_xor   }} & `LoongArch32_XOR   )
                      | ({8{inst_andi  }} & `LoongArch32_ANDI  )
                      | ({8{inst_ori   }} & `LoongArch32_ORI   )
                      | ({8{inst_slt   }} & `LoongArch32_SLT   )
                      | ({8{inst_sltu  }} & `LoongArch32_SLTU  )
                      | ({8{inst_sll_w }} & `LoongArch32_SLL   )
                      | ({8{inst_ld_b  }} & `LoongArch32_LD_B  )
                      | ({8{inst_ld_w  }} & `LoongArch32_LD_W  )
                      | ({8{inst_st_b  }} & `LoongArch32_ST_B  )
                      | ({8{inst_st_w  }} & `LoongArch32_ST_W  )
                      | ({8{inst_br    }} & `LoongArch32_SUBU  );

    // 写通用寄存器
    assign id_wreg_o = inst_add_w | inst_addi_w | inst_lu12i | inst_pcadd
                     | inst_or | inst_xor | inst_andi | inst_ori
                     | inst_slt | inst_sltu | inst_sll_w | inst_ld;

    // 访存控制
    assign id_mem_read_o  = inst_ld;
    assign id_mem_write_o = inst_st;
    assign id_mem_width_o = ({2{inst_ld_w | inst_st_w}} & `MW_WORD)
                          | ({2{inst_ld_b | inst_st_b}} & `MW_BYTE);

    // 写回数据选择：1 = 取数据存储器返回值（load），0 = 取 ALU 结果
    assign id_wb_sel_o = inst_ld;

    // 分支
    assign id_branch_o = inst_br;
    assign id_beq_o    = inst_beq;
    // 分支目标：仅分支指令有意义，非分支时保持本条 PC，避免下游误用
    assign id_branch_target_o = inst_br ? (id_pc_i + {{14{offs16[15]}}, offs16, 2'b00})
                                        : id_pc_i;

    /*---------------- 3. 操作数准备 ----------------*/
    // 读寄存器堆端口地址
    wire [4:0] rs2_idx = inst_3r ? rk : rd;   // 3R 用 rk，分支/Store 用 rd
    assign id_use_rs1_o = inst_add_w | inst_or | inst_xor | inst_slt | inst_sltu | inst_sll_w
                        | inst_addi_w | inst_andi | inst_ori | inst_ld | inst_st | inst_br;
    assign id_use_rs2_o = inst_3r | inst_st | inst_br;

    assign ra1 = id_use_rs1_o ? rj       : `REG_NOP;
    assign ra2 = id_use_rs2_o ? rs2_idx  : `REG_NOP;

    // 立即数生成
    wire [31:0] imm_sext12 = {{20{imm12[11]}}, imm12};
    wire [31:0] imm_zext12 = {20'b0, imm12};
    wire [31:0] imm_shift20 = {imm20, 12'b0};

    wire imm_is_shift20 = inst_lu12i | inst_pcadd;
    wire imm_is_zext12  = inst_andi  | inst_ori;
    wire imm_is_sext12  = inst_addi_w | inst_ld | inst_st;

    wire [31:0] imm32 = imm_is_shift20 ? imm_shift20 :
                        imm_is_zext12  ? imm_zext12  :
                        imm_is_sext12  ? imm_sext12  : `ZERO_WORD;

    // 源操作数 1：pcaddu12i 取本条指令 PC，其余取 rd1
    assign id_src1_o = inst_pcadd ? id_pc_i : rd1;
    // 源操作数 2：立即数类取 imm32，否则取 rd2
    assign id_src2_o = inst_immsel ? imm32 : rd2;

    /*---------------- 4. 向下一级传递 ----------------*/
    assign id_wa_o     = rd;
    assign id_valid_o  = id_valid_i & inst_known;
    assign id_pc_o     = id_pc_i;

    assign debug_wb_pc = id_pc_i;   // 上板测试时删除

endmodule
