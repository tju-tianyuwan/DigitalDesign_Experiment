`include "defines.v"
`timescale 1ns/1ps

/* IF 级模块级测试：复位 / 顺序取指 / 暂停保持 / 分支重定向 */
module tb_if_stage;

    reg               clk = 1'b0;
    reg               rst_n;
    reg               redirect;
    reg               stall;
    reg  [`INST_ADDR_BUS] target;

    wire [`INST_ADDR_BUS] pc;
    wire [`INST_ADDR_BUS] iaddr;
    wire [`INST_ADDR_BUS] dbg;

    integer errs = 0;

    if_stage dut (
        .cpu_clk_50M (clk),
        .cpu_rst_n   (rst_n),
        .pc_redirect (redirect),
        .pc_target   (target),
        .stall       (stall),
        .pc          (pc),
        .iaddr       (iaddr),
        .debug_wb_pc (dbg)
    );

    always #5 clk = ~clk;

    task automatic check_pc(input [`INST_ADDR_BUS] exp, input [8*40-1:0] name);
        begin
            if (pc !== exp) begin
                errs = errs + 1;
                $display("FAIL  %0s: pc=0x%08x expect 0x%08x", name, pc, exp);
            end
            else $display("ok    %0s: pc=0x%08x", name, pc);
        end
    endtask

    task automatic check_iaddr(input [`INST_ADDR_BUS] exp, input [8*40-1:0] name);
        begin
            if (iaddr !== exp) begin
                errs = errs + 1;
                $display("FAIL  %0s: iaddr=0x%08x expect 0x%08x", name, iaddr, exp);
            end
        end
    endtask

    initial begin
        rst_n = 1'b0; redirect = 1'b0; stall = 1'b0; target = `PC_INIT;
        #12;
        check_pc(`PC_INIT, "reset: pc");
        check_iaddr(`PC_INIT, "reset: iaddr");

        rst_n = 1'b1;
        @(posedge clk); #1;
        check_pc(`PC_INIT + 32'd4, "seq fetch #1");
        @(posedge clk); #1;
        check_pc(`PC_INIT + 32'd8, "seq fetch #2");
        check_iaddr(`PC_INIT + 32'd8, "iaddr tracks pc");

        stall = 1'b1;
        @(posedge clk); #1;
        check_pc(`PC_INIT + 32'd8, "stall hold #1");
        @(posedge clk); #1;
        check_pc(`PC_INIT + 32'd8, "stall hold #2");
        stall = 1'b0;

        redirect = 1'b1; target = 32'h8000_0100;
        @(posedge clk); #1;
        check_pc(32'h8000_0100, "redirect to target");
        redirect = 1'b0;
        @(posedge clk); #1;
        check_pc(32'h8000_0104, "after redirect +4");
        @(posedge clk); #1;
        check_pc(32'h8000_0108, "after redirect +8");

        // 复位优先级高于重定向
        rst_n = 1'b0; redirect = 1'b1; target = 32'h8000_0200;
        @(posedge clk); #1;
        check_pc(`PC_INIT, "reset wins over redirect");
        rst_n = 1'b1; redirect = 1'b0;

        if (errs == 0) $display("\nALL PASS: 0 failed");
        else           $display("\nFAILED: %0d errors", errs);
        $finish;
    end

endmodule
