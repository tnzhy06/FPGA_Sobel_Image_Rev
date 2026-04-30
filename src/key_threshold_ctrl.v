// Sobel 阈值按键控制模块。
// key_in 为高电平有效。模块内部做两件事：
// 1. 将外部按键信号同步到 clk 时钟域，降低亚稳态风险；
// 2. 做简单计数消抖，并把稳定后的上升沿转换成一次阈值加减操作。

module key_threshold_ctrl(
    input             clk,        // 与 LCD/图像处理相同的时钟
    input             rst_n,      // 低有效复位
    input      [7:0]  key_in,     // 外部按键输入，高电平有效
    output reg [7:0]  threshold   // 当前 Sobel 二值化阈值，范围 0~255
    );

parameter [7:0] THRESHOLD_INIT = 8'd80;     // 默认阈值
parameter [15:0] DEBOUNCE_MAX  = 16'd50000; // 消抖计数长度，可按实际时钟调整

reg [7:0]  key_sync0;                 // 第一级同步寄存器
reg [7:0]  key_sync1;                 // 第二级同步寄存器
reg [7:0]  key_state;                 // 消抖后的稳定按键状态
reg [7:0]  key_state_d;               // 上一拍稳定状态，用于上升沿检测
reg [15:0] debounce_cnt [0:7];        // 每个按键独立的消抖计数器

wire [7:0] key_posedge;
integer i;

// 上升沿：当前稳定状态为 1，上一拍稳定状态为 0。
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
        // 两级同步：外部按键信号不是 clk 同步信号，进入 FPGA 后先打一拍再打一拍。
        key_sync0   <= key_in;
        key_sync1   <= key_sync0;
        key_state_d <= key_state;

        // 简单消抖：
        // 如果同步后的输入与稳定状态相同，说明没有变化，计数清零；
        // 如果不同且持续足够长时间，才承认按键状态真的变化。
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

        // 阈值调节采用饱和加减，避免超过 0~255。
        // key[0]：慢速加 1；key[1]：慢速减 1；
        // key[2]：快速加 16；key[3]：快速减 16。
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
