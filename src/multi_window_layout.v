// 800x480 LCD 上的 2 行 x 3 列窗口布局和阈值条区域判断。

module multi_window_layout(
    input      [10:0] pixel_xpos,
    input      [10:0] pixel_ypos,
    input      [7:0]  threshold,
    output reg        win_active,
    output reg [2:0]  win_id,
    output reg [10:0] img_x,
    output reg [10:0] img_y,
    output            bar_border,
    output            bar_fill
    );

localparam [10:0] IMG_W = 11'd250;
localparam [10:0] IMG_H = 11'd200;

localparam [10:0] X0 = 11'd10;
localparam [10:0] X1 = 11'd275;
localparam [10:0] X2 = 11'd540;
localparam [10:0] Y0 = 11'd10;
localparam [10:0] Y1 = 11'd228;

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

assign in_col0 = (pixel_xpos >= X0) && (pixel_xpos < X0 + IMG_W);
assign in_col1 = (pixel_xpos >= X1) && (pixel_xpos < X1 + IMG_W);
assign in_col2 = (pixel_xpos >= X2) && (pixel_xpos < X2 + IMG_W);
assign in_row0 = (pixel_ypos >= Y0) && (pixel_ypos < Y0 + IMG_H);
assign in_row1 = (pixel_ypos >= Y1) && (pixel_ypos < Y1 + IMG_H);

// 近似 threshold * 480 / 255，避免综合出除法器。
assign bar_len_mul = {threshold, 8'd0} + {1'b0, threshold, 7'd0} +
                     {2'b00, threshold, 6'd0} + {3'b000, threshold, 5'd0};
assign bar_len = bar_len_mul[18:8];
assign bar_end_x = BAR_X0 + bar_len;

assign bar_border = ((pixel_xpos >= BAR_X0) && (pixel_xpos <= BAR_X1) &&
                    ((pixel_ypos == BAR_Y0) || (pixel_ypos == BAR_Y1))) ||
                    ((pixel_ypos >= BAR_Y0) && (pixel_ypos <= BAR_Y1) &&
                    ((pixel_xpos == BAR_X0) || (pixel_xpos == BAR_X1)));
assign bar_fill = (pixel_xpos > BAR_X0) && (pixel_xpos < bar_end_x) &&
                  (pixel_ypos > BAR_Y0) && (pixel_ypos < BAR_Y1);

always @(*) begin
    win_active = 1'b0;
    win_id     = 3'd0;
    img_x      = 11'd0;
    img_y      = 11'd0;

    if (in_row0 && in_col0) begin
        win_active = 1'b1;
        win_id = 3'd0;
        img_x = pixel_xpos - X0;
        img_y = pixel_ypos - Y0;
    end
    else if (in_row0 && in_col1) begin
        win_active = 1'b1;
        win_id = 3'd1;
        img_x = pixel_xpos - X1;
        img_y = pixel_ypos - Y0;
    end
    else if (in_row0 && in_col2) begin
        win_active = 1'b1;
        win_id = 3'd2;
        img_x = pixel_xpos - X2;
        img_y = pixel_ypos - Y0;
    end
    else if (in_row1 && in_col0) begin
        win_active = 1'b1;
        win_id = 3'd3;
        img_x = pixel_xpos - X0;
        img_y = pixel_ypos - Y1;
    end
    else if (in_row1 && in_col1) begin
        win_active = 1'b1;
        win_id = 3'd4;
        img_x = pixel_xpos - X1;
        img_y = pixel_ypos - Y1;
    end
    else if (in_row1 && in_col2) begin
        win_active = 1'b1;
        win_id = 3'd5;
        img_x = pixel_xpos - X2;
        img_y = pixel_ypos - Y1;
    end
end

endmodule
