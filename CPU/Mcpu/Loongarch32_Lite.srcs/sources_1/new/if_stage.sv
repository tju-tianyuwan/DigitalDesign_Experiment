`include "defines.v"

/*------------------------------------------------------------------
 * IF 级：取指
 *   - 正常：PC + 4
 *   - 分支/跳转成立：PC <- pc_target（由 ctrl 单元给出 pc_redirect）
 *   - load-use 暂停：PC 保持，同时 IF/ID 保持
 * 约定：iaddr 与本拍 pc 同拍，指令存储器需在本拍返回 inst。
 *------------------------------------------------------------------*/
module if_stage (
    input  wire                   cpu_clk_50M,
    input  wire                   cpu_rst_n,

    // 来自控制冒险单元
    input  wire                   pc_redirect,   // 1：PC 取 pc_target
    input  wire [`INST_ADDR_BUS]  pc_target,
    input  wire                   stall,         // 1：PC 保持

    output logic [`INST_ADDR_BUS] pc,
    output wire  [`INST_ADDR_BUS] iaddr,
    output wire  [`INST_ADDR_BUS] debug_wb_pc
    );

    wire [`INST_ADDR_BUS] pc_plus4;
    assign pc_plus4 = pc + 32'd4;

    always_ff @(posedge cpu_clk_50M) begin
        if (cpu_rst_n == `RST_ENABLE)
            pc <= `PC_INIT;               // 复位 PC = 0x80000000
        else if (pc_redirect)
            pc <= pc_target;              // 分支/跳转成立，冲刷错误路径
        else if (stall)
            pc <= pc;                     // 暂停，保持
        else
            pc <= pc_plus4;
    end

    // 取指地址与本拍 PC 同拍，保证 inst 与 pc 一一对应
    assign iaddr = (cpu_rst_n == `RST_ENABLE) ? `PC_INIT : pc;

    assign debug_wb_pc = pc;              // 上板测试时删除

endmodule
