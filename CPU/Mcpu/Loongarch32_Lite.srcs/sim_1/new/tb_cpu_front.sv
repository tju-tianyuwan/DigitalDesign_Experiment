`include "defines.v"
`timescale 1ns/1ps

/* CPU 前端接入后的整体回归：
 *   指令存储器用组合读模型（与 SoC 中 inst_rom 行为一致）
 *   程序为三条互不相关的 andi.w，用来验证取指->译码->执行->写回链路未被改坏
 */
module tb_cpu_front;

    reg clk = 1'b0;
    reg rst_n;

    wire [`INST_ADDR_BUS] iaddr;
    wire [`INST_BUS]      inst;
    wire [`INST_ADDR_BUS] dbg_pc;
    wire                  dbg_wen;
    wire [`REG_ADDR_BUS]  dbg_wnum;
    wire [`WORD_BUS]      dbg_wdata;

    reg [`INST_BUS] rom [0:1023];
    integer i, wb_cnt = 0, errs = 0;
    reg [`INST_ADDR_BUS] wb_pc_q  [0:7];
    reg [`REG_ADDR_BUS]  wb_num_q [0:7];
    reg [`WORD_BUS]      wb_dat_q [0:7];

    // 组合读指令存储器（ROM 按字节小端存放，故与 ISA 编码互为字节反序，与工程既有 ID 级处理一致）
    assign inst = rom[iaddr[15:2]];

    function automatic [`INST_BUS] bswap(input [`INST_BUS] w);
        bswap = {w[7:0], w[15:8], w[23:16], w[31:24]};
    endfunction

    Loongarch32_Lite cpu (
        .cpu_clk_50M(clk), .cpu_rst_n(rst_n),
        .iaddr(iaddr), .inst(inst),
        .debug_wb_pc(dbg_pc), .debug_wb_rf_wen(dbg_wen),
        .debug_wb_rf_wnum(dbg_wnum), .debug_wb_rf_wdata(dbg_wdata)
    );

    always #5 clk = ~clk;

    always @(posedge clk) begin
        if (dbg_wen && wb_cnt < 8) begin
            wb_pc_q[wb_cnt]  = dbg_pc;
            wb_num_q[wb_cnt] = dbg_wnum;
            wb_dat_q[wb_cnt] = dbg_wdata;
            wb_cnt = wb_cnt + 1;
            $display("WB  pc=0x%08x  r%0d <- 0x%08x", dbg_pc, dbg_wnum, dbg_wdata);
        end
    end

    initial begin
        // andi.w r5, r4, 0x0ff   期望 0x01010101 & 0xff  = 0x00000001
        // andi.w r6, r4, 0xf0f   期望 0x01010101 & 0xf0f = 0x00000101
        // andi.w r7, r4, 0xfff   期望 0x01010101 & 0xfff = 0x00000101
        rom[0]  = bswap(32'h0343FC85);
        rom[1]  = bswap(32'h037C3C86);
        rom[2]  = bswap(32'h037FFC87);
        for (i = 3; i < 1024; i = i + 1) rom[i] = bswap(32'h5C000000);   // bne r0,r0,0：不成立、无写回，等价空转

        rst_n = 1'b0;
        #32;
        rst_n = 1'b1;
        #400;

        $display("\n写回事件数 = %0d（期望 3）", wb_cnt);
        if (wb_cnt != 3) begin errs = errs + 1; $display("FAIL  写回次数不对"); end
        else begin
            if (wb_pc_q[0] !== 32'h8000_0000) begin errs=errs+1; $display("FAIL  WB0 pc=0x%08x", wb_pc_q[0]); end
            if (wb_num_q[0] !== 5'd5)         begin errs=errs+1; $display("FAIL  WB0 rd=%0d", wb_num_q[0]); end
            if (wb_dat_q[0] !== 32'h0000_0001) begin errs=errs+1; $display("FAIL  WB0 data=0x%08x", wb_dat_q[0]); end

            if (wb_pc_q[1] !== 32'h8000_0004) begin errs=errs+1; $display("FAIL  WB1 pc=0x%08x", wb_pc_q[1]); end
            if (wb_num_q[1] !== 5'd6)         begin errs=errs+1; $display("FAIL  WB1 rd=%0d", wb_num_q[1]); end
            if (wb_dat_q[1] !== 32'h0000_0101) begin errs=errs+1; $display("FAIL  WB1 data=0x%08x", wb_dat_q[1]); end

            if (wb_pc_q[2] !== 32'h8000_0008) begin errs=errs+1; $display("FAIL  WB2 pc=0x%08x", wb_pc_q[2]); end
            if (wb_num_q[2] !== 5'd7)         begin errs=errs+1; $display("FAIL  WB2 rd=%0d", wb_num_q[2]); end
            if (wb_dat_q[2] !== 32'h0000_0101) begin errs=errs+1; $display("FAIL  WB2 data=0x%08x", wb_dat_q[2]); end
        end

        if (errs == 0) $display("\nALL PASS: 0 failed");
        else           $display("\nFAILED: %0d errors", errs);
        $finish;
    end

endmodule
