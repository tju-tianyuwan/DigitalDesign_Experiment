// CPU addresses are virtual. Reads are combinational, writes commit on clk.
module soc_bus (
    input wire clk, rst_n,
    input wire [31:0] iaddr,
    output wire [31:0] inst,
    input wire [31:0] daddr, dwdata,
    input wire dread, dwrite,
    input wire [3:0] dsel,
    output logic [31:0] drdata,
    input wire rxd,
    output wire txd,
    output logic [31:0] led
);
    localparam [31:0] UART_DATA = 32'hbfd0_03f8,
                      UART_STATUS = 32'hbfd0_03fc,
                      LED_DATA = 32'hbfd0_0400;
    wire text_read = dread && daddr[31:16] == 16'h8000;
    // The supplied benchtest accesses the same 64 KiB at 0x80400000.
    wire ram_hit = daddr[31:16] == 16'h8001 || daddr[31:16] == 16'h8040;
    wire [31:0] aligned = {daddr[31:2], 2'b00};
    wire write = rst_n && dwrite && !dread;

    // MEM owns the primary ROM port on conflict. IF then reads the second
    // port, so the front end never consumes a data word or loses a fetch.
    reg [31:0] rom [0:16383];
    initial $readmemh("inst.mem", rom);
    wire [13:0] primary_addr = text_read ? daddr[15:2] : iaddr[15:2];
    wire [31:0] primary = rom[primary_addr];
    wire [31:0] fetch = text_read ? rom[iaddr[15:2]] : primary;
    // COE bytes are in file order; id_stage already reverses inst once.
    assign inst = iaddr[31:16] == 16'h8000 ? fetch : 32'b0;
    wire [31:0] text_word = {primary[7:0], primary[15:8], primary[23:16], primary[31:24]};

    wire [31:0] ram_word;
    genvar lane;
    generate
        for (lane = 0; lane < 4; lane = lane + 1) begin : bytes
            wire [7:0] payload = dsel == 4'hf ? dwdata[8*lane +: 8] : dwdata[7:0];
            (* ram_style = "distributed" *) reg [7:0] ram [0:16383];
            if (lane == 0) initial $readmemh("data0.mem", ram);
            if (lane == 1) initial $readmemh("data1.mem", ram);
            if (lane == 2) initial $readmemh("data2.mem", ram);
            if (lane == 3) initial $readmemh("data3.mem", ram);
            assign ram_word[8*lane +: 8] = ram[daddr[15:2]];
            always @(posedge clk)
                if (write && ram_hit && dsel[lane]) ram[daddr[15:2]] <= payload;
            always_ff @(posedge clk or negedge rst_n)
                if (!rst_n) led[8*lane +: 8] <= 0;
                else if (write && aligned == LED_DATA && dsel[lane])
                    led[8*lane +: 8] <= payload;
        end
    endgenerate

    wire tx_busy, rx_ready;
    wire [7:0] rx_byte;
    wire tx_start = write && daddr == UART_DATA && dsel[0] && !tx_busy;
    async_transmitter #(.ClkFrequency(50000000), .Baud(9600)) sender (
        .clk(clk), .TxD_start(tx_start), .TxD_data(dwdata[7:0]),
        .TxD(txd), .TxD_busy(tx_busy)
    );
    async_receiver #(.ClkFrequency(50000000), .Baud(9600)) receiver (
        .clk(clk), .RxD(rxd), .RxD_data_ready(rx_ready),
        .RxD_clear(!rst_n || rx_ready), .RxD_data(rx_byte)
    );

    // The receiver shifts in the next frame even before software reads.
    // Keep the first unread byte stable. A simultaneous pop/push keeps the new byte.
    logic rx_valid;
    logic [7:0] rx_buffer;
    wire pop = dread && daddr == UART_DATA;
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            rx_valid <= 0;
            rx_buffer <= 0;
        end else if (rx_ready && (!rx_valid || pop)) begin
            rx_valid <= 1;
            rx_buffer <= rx_byte;
        end else if (pop) rx_valid <= 0;
    end

    // dsel=1111 requests a word; one-hot selects a signed byte.
    logic [31:0] word_data;
    always_comb begin
        word_data = 0;
        if (text_read) word_data = text_word;
        else if (ram_hit) word_data = ram_word;
        else if (aligned == LED_DATA) word_data = led;
        else if (daddr == UART_DATA && rx_valid) word_data = {24'b0, rx_buffer};
        else if (daddr == UART_STATUS) word_data = {30'b0, rx_valid, !tx_busy};

        drdata = 0;
        if (rst_n && dread) begin
            case (dsel)
                4'hf: drdata = word_data;
                4'h1: drdata = {{24{word_data[7]}}, word_data[7:0]};
                4'h2: drdata = {{24{word_data[15]}}, word_data[15:8]};
                4'h4: drdata = {{24{word_data[23]}}, word_data[23:16]};
                4'h8: drdata = {{24{word_data[31]}}, word_data[31:24]};
                default: drdata = 0;
            endcase
        end
    end
endmodule
