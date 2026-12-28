`include "defines.v"

/*------------------------------------------------------------------
 * ID/EXE 级间寄存器
 *   携带：pc、操作数、寄存器号、ALU 控制、访存控制、分支信息、valid
 *   flush：写入气泡（valid=0，写使能与访存控制全部清 0）
 *------------------------------------------------------------------*/
module idexe_reg (
    input  wire                   cpu_clk_50M,
    input  wire                   cpu_rst_n,
    input  wire                   flush,

    // 来自 ID 级
    input  wire                   id_valid,
    input  wire [`INST_ADDR_BUS]  id_pc,
    input  wire [`ALUTYPE_BUS  ]  id_alutype,
    input  wire [`ALUOP_BUS    ]  id_aluop,
    input  wire [`REG_BUS      ]  id_src1,
    input  wire [`REG_BUS      ]  id_src2,
    input  wire [`REG_ADDR_BUS ]  id_rs1,
    input  wire [`REG_ADDR_BUS ]  id_rs2,
    input  wire [`REG_ADDR_BUS ]  id_wa,
    input  wire                   id_wreg,
    input  wire                   id_mem_read,
    input  wire                   id_mem_write,
    input  wire [`MEMW_BUS     ]  id_mem_width,
    input  wire                   id_wb_sel,
    input  wire                   id_branch,
    input  wire                   id_beq,
    input  wire [`INST_ADDR_BUS]  id_branch_target,
    input  wire [`INST_ADDR_BUS]  id_debug_wb_pc,

    // 送至 EXE 级
    output reg                    exe_valid,
    output reg  [`INST_ADDR_BUS]  exe_pc,
    output reg  [`ALUTYPE_BUS  ]  exe_alutype,
    output reg  [`ALUOP_BUS    ]  exe_aluop,
    output reg  [`REG_BUS      ]  exe_src1,
    output reg  [`REG_BUS      ]  exe_src2,
    output reg  [`REG_ADDR_BUS ]  exe_rs1,
    output reg  [`REG_ADDR_BUS ]  exe_rs2,
    output reg  [`REG_ADDR_BUS ]  exe_wa,
    output reg                    exe_wreg,
    output reg                    exe_mem_read,
    output reg                    exe_mem_write,
    output reg  [`MEMW_BUS     ]  exe_mem_width,
    output reg                    exe_wb_sel,
    output reg                    exe_branch,
    output reg                    exe_beq,
    output reg  [`INST_ADDR_BUS]  exe_branch_target,
    output reg  [`INST_ADDR_BUS]  exe_debug_wb_pc
    );

    always_ff @(posedge cpu_clk_50M) begin
        if (cpu_rst_n == `RST_ENABLE) begin
            exe_valid         <= `FALSE_V;
            exe_pc            <= `PC_INIT;
            exe_alutype       <= `NOP;
            exe_aluop         <= `LoongArch32_ADD_W;
            exe_src1          <= `ZERO_WORD;
            exe_src2          <= `ZERO_WORD;
            exe_rs1           <= `REG_NOP;
            exe_rs2           <= `REG_NOP;
            exe_wa            <= `REG_NOP;
            exe_wreg          <= `WRITE_DISABLE;
            exe_mem_read      <= `READ_DISABLE;
            exe_mem_write     <= `WRITE_DISABLE;
            exe_mem_width     <= `MW_NONE;
            exe_wb_sel        <= `FALSE_V;
            exe_branch        <= `FALSE_V;
            exe_beq           <= `FALSE_V;
            exe_branch_target <= `PC_INIT;
            exe_debug_wb_pc   <= `PC_INIT;
        end
        else if (flush) begin               // 气泡：只留 PC，控制全清
            exe_valid         <= `FALSE_V;
            exe_pc            <= id_pc;
            exe_alutype       <= `NOP;
            exe_aluop         <= `LoongArch32_ADD_W;
            exe_src1          <= `ZERO_WORD;
            exe_src2          <= `ZERO_WORD;
            exe_rs1           <= `REG_NOP;
            exe_rs2           <= `REG_NOP;
            exe_wa            <= `REG_NOP;
            exe_wreg          <= `WRITE_DISABLE;
            exe_mem_read      <= `READ_DISABLE;
            exe_mem_write     <= `WRITE_DISABLE;
            exe_mem_width     <= `MW_NONE;
            exe_wb_sel        <= `FALSE_V;
            exe_branch        <= `FALSE_V;
            exe_beq           <= `FALSE_V;
            exe_branch_target <= `PC_INIT;
            exe_debug_wb_pc   <= id_debug_wb_pc;
        end
        else begin
            exe_valid         <= id_valid;
            exe_pc            <= id_pc;
            exe_alutype       <= id_alutype;
            exe_aluop         <= id_aluop;
            exe_src1          <= id_src1;
            exe_src2          <= id_src2;
            exe_rs1           <= id_rs1;
            exe_rs2           <= id_rs2;
            exe_wa            <= id_wa;
            exe_wreg          <= id_wreg;
            exe_mem_read      <= id_mem_read;
            exe_mem_write     <= id_mem_write;
            exe_mem_width     <= id_mem_width;
            exe_wb_sel        <= id_wb_sel;
            exe_branch        <= id_branch;
            exe_beq           <= id_beq;
            exe_branch_target <= id_branch_target;
            exe_debug_wb_pc   <= id_debug_wb_pc;
        end
    end

endmodule
