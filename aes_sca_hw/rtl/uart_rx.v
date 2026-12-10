`timescale 1ns / 1ps
//==============================================================================
// uart_rx.v  -  8N1 UART alıcı
// CLKS_PER_BIT = f_clk / baud  (100 MHz / 115200 = 868)
// Her bit ortasından örneklenir. Giriş 2 FF ile senkronlanır.
//==============================================================================
module uart_rx #(
    parameter integer CLKS_PER_BIT = 868
) (
    input  wire       clk,
    input  wire       rst,
    input  wire       rx,
    output reg  [7:0] data,
    output reg        valid      // 1 çevrimlik darbe
);

    localparam [1:0] S_IDLE  = 2'd0,
                     S_START = 2'd1,
                     S_DATA  = 2'd2,
                     S_STOP  = 2'd3;

    reg        rx_meta = 1'b1;
    reg        rx_sync = 1'b1;
    reg [1:0]  st;
    reg [15:0] cnt;
    reg [2:0]  bit_idx;
    reg [7:0]  shreg;

    always @(posedge clk) begin
        rx_meta <= rx;
        rx_sync <= rx_meta;
    end

    always @(posedge clk) begin
        if (rst) begin
            st      <= S_IDLE;
            cnt     <= 16'd0;
            bit_idx <= 3'd0;
            shreg   <= 8'd0;
            data    <= 8'd0;
            valid   <= 1'b0;
        end else begin
            valid <= 1'b0;
            case (st)
                S_IDLE: begin
                    cnt     <= 16'd0;
                    bit_idx <= 3'd0;
                    if (!rx_sync)
                        st <= S_START;
                end

                // Başlangıç bitinin ortasına kadar bekle, hâlâ 0 mı kontrol et
                S_START: begin
                    if (cnt == (CLKS_PER_BIT/2) - 1) begin
                        cnt <= 16'd0;
                        st  <= rx_sync ? S_IDLE : S_DATA;
                    end else begin
                        cnt <= cnt + 16'd1;
                    end
                end

                // 8 veri biti, LSB önce
                S_DATA: begin
                    if (cnt == CLKS_PER_BIT - 1) begin
                        cnt   <= 16'd0;
                        shreg <= {rx_sync, shreg[7:1]};
                        if (bit_idx == 3'd7)
                            st <= S_STOP;
                        bit_idx <= bit_idx + 3'd1;
                    end else begin
                        cnt <= cnt + 16'd1;
                    end
                end

                // Durma biti ortası: 1 ise bayt geçerli
                S_STOP: begin
                    if (cnt == CLKS_PER_BIT - 1) begin
                        cnt <= 16'd0;
                        st  <= S_IDLE;
                        if (rx_sync) begin
                            data  <= shreg;
                            valid <= 1'b1;
                        end
                    end else begin
                        cnt <= cnt + 16'd1;
                    end
                end
            endcase
        end
    end

endmodule
