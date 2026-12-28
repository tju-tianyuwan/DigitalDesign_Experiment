`include "defines.v"

/*------------------------------------------------------------------
 * 控制冒险单元（A 负责）
 *   1) 分支在 EXE 级决策：beq/bne 用 ALU 减法结果是否为零判断成立
 *      成立 -> PC 取目标，冲刷 IF/ID 与 ID/EXE 共 2 条错误路径指令
 *   2) load-use 暂停：EXE 级是 load 且目的寄存器被 ID 级用到 -> 停 1 拍
 *      PC 与 IF/ID 保持，ID/EXE 写气泡（旁路在下一拍提供数据）
 *   3) 旁路选择由 EXE 级按 exe_rs1/exe_rs2 与写回目的寄存器比较后自行选择
 *------------------------------------------------------------------*/
module ctrl (
    input  wire                   cpu_rst_n,

    // 来自 ID 级
    input  wire                   id_valid,
    input  wire                   id_use_rs1,
    input  wire [`REG_ADDR_BUS ]  id_rs1,
    input  wire                   id_use_rs2,
    input  wire [`REG_ADDR_BUS ]  id_rs2,

    // 来自 EXE 级
    input  wire                   exe_valid,
    input  wire                   exe_mem_read,
    input  wire [`REG_ADDR_BUS ]  exe_wa,
    input  wire                   exe_branch,
    input  wire                   exe_beq,
    input  wire [`REG_BUS      ]  exe_alu_result,
    input  wire [`INST_ADDR_BUS]  exe_branch_target,

    // 送至前端控制
    output wire                   stall_ifid,     // PC 与 IF/ID 保持
    output wire                   flush_ifid,     // IF/ID 写气泡
    output wire                   flush_idexe,    // ID/EXE 写气泡
    output wire                   pc_redirect,    // PC 取 pc_target
    output wire [`INST_ADDR_BUS]  pc_target
    );

    // 分支成立判定
    wire br_taken = exe_valid & exe_branch &
                    (exe_beq ? (exe_alu_result == `ZERO_WORD)
                             : (exe_alu_result != `ZERO_WORD));

    // load-use 冒险：EXE 是 load，且其目的寄存器正是 ID 要读的源寄存器
    wire ld_use_raw = exe_valid & exe_mem_read & (exe_wa != `REG_NOP) &
                      ((id_use_rs1 & (id_rs1 == exe_wa)) |
                       (id_use_rs2 & (id_rs2 == exe_wa)));
    wire ld_use = id_valid & ld_use_raw;

    assign stall_ifid  = ld_use & ~br_taken;
    assign flush_ifid  = br_taken;
    assign flush_idexe = br_taken | ld_use;

    assign pc_redirect = br_taken;
    assign pc_target   = exe_branch_target;

endmodule
