module Loongarch32_Lite_FullSyS (
    input wire sys_clk, sys_rst_n
);
    wire cpu_clk, cpu_rst_n, locked;
    clkdiv clocking0 (
        .clk_out(cpu_clk), .resetn(sys_rst_n), .locked(locked), .clk_in(sys_clk)
    );
    soc_reset reset_sync (.clk(cpu_clk), .locked(locked && sys_rst_n), .rst_n(cpu_rst_n));

    // Keep the hierarchical debug names used by the Mcpu testbench.
    wire [31:0] debug_wb_pc, debug_wb_rf_wdata;
    wire debug_wb_rf_wen;
    wire [4:0] debug_wb_rf_wnum;
    soc_system system0 (
        .clk(cpu_clk), .rst_n(cpu_rst_n), .rxd(1'b1), .txd(), .led(),
        .debug_wb_pc(debug_wb_pc), .debug_wb_rf_wen(debug_wb_rf_wen),
        .debug_wb_rf_wnum(debug_wb_rf_wnum), .debug_wb_rf_wdata(debug_wb_rf_wdata)
    );
endmodule
