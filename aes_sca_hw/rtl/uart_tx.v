`timescale 1ns / 1ps
//==============================================================================
// uart_tx.v  -  8N1 UART verici
// start=1 ve busy=0 iken data örneklenir; çerçeve: 1 start(0), 8 veri (LSB önce),
// 1 stop(1). Çıkış yazmaçlıdır (glitch yok).
//==============================================================================
module uart_tx #(
    parameter integer CLKS_PER_BIT = 868
) (
    input  wire       clk,
    input  wire       rst,
    input  wire       start,
    input  wire [7:0] data,
    output reg        tx,
    output wire       busy
);

    reg [9:0]  shreg;
    reg [3:0]  bit_cnt;
    reg [15:0] cnt;
    reg        busy_q;

    assign busy = busy_q;

    always @(posedge clk) begin
        if (rst) begin
            tx      <= 1'b1;
            shreg   <= 10'h3ff;
            bit_cnt <= 4'd0;
            cnt     <= 16'd0;
            busy_q  <= 1'b0;
        end else if (!busy_q) begin
            tx <= 1'b1;
            if (start) begin
                shreg   <= {1'b1, data, 1'b0};   // {stop, data, start}
                bit_cnt <= 4'd0;
                cnt     <= 16'd0;
                busy_q  <= 1'b1;
            end
        end else begin
            tx <= shreg[0];
            if (cnt == CLKS_PER_BIT - 1) begin
                cnt   <= 16'd0;
                shreg <= {1'b1, shreg[9:1]};
                if (bit_cnt == 4'd9)
                    busy_q <= 1'b0;
                else
                    bit_cnt <= bit_cnt + 4'd1;
            end else begin
                cnt <= cnt + 16'd1;
            end
        end
    end

endmodule
