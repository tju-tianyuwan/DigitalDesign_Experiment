`include "defines.v"

/*------------------------------------------------------------------
 * IF/ID 级间寄存器
 *   - flush：写入气泡（id_valid = 0，指令清 0）
 *   - stall：保持上一拍内容（PC 不前进时使用）
 * 携带：id_pc、id_inst、id_valid
 *------------------------------------------------------------------*/
module ifid_reg (
    input  wire                   cpu_clk_50M,
    input  wire                   cpu_rst_n,

    input  wire                   if_valid,   // 上游取指有效
    input  wire                   flush,      // 1：清空为气泡
    input  wire                   stall,      // 1：保持

    input  wire [`INST_ADDR_BUS]  if_pc,
    input  wire [`INST_ADDR_BUS]  if_debug_wb_pc,
    input  wire [`INST_BUS     ]  inst,

    output reg                    id_valid,
    output reg  [`INST_ADDR_BUS]  id_pc,
    output reg  [`INST_BUS     ]  id_inst,
    output reg  [`INST_ADDR_BUS]  id_debug_wb_pc
    );

    always_ff @(posedge cpu_clk_50M) begin
        if (cpu_rst_n == `RST_ENABLE) begin
            id_valid         <= `FALSE_V;
            id_pc            <= `PC_INIT;
            id_inst          <= `ZERO_WORD;
            id_debug_wb_pc   <= `PC_INIT;
        end
        else if (flush) begin                 // 分支冲刷，插入气泡
            id_valid         <= `FALSE_V;
            id_pc            <= `PC_INIT;
            id_inst          <= `ZERO_WORD;
            id_debug_wb_pc   <= `PC_INIT;
        end
        else if (stall) begin                 // 暂停，原样保持
            id_valid         <= id_valid;
            id_pc            <= id_pc;
            id_inst          <= id_inst;
            id_debug_wb_pc   <= id_debug_wb_pc;
        end
        else begin
            id_valid         <= if_valid;
            id_pc            <= if_pc;
            id_inst          <= inst;
            id_debug_wb_pc   <= if_debug_wb_pc;
        end
    end

endmodule
