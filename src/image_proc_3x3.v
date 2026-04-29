// 3x3 图像处理流水线：高斯平滑、Sobel 梯度、阈值边缘。
// 输入为 RGB888 和 8-bit 灰度；内部只使用加法、移位和比较。

module image_proc_3x3(
    input             clk,
    input             rst_n,
    input             pixel_valid,
    input      [10:0] img_x,
    input      [10:0] img_y,
    input      [7:0]  gray_in,
    input      [7:0]  threshold,
    input             use_gaussian,
    output reg [7:0]  gauss_gray,
    output reg [7:0]  grad_gray,
    output reg        edge_flag
    );

parameter IMG_WIDTH = 250;

reg [7:0] g_line0 [0:IMG_WIDTH-1];
reg [7:0] g_line1 [0:IMG_WIDTH-1];
reg [7:0] s_line0 [0:IMG_WIDTH-1];
reg [7:0] s_line1 [0:IMG_WIDTH-1];

reg [7:0] g_top0;
reg [7:0] g_top1;
reg [7:0] g_top2;
reg [7:0] g_mid0;
reg [7:0] g_mid1;
reg [7:0] g_mid2;
reg [7:0] g_bot0;
reg [7:0] g_bot1;
reg [7:0] g_bot2;

reg [7:0] s_top0;
reg [7:0] s_top1;
reg [7:0] s_top2;
reg [7:0] s_mid0;
reg [7:0] s_mid1;
reg [7:0] s_mid2;
reg [7:0] s_bot0;
reg [7:0] s_bot1;
reg [7:0] s_bot2;

reg [7:0] sobel_src;

wire [7:0] g_prev1;
wire [7:0] g_prev2;
wire [7:0] s_prev1;
wire [7:0] s_prev2;

wire [11:0] gauss_sum;
wire [10:0] gx_left;
wire [10:0] gx_right;
wire [10:0] gy_top;
wire [10:0] gy_bottom;
wire [10:0] abs_gx;
wire [10:0] abs_gy;
wire [11:0] grad_sum;

assign g_prev1 = g_line0[img_x];
assign g_prev2 = g_line1[img_x];
assign s_prev1 = s_line0[img_x];
assign s_prev2 = s_line1[img_x];

assign gauss_sum = g_top0 + (g_top1 << 1) + g_top2 +
                   (g_mid0 << 1) + (g_mid1 << 2) + (g_mid2 << 1) +
                   g_bot0 + (g_bot1 << 1) + g_bot2;

assign gx_left   = s_top0 + (s_mid0 << 1) + s_bot0;
assign gx_right  = s_top2 + (s_mid2 << 1) + s_bot2;
assign gy_top    = s_top0 + (s_top1 << 1) + s_top2;
assign gy_bottom = s_bot0 + (s_bot1 << 1) + s_bot2;
assign abs_gx    = (gx_right >= gx_left) ? (gx_right - gx_left) : (gx_left - gx_right);
assign abs_gy    = (gy_bottom >= gy_top) ? (gy_bottom - gy_top) : (gy_top - gy_bottom);
assign grad_sum  = abs_gx + abs_gy;

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        g_top0 <= 8'd0;
        g_top1 <= 8'd0;
        g_top2 <= 8'd0;
        g_mid0 <= 8'd0;
        g_mid1 <= 8'd0;
        g_mid2 <= 8'd0;
        g_bot0 <= 8'd0;
        g_bot1 <= 8'd0;
        g_bot2 <= 8'd0;
        s_top0 <= 8'd0;
        s_top1 <= 8'd0;
        s_top2 <= 8'd0;
        s_mid0 <= 8'd0;
        s_mid1 <= 8'd0;
        s_mid2 <= 8'd0;
        s_bot0 <= 8'd0;
        s_bot1 <= 8'd0;
        s_bot2 <= 8'd0;
        sobel_src  <= 8'd0;
        gauss_gray <= 8'd0;
        grad_gray  <= 8'd0;
        edge_flag  <= 1'b0;
    end
    else if (pixel_valid) begin
        // 第一级行缓存：原始灰度生成 3x3 窗口。
        g_line1[img_x] <= g_line0[img_x];
        g_line0[img_x] <= gray_in;

        if (img_x == 11'd0) begin
            g_top0 <= 8'd0;
            g_top1 <= 8'd0;
            g_top2 <= g_prev2;
            g_mid0 <= 8'd0;
            g_mid1 <= 8'd0;
            g_mid2 <= g_prev1;
            g_bot0 <= 8'd0;
            g_bot1 <= 8'd0;
            g_bot2 <= gray_in;
        end
        else begin
            g_top0 <= g_top1;
            g_top1 <= g_top2;
            g_top2 <= g_prev2;
            g_mid0 <= g_mid1;
            g_mid1 <= g_mid2;
            g_mid2 <= g_prev1;
            g_bot0 <= g_bot1;
            g_bot1 <= g_bot2;
            g_bot2 <= gray_in;
        end

        if ((img_x >= 11'd2) && (img_y >= 11'd2))
            gauss_gray <= gauss_sum[11:4];
        else
            gauss_gray <= gray_in;

        sobel_src <= use_gaussian ? gauss_gray : gray_in;

        // 第二级行缓存：可选择高斯结果或原始灰度作为 Sobel 输入。
        s_line1[img_x] <= s_line0[img_x];
        s_line0[img_x] <= sobel_src;

        if (img_x == 11'd0) begin
            s_top0 <= 8'd0;
            s_top1 <= 8'd0;
            s_top2 <= s_prev2;
            s_mid0 <= 8'd0;
            s_mid1 <= 8'd0;
            s_mid2 <= s_prev1;
            s_bot0 <= 8'd0;
            s_bot1 <= 8'd0;
            s_bot2 <= sobel_src;
        end
        else begin
            s_top0 <= s_top1;
            s_top1 <= s_top2;
            s_top2 <= s_prev2;
            s_mid0 <= s_mid1;
            s_mid1 <= s_mid2;
            s_mid2 <= s_prev1;
            s_bot0 <= s_bot1;
            s_bot1 <= s_bot2;
            s_bot2 <= sobel_src;
        end

        if ((img_x >= 11'd2) && (img_y >= 11'd2)) begin
            if (grad_sum > 12'd255)
                grad_gray <= 8'd255;
            else
                grad_gray <= grad_sum[7:0];
        end
        else begin
            grad_gray <= 8'd0;
        end

        if (grad_gray >= threshold)
            edge_flag <= 1'b1;
        else
            edge_flag <= 1'b0;
    end
    else begin
        edge_flag <= 1'b0;
    end
end

endmodule
