// 颜色格式转换模块。
// 本工程中，图片 ROM 仍然输出 RGB565；从 ROM 读出后立即扩展为 RGB888。
// 后续灰度、高斯、Sobel、边缘叠加和 LCD 输出都使用 RGB888 或 8-bit 灰度。

module rgb565_to_rgb888(
    input      [15:0] rgb565,  // 输入 RGB565：R[4:0] G[5:0] B[4:0]
    output     [23:0] rgb888   // 输出 RGB888：R[7:0] G[7:0] B[7:0]
    );

wire [4:0] r5;
wire [5:0] g6;
wire [4:0] b5;

// RGB565 位域拆分。
assign r5 = rgb565[15:11];
assign g6 = rgb565[10:5];
assign b5 = rgb565[4:0];

// 扩展思路：
// 5 bit 红/蓝扩展到 8 bit 时，用高位补低位，例如 abcde -> abcdeabc；
// 6 bit 绿扩展到 8 bit 时，例如 abcdef -> abcdefab。
// 这样比低位直接补 0 更接近原始亮度，不会明显偏暗。
assign rgb888 = {r5, r5[4:2], g6, g6[5:4], b5, b5[4:2]};

endmodule


module rgb888_to_gray(
    input      [23:0] rgb888,  // 输入 RGB888
    output     [7:0] gray      // 输出 8-bit 灰度
    );

wire [7:0] r;
wire [7:0] g;
wire [7:0] b;
wire [15:0] gray_sum;

assign r = rgb888[23:16];
assign g = rgb888[15:8];
assign b = rgb888[7:0];

// 经典灰度近似公式：
// gray ≈ 0.299*R + 0.587*G + 0.114*B
// 用整数近似为：
// gray = (77*R + 150*G + 29*B) / 256
// 这里用右移 8 位代替除以 256，适合 FPGA 综合。
assign gray_sum = ((r << 6) + (r << 3) + (r << 2) + r) +
                  ((g << 7) + (g << 4) + (g << 2) + (g << 1)) +
                  ((b << 4) + (b << 3) + (b << 2) + b);

// 取高 8 位，相当于 gray_sum >> 8。
assign gray = gray_sum[15:8];

endmodule
