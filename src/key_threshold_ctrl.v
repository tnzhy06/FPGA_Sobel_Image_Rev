// 按键阈值控制模块
// key_in 为高电平有效，内部做简单计数消抖和上升沿检测。

module key_threshold_ctrl(
    input             clk,
    input             rst_n,
    input      [7:0]  key_in,
    output reg [7:0]  threshold
    );

parameter [7:0] THRESHOLD_INIT = 8'd80;
parameter [15:0] DEBOUNCE_MAX  = 16'd50000;

reg [7:0]  key_sync0;
reg [7:0]  key_sync1;
reg [7:0]  key_state;
reg [7:0]  key_state_d;
reg [15:0] debounce_cnt [0:7];

wire [7:0] key_posedge;
integer i;

assign key_posedge = key_state & ~key_state_d;

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        key_sync0   <= 8'd0;
        key_sync1   <= 8'd0;
        key_state   <= 8'd0;
        key_state_d <= 8'd0;
        threshold   <= THRESHOLD_INIT;
        for (i = 0; i < 8; i = i + 1)
            debounce_cnt[i] <= 16'd0;
    end
    else begin
        key_sync0   <= key_in;
        key_sync1   <= key_sync0;
        key_state_d <= key_state;

        for (i = 0; i < 8; i = i + 1) begin
            if (key_sync1[i] == key_state[i]) begin
                debounce_cnt[i] <= 16'd0;
            end
            else if (debounce_cnt[i] >= DEBOUNCE_MAX) begin
                key_state[i] <= key_sync1[i];
                debounce_cnt[i] <= 16'd0;
            end
            else begin
                debounce_cnt[i] <= debounce_cnt[i] + 1'b1;
            end
        end

        if (key_posedge[0]) begin
            if (threshold != 8'd255)
                threshold <= threshold + 1'b1;
        end
        else if (key_posedge[1]) begin
            if (threshold != 8'd0)
                threshold <= threshold - 1'b1;
        end
        else if (key_posedge[2]) begin
            if (threshold > 8'd239)
                threshold <= 8'd255;
            else
                threshold <= threshold + 8'd16;
        end
        else if (key_posedge[3]) begin
            if (threshold < 8'd16)
                threshold <= 8'd0;
            else
                threshold <= threshold - 8'd16;
        end
    end
end

endmodule
