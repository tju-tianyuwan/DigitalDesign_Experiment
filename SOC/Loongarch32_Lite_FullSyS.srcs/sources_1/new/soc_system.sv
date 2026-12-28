// Shared wiring for the board and the Mcpu simulation wrapper.
module soc_system (
    input wire clk, rst_n, rxd,
    output wire txd,
    output wire [31:0] led,
    output wire [31:0] debug_wb_pc, debug_wb_rf_wdata,
    output wire debug_wb_rf_wen,
    output wire [4:0] debug_wb_rf_wnum
);
    wire [31:0] iaddr, inst, daddr, dwdata, drdata;
    wire dread, dwrite;
    wire [3:0] dsel;

    Loongarch32_Lite cpu (
        .cpu_clk_50M(clk), .cpu_rst_n(rst_n),
        .iaddr(iaddr), .inst(inst),
        .daddr(daddr), .dread(dread), .dwrite(dwrite),
        .dwdata(dwdata), .dsel(dsel), .drdata(drdata),
        .debug_wb_pc(debug_wb_pc), .debug_wb_rf_wen(debug_wb_rf_wen),
        .debug_wb_rf_wnum(debug_wb_rf_wnum), .debug_wb_rf_wdata(debug_wb_rf_wdata)
    );
    soc_bus bus (
        .clk(clk), .rst_n(rst_n), .iaddr(iaddr), .inst(inst),
        .daddr(daddr), .dread(dread), .dwrite(dwrite),
        .dwdata(dwdata), .dsel(dsel), .drdata(drdata),
        .rxd(rxd), .txd(txd), .led(led)
    );
endmodule

module soc_reset (
    input wire clk, locked,
    output wire rst_n
);
    (* ASYNC_REG = "TRUE" *) logic [1:0] sync;
    always_ff @(posedge clk or negedge locked)
        if (!locked) sync <= 0;
        else sync <= {sync[0], 1'b1};
    assign rst_n = sync[1];
endmodule
