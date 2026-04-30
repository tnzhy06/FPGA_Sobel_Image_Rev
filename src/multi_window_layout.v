// 多窗口布局模块。
// 功能：
// 1. 根据 LCD 当前扫描坐标 pixel_xpos/pixel_ypos 判断是否落在 6 个子窗口内；
// 2. 输出窗口编号 win_id，以及该窗口内部的图片坐标 img_x/img_y；
// 3. 判断屏幕底部阈值条的边框和填充区域。

module multi_window_layout(
    input      [10:0] pixel_xpos,   // LCD 当前请求的 X 坐标，范围约 0~799
    input      [10:0] pixel_ypos,   // LCD 当前请求的 Y 坐标，范围约 0~479
    input      [7:0]  threshold,    // 当前 Sobel 阈值，用于决定阈值条长度
    output reg        win_active,   // 当前像素是否位于某个子窗口内
    output reg [2:0]  win_id,       // 子窗口编号：0~5
    output reg [10:0] img_x,        // 映射到 250x200 原图内的 X 坐标
    output reg [10:0] img_y,        // 映射到 250x200 原图内的 Y 坐标
    output            bar_border,   // 当前像素是否为阈值条边框
    output            bar_fill      // 当前像素是否为阈值条填充部分
    );

// 原图尺寸。当前 ROM 中图片为 250x200。
localparam [10:0] IMG_W = 11'd250;
localparam [10:0] IMG_H = 11'd200;

// 6 个窗口的左上角坐标：
// 第一行：窗口 0/1/2，第二行：窗口 3/4/5。
localparam [10:0] X0 = 11'd10;
localparam [10:0] X1 = 11'd275;
localparam [10:0] X2 = 11'd540;
localparam [10:0] Y0 = 11'd10;
localparam [10:0] Y1 = 11'd228;

// 阈值条位置，放在屏幕下方，不遮挡 6 个图像窗口。
localparam [10:0] BAR_X0 = 11'd160;
localparam [10:0] BAR_X1 = 11'd640;
localparam [10:0] BAR_Y0 = 11'd452;
localparam [10:0] BAR_Y1 = 11'd468;

wire in_col0;
wire in_col1;
wire in_col2;
wire in_row0;
wire in_row1;
wire [18:0] bar_len_mul;
wire [10:0] bar_len;
wire [10:0] bar_end_x;

// 分别判断当前坐标是否落入某一列/某一行。
assign in_col0 = (pixel_xpos >= X0) && (pixel_xpos < X0 + IMG_W);
assign in_col1 = (pixel_xpos >= X1) && (pixel_xpos < X1 + IMG_W);
assign in_col2 = (pixel_xpos >= X2) && (pixel_xpos < X2 + IMG_W);
assign in_row0 = (pixel_ypos >= Y0) && (pixel_ypos < Y0 + IMG_H);
assign in_row1 = (pixel_ypos >= Y1) && (pixel_ypos < Y1 + IMG_H);

// 阈值条长度近似 threshold * 480 / 255。
// 为了避免综合出硬件除法器，这里用 threshold * 480 / 256 近似：
// 480 = 256 + 128 + 64 + 32，所以只需要移位和加法。
assign bar_len_mul = {threshold, 8'd0} + {1'b0, threshold, 7'd0} +
                     {2'b00, threshold, 6'd0} + {3'b000, threshold, 5'd0};
assign bar_len = bar_len_mul[18:8];
assign bar_end_x = BAR_X0 + bar_len;

// 阈值条边框：四条边为白色。
assign bar_border = ((pixel_xpos >= BAR_X0) && (pixel_xpos <= BAR_X1) &&
                    ((pixel_ypos == BAR_Y0) || (pixel_ypos == BAR_Y1))) ||
                    ((pixel_ypos >= BAR_Y0) && (pixel_ypos <= BAR_Y1) &&
                    ((pixel_xpos == BAR_X0) || (pixel_xpos == BAR_X1)));

// 阈值条填充：阈值越大，填充区域越长。
assign bar_fill = (pixel_xpos > BAR_X0) && (pixel_xpos < bar_end_x) &&
                  (pixel_ypos > BAR_Y0) && (pixel_ypos < BAR_Y1);

always @(*) begin
    // 默认表示当前像素不属于任何窗口。
    win_active = 1'b0;
    win_id     = 3'd0;
    img_x      = 11'd0;
    img_y      = 11'd0;

    if (in_row0 && in_col0) begin
        win_active = 1'b1;
        win_id = 3'd0;              // 窗口 0：原图
        img_x = pixel_xpos - X0;
        img_y = pixel_ypos - Y0;
    end
    else if (in_row0 && in_col1) begin
        win_active = 1'b1;
        win_id = 3'd1;              // 窗口 1：灰度图
        img_x = pixel_xpos - X1;
        img_y = pixel_ypos - Y0;
    end
    else if (in_row0 && in_col2) begin
        win_active = 1'b1;
        win_id = 3'd2;              // 窗口 2：高斯滤波图
        img_x = pixel_xpos - X2;
        img_y = pixel_ypos - Y0;
    end
    else if (in_row1 && in_col0) begin
        win_active = 1'b1;
        win_id = 3'd3;              // 窗口 3：Sobel 梯度图
        img_x = pixel_xpos - X0;
        img_y = pixel_ypos - Y1;
    end
    else if (in_row1 && in_col1) begin
        win_active = 1'b1;
        win_id = 3'd4;              // 窗口 4：二值边缘图
        img_x = pixel_xpos - X1;
        img_y = pixel_ypos - Y1;
    end
    else if (in_row1 && in_col2) begin
        win_active = 1'b1;
        win_id = 3'd5;              // 窗口 5：红色边缘叠加图
        img_x = pixel_xpos - X2;
        img_y = pixel_ypos - Y1;
    end
end

endmodule
