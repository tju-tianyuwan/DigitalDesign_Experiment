module Loongarch32_Lite_FullSyS (
    input wire clk, locked, rxd,
    output wire txd,
    input wire [31:0] sw_1, sw_2,
    output wire [31:0] led,
    output wire [3:0] seg_cs,
    output wire [7:0] seg_data,
    input wire [7:0] btn
);
    wire rst_n;
    soc_reset reset_sync (.clk(clk), .locked(locked), .rst_n(rst_n));
    soc_system system0 (
        .clk(clk), .rst_n(rst_n), .rxd(rxd), .txd(txd), .led(led),
        .debug_wb_pc(), .debug_wb_rf_wen(), .debug_wb_rf_wnum(), .debug_wb_rf_wdata()
    );

    // Mirror the software-controlled LED value on the board display.
    wire [3:0] digits [0:8];
    genvar i;
    generate
        for (i = 0; i < 8; i = i + 1) begin : display_digit
            assign digits[i] = led[4*i +: 4];
        end
    endgenerate
    assign digits[8] = 4'b0;
    x7seg display0 (.clk(clk), .seg_wdata(digits), .seg_cs(seg_cs), .seg_data(seg_data));
endmodule
