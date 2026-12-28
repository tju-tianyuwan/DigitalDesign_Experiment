`include "defines.v"
`timescale 1ns/1ps

/* 控制冒险单元测试：分支成立/不成立两条路径、load-use 暂停、优先级 */
module tb_ctrl;

    reg               rst_n;
    reg               id_valid, id_use_rs1, id_use_rs2;
    reg  [`REG_ADDR_BUS] id_rs1, id_rs2;
    reg               exe_valid, exe_mem_read, exe_branch, exe_beq;
    reg  [`REG_ADDR_BUS] exe_wa;
    reg  [`REG_BUS]      exe_alu_result;
    reg  [`INST_ADDR_BUS] exe_branch_target;

    wire stall_ifid, flush_ifid, flush_idexe, pc_redirect;
    wire [`INST_ADDR_BUS] pc_target;

    integer errs = 0;

    ctrl dut (
        .cpu_rst_n(rst_n),
        .id_valid(id_valid), .id_use_rs1(id_use_rs1), .id_rs1(id_rs1),
        .id_use_rs2(id_use_rs2), .id_rs2(id_rs2),
        .exe_valid(exe_valid), .exe_mem_read(exe_mem_read), .exe_wa(exe_wa),
        .exe_branch(exe_branch), .exe_beq(exe_beq),
        .exe_alu_result(exe_alu_result), .exe_branch_target(exe_branch_target),
        .stall_ifid(stall_ifid), .flush_ifid(flush_ifid), .flush_idexe(flush_idexe),
        .pc_redirect(pc_redirect), .pc_target(pc_target)
    );

    task automatic expect4(input exp_stall, input exp_fif, input exp_fie, input exp_red,
                           input [8*44-1:0] name);
        begin
            if (stall_ifid !== exp_stall || flush_ifid !== exp_fif ||
                flush_idexe !== exp_fie || pc_redirect !== exp_red) begin
                errs = errs + 1;
                $display("FAIL  %0s: got stall=%b flushif=%b flushie=%b redir=%b expect %b%b%b%b",
                         name, stall_ifid, flush_ifid, flush_idexe, pc_redirect,
                         exp_stall, exp_fif, exp_fie, exp_red);
            end
            else $display("ok    %0s", name);
        end
    endtask

    task automatic clear_inputs;
        begin
            id_valid=1; id_use_rs1=0; id_use_rs2=0; id_rs1=0; id_rs2=0;
            exe_valid=1; exe_mem_read=0; exe_branch=0; exe_beq=0; exe_wa=0;
            exe_alu_result=32'h1; exe_branch_target=32'h8000_0100;
            #1;
        end
    endtask

    initial begin
        rst_n = 1'b1;
        clear_inputs();

        // ---- branch ----
        exe_branch=1; exe_beq=1; exe_alu_result=0;      #1;
        expect4(0,1,1,1,"beq taken (diff==0)");
        if (pc_target !== 32'h8000_0100) begin errs=errs+1; $display("FAIL  pc_target=0x%08x", pc_target); end

        exe_branch=1; exe_beq=1; exe_alu_result=32'h8000_0004; #1;
        expect4(0,0,0,0,"beq not taken");

        exe_branch=1; exe_beq=0; exe_alu_result=32'h8000_0004; #1;
        expect4(0,1,1,1,"bne taken (diff!=0)");

        exe_branch=1; exe_beq=0; exe_alu_result=0;      #1;
        expect4(0,0,0,0,"bne not taken");

        clear_inputs();
        exe_branch=1; exe_beq=1; exe_alu_result=0; exe_valid=0; #1;
        expect4(0,0,0,0,"branch inside bubble must not redirect");

        // ---- load-use ----
        clear_inputs();
        exe_mem_read=1; exe_wa=5; id_use_rs1=1; id_rs1=5; #1;
        expect4(1,0,1,0,"load-use hit rj -> stall 1 cycle");

        clear_inputs();
        exe_mem_read=1; exe_wa=6; id_use_rs2=1; id_rs2=6; #1;
        expect4(1,0,1,0,"load-use hit rk -> stall 1 cycle");

        clear_inputs();
        exe_mem_read=1; exe_wa=7; id_use_rs1=1; id_rs1=5; #1;
        expect4(0,0,0,0,"load-use miss -> no stall");

        clear_inputs();
        exe_mem_read=1; exe_wa=0; id_use_rs1=1; id_rs1=0; #1;
        expect4(0,0,0,0,"load to r0 -> no stall");

        clear_inputs();
        exe_mem_read=0; exe_wa=5; id_use_rs1=1; id_rs1=5; #1;
        expect4(0,0,0,0,"alu result by bypass -> no stall");

        // ---- priority ----
        clear_inputs();
        exe_mem_read=1; exe_wa=5; id_use_rs1=1; id_rs1=5;
        exe_branch=1; exe_beq=1; exe_alu_result=0; #1;
        expect4(0,1,1,1,"branch taken wins over load-use");

        if (errs == 0) $display("\nALL PASS: 0 failed");
        else           $display("\nFAILED: %0d errors", errs);
        $finish;
    end

endmodule
