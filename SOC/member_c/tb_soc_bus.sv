`timescale 1ns/1ps
// Simulation only. Drive the documented CPU boundary, never the pipeline.
module tb_soc_bus;
    logic clk = 0, locked = 0;
    always #10 clk = !clk;
    wire serial;
    wire [31:0] led;
    top board (.clk(clk), .locked(locked), .rxd(serial), .txd(serial),
               .sw_1(0), .sw_2(0), .btn(8'b0), .led(led), .seg_cs(), .seg_data());

    initial begin
        repeat (5) @(negedge clk);
        locked = 1;
        repeat (130000) @(negedge clk);
        $fatal(1, "Timeout");
    end
    always @(negedge clk)
        if (led === 32'h1234_ab78) begin
            locked = 0;
            #1;
            if (led !== 0) $fatal(1, "LED reset");
            $display("PASS: member C SoC");
            $finish;
        end
endmodule

module Loongarch32_Lite (
    input wire cpu_clk_50M, cpu_rst_n,
    output logic [31:0] iaddr, daddr, dwdata,
    input wire [31:0] inst, drdata,
    output logic dread, dwrite,
    output logic [3:0] dsel,
    output wire [31:0] debug_wb_pc, debug_wb_rf_wdata,
    output wire [4:0] debug_wb_rf_wnum,
    output wire debug_wb_rf_wen
);
    localparam [31:0] RAM = 32'h80010000, UART = 32'hbfd003f8,
                      STATUS = UART + 4, LED = 32'hbfd00400;

    task automatic store(input [31:0] addr, value, input [3:0] mask);
        dwrite = 1; daddr = addr; dwdata = value; dsel = mask;
        @(negedge cpu_clk_50M);
        dwrite = 0;
    endtask
    task automatic check_read(input [31:0] addr, input [3:0] mask, input [31:0] wanted);
        daddr = addr; dread = 1; dsel = mask;
        #1;
        if (drdata !== wanted) $fatal(1, "Read %h mask %h: got %h expected %h",
                                      addr, mask, drdata, wanted);
        if (inst !== 32'h00200058) $fatal(1, "Fetch conflict: %h", inst);
        @(negedge cpu_clk_50M);
        dread = 0;
    endtask

    initial begin
        iaddr = 32'h80000000;
        dread = 0; dwrite = 0; dsel = 0; daddr = 0; dwdata = 0;
        wait (cpu_rst_n === 1);
        @(negedge cpu_clk_50M);
        check_read(32'h80000000, 15, 32'h58002000);
        store(32'h80000008, 0, 15);
        check_read(32'h80000008, 15, 32'h20626946);
        check_read(32'h80000009, 2, "i");
        check_read(32'h8000000a, 4, "b");
        check_read(32'h8000000b, 8, " ");
        check_read(32'h80400404, 15, 32'h814);
        check_read(RAM + 'h408, 15, 32'hfeed0814);
        store(32'h80400000, 32'h0180ff7f, 15);
        check_read(RAM, 15, 32'h0180ff7f);
        check_read(RAM, 1, 127);
        check_read(RAM+1, 2, 32'hffffffff);
        check_read(RAM+2, 4, 32'hffffff80);
        check_read(RAM+3, 8, 1);
        store(RAM, 32'h11223344, 1);
        store(RAM+1, 32'h55, 2);
        store(RAM+2, 32'h66, 4);
        store(RAM+3, 32'h77, 8);
        check_read(RAM, 15, 32'h77665544);
        store(RAM+'hfffc, 32'h87654321, 15);
        check_read(RAM+'hfffc, 15, 32'h87654321);
        store(RAM+'h10000, 1, 15);
        check_read(RAM+'h10000, 15, 0);
        check_read(RAM, 15, 32'h77665544);
        check_read(LED, 15, 0);
        store(LED, 32'h12345678, 15);
        check_read(LED, 15, 32'h12345678);
        store(STATUS, 0, 15);
        check_read(STATUS, 1, 1);
        store(UART, "T", 1);
        check_read(STATUS, 1, 0);
        store(UART, "X", 1); // ignored while busy
        repeat (56000) @(negedge cpu_clk_50M);
        check_read(STATUS, 1, 3);
        check_read(STATUS, 1, 3);
        check_read(UART, 1, "T");
        check_read(STATUS, 1, 1);
        check_read(UART, 1, 0);
        store(LED+1, 32'hab, 2);
    end
endmodule
