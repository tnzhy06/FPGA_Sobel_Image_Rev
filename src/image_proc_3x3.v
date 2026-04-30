// 3x3 图像处理流水线模块。
// 输入是当前窗口扫描到的 8-bit 灰度像素，输出：
// 1. gauss_gray：3x3 高斯滤波结果；
// 2. grad_gray ：Sobel 梯度强度图；
// 3. edge_flag ：与阈值比较后的二值边缘标志。
//
// 重要说明：
// - 3x3 运算必须同时拿到当前像素周围的 9 个点；
// - FPGA 实时扫描时不能回头读已经扫过的像素，所以用两行行缓存保存前两行；
// - 当前行用移位寄存器保存最近 3 个像素；
// - 本模块只使用加法、减法、移位和比较，不使用乘法器、除法器或浮点运算。

module image_proc_3x3(
    input             clk,          // 像素时钟
    input             rst_n,        // 低有效复位
    input             pixel_valid,  // 当前输入像素是否有效
    input      [10:0] img_x,        // 当前像素在 250x200 窗口内的 X 坐标
    input      [10:0] img_y,        // 当前像素在 250x200 窗口内的 Y 坐标
    input      [7:0]  gray_in,      // 当前输入灰度像素
    input      [7:0]  threshold,    // Sobel 二值化阈值
    input             use_gaussian, // 1：Sobel 输入使用高斯结果；0：Sobel 输入使用原始灰度
    output reg [7:0]  gauss_gray,   // 高斯滤波灰度输出
    output reg [7:0]  grad_gray,    // Sobel 梯度输出
    output reg        edge_flag     // 二值边缘输出
    );

parameter IMG_WIDTH = 250;

// 高斯处理使用的两行缓存：
// g_line0 保存上一行，g_line1 保存上上一行。
reg [7:0] g_line0 [0:IMG_WIDTH-1];
reg [7:0] g_line1 [0:IMG_WIDTH-1];

// Sobel 处理使用的两行缓存：
// Sobel 可以选择原始灰度或高斯灰度作为输入，因此单独维护一组缓存。
reg [7:0] s_line0 [0:IMG_WIDTH-1];
reg [7:0] s_line1 [0:IMG_WIDTH-1];

// 高斯 3x3 窗口寄存器，命名含义：
// top：上上行，mid：上一行，bot：当前行；
// 0/1/2：从左到右三个像素。
reg [7:0] g_top0;
reg [7:0] g_top1;
reg [7:0] g_top2;
reg [7:0] g_mid0;
reg [7:0] g_mid1;
reg [7:0] g_mid2;
reg [7:0] g_bot0;
reg [7:0] g_bot1;
reg [7:0] g_bot2;

// Sobel 3x3 窗口寄存器，结构与高斯窗口相同。
reg [7:0] s_top0;
reg [7:0] s_top1;
reg [7:0] s_top2;
reg [7:0] s_mid0;
reg [7:0] s_mid1;
reg [7:0] s_mid2;
reg [7:0] s_bot0;
reg [7:0] s_bot1;
reg [7:0] s_bot2;

reg [7:0] sobel_src; // 送入 Sobel 行缓存的像素，可选原始灰度或高斯灰度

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

// 读出同一列的上一行/上上一行像素。
assign g_prev1 = g_line0[img_x];
assign g_prev2 = g_line1[img_x];
assign s_prev1 = s_line0[img_x];
assign s_prev2 = s_line1[img_x];

// 3x3 高斯核：
//   1 2 1
//   2 4 2
//   1 2 1
// 权重和为 16，所以最后右移 4 位。
assign gauss_sum = g_top0 + (g_top1 << 1) + g_top2 +
                   (g_mid0 << 1) + (g_mid1 << 2) + (g_mid2 << 1) +
                   g_bot0 + (g_bot1 << 1) + g_bot2;

// Sobel 横向核 Gx：
//  -1  0 +1
//  -2  0 +2
//  -1  0 +1
// 这里分成左侧权重和、右侧权重和，再相减取绝对值。
assign gx_left   = s_top0 + (s_mid0 << 1) + s_bot0;
assign gx_right  = s_top2 + (s_mid2 << 1) + s_bot2;

// Sobel 纵向核 Gy：
//  -1 -2 -1
//   0  0  0
//  +1 +2 +1
assign gy_top    = s_top0 + (s_top1 << 1) + s_top2;
assign gy_bottom = s_bot0 + (s_bot1 << 1) + s_bot2;

// 绝对值和梯度近似：
// 真正的梯度幅值 sqrt(Gx^2 + Gy^2) 代价较高；
// 工程中常用 abs(Gx)+abs(Gy) 近似，效果足够且硬件简单。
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
        // 第一级：原始灰度进入高斯行缓存。
        // 当前列 img_x 的上一行数据下移到上上一行缓存；
        // 当前输入 gray_in 写入上一行缓存，供后续扫描使用。
        g_line1[img_x] <= g_line0[img_x];
        g_line0[img_x] <= gray_in;

        // 横向 3 像素窗口移动：
        // 每来一个新像素，原来的 top1/top2 左移，新读出的 g_prev2 进入 top2。
        // img_x==0 时表示新行开始，左侧没有有效像素，用 0 填充边界。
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

        // 前两行/前两列无法形成完整 3x3 窗口，直接输出原灰度，避免边界异常。
        if ((img_x >= 11'd2) && (img_y >= 11'd2))
            gauss_gray <= gauss_sum[11:4];
        else
            gauss_gray <= gray_in;

        // sw_b[6] 控制 Sobel 输入是否使用高斯平滑后的结果。
        sobel_src <= use_gaussian ? gauss_gray : gray_in;

        // 第二级：Sobel 输入进入自己的行缓存和 3x3 窗口。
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

        // Sobel 梯度最大可能超过 255，显示为 8-bit 灰度时需要饱和到 255。
        if ((img_x >= 11'd2) && (img_y >= 11'd2)) begin
            if (grad_sum > 12'd255)
                grad_gray <= 8'd255;
            else
                grad_gray <= grad_sum[7:0];
        end
        else begin
            grad_gray <= 8'd0;
        end

        // 阈值分割：梯度大于等于 threshold 认为是边缘。
        if (grad_gray >= threshold)
            edge_flag <= 1'b1;
        else
            edge_flag <= 1'b0;
    end
    else begin
        // 非有效像素时不输出边缘，避免窗口外残留亮点。
        edge_flag <= 1'b0;
    end
end

endmodule
