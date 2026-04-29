// RGB/Gray 颜色格式转换模块

module rgb565_to_rgb888(
    input      [15:0] rgb565,
    output     [23:0] rgb888
    );

wire [4:0] r5;
wire [5:0] g6;
wire [4:0] b5;

assign r5 = rgb565[15:11];
assign g6 = rgb565[10:5];
assign b5 = rgb565[4:0];

// 低位用高位近似补齐，避免颜色明显偏暗。
assign rgb888 = {r5, r5[4:2], g6, g6[5:4], b5, b5[4:2]};

endmodule


module rgb888_to_gray(
    input      [23:0] rgb888,
    output     [7:0] gray
    );

wire [7:0] r;
wire [7:0] g;
wire [7:0] b;
wire [15:0] gray_sum;

assign r = rgb888[23:16];
assign g = rgb888[15:8];
assign b = rgb888[7:0];

// gray = (77*R + 150*G + 29*B) >> 8
assign gray_sum = ((r << 6) + (r << 3) + (r << 2) + r) +
                  ((g << 7) + (g << 4) + (g << 2) + (g << 1)) +
                  ((b << 4) + (b << 3) + (b << 2) + b);
assign gray = gray_sum[15:8];

endmodule
