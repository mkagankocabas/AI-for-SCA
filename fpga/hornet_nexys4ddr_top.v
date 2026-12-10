`timescale 1ns / 1ps
// hornet_nexys4ddr_top.v - Nexys 4 DDR: HORNET SoC + gomulu yazilim AES firmware'i
//
// Saat  : 100 MHz / 4 = 25 MHz (firmware Makefile CLK_DIV = 40 ile ayni)
// UART  : 115200 8N1, C4 (PC->FPGA) / D4 (FPGA->PC)
// GPIO  : gpio[31:24] -> PMOD JA (gpio24 = JA1 = tetik), gpio[15:0] -> LED
// Bellek: IMEM/DMEM, build/aes_sca_imem.mem / aes_sca_dmem.mem ile baslatilir
module hornet_nexys4ddr_top #(
    parameter IMEM_INIT = "aes_sca_imem.mem",
    parameter DMEM_INIT = "aes_sca_dmem.mem"
) (
    input  wire        CLK100MHZ,
    input  wire        CPU_RESETN,
    input  wire        UART_TXD_IN,
    output wire        UART_RXD_OUT,
    output wire [15:0] LED,
    output wire [7:0]  JA
);

    reg [1:0] dcnt = 2'd0;
    always @(posedge CLK100MHZ) dcnt <= dcnt + 2'd1;
    wire clk;
    BUFG u_bufg25 (.I(dcnt[1]), .O(clk));

    reg [3:0] rst_sr = 4'h0;
    always @(posedge clk) rst_sr <= {rst_sr[2:0], CPU_RESETN};
    wire rst_n = rst_sr[3];

    wire [31:0] gpio_o, gpio_oe;

    hornet_soc #(.IMEM_SIZE(65536), .DMEM_SIZE(65536),
                 .IMEM_INIT(IMEM_INIT), .DMEM_INIT(DMEM_INIT),
                 .CLK_FREQ(25000000), .BAUD(115200), .BOOT_ADDR(32'h0000_0000),
                 .RV_M(1), .RV_F(1)) u_soc (
        .clk_i(clk), .rst_ni(rst_n),
        .uart_rx_i(UART_TXD_IN), .uart_tx_o(UART_RXD_OUT),
        .gpio_i(32'd0), .gpio_o(gpio_o), .gpio_oe_o(gpio_oe),
        .meip_i(1'b0), .irq_i(14'd0),
        .m_axi_awaddr(), .m_axi_awprot(), .m_axi_awvalid(), .m_axi_awready(1'b0),
        .m_axi_wdata(), .m_axi_wstrb(), .m_axi_wvalid(), .m_axi_wready(1'b0),
        .m_axi_bresp(2'b00), .m_axi_bvalid(1'b0), .m_axi_bready(),
        .m_axi_araddr(), .m_axi_arprot(), .m_axi_arvalid(), .m_axi_arready(1'b0),
        .m_axi_rdata(32'd0), .m_axi_rresp(2'b00), .m_axi_rvalid(1'b0), .m_axi_rready());

    assign LED = gpio_o[15:0];
    assign JA  = gpio_o[31:24];

endmodule
