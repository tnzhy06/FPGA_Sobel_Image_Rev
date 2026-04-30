// LCD 显示与图像处理调度模块。
// 该模块处在 lcd_driver 和图片 ROM/处理链之间：
// 1. 根据 lcd_driver 给出的 pixel_xpos/pixel_ypos 判断当前属于哪个显示窗口；
// 2. 把窗口内坐标转换为 250x200 图片坐标，读取 RGB565 ROM；
// 3. 将 ROM 输出 RGB565 扩展为 RGB888，再生成灰度、高斯、Sobel、二值边缘和红色叠加图；
// 4. 根据窗口编号和 sw_b[5:0] 选择最终输出的 RGB888 像素。

module lcd_display(
    input             lcd_clk,      // LCD 像素时钟
    input             sys_rst_n,    // 低有效复位，由 top 中 sw_b[7] 和 PLL locked 生成

    input      [10:0] pixel_xpos,   // lcd_driver 提前请求的 X 坐标
    input      [10:0] pixel_ypos,   // lcd_driver 提前请求的 Y 坐标
    input      [7:0]  key_a,        // 按键，高电平有效，用于调节阈值
    input      [7:0]  sw_b,         // 开关，高电平有效，用于窗口显示和 Sobel 输入选择
    output     [23:0] pixel_data    // 输出给 lcd_driver 的 RGB888 像素
    );

localparam [23:0] BLACK = 24'h000000;
localparam [23:0] WHITE = 24'hFFFFFF;
localparam [23:0] RED   = 24'hFF0000;
localparam [23:0] GREEN = 24'h00E060;

// 布局模块输出：当前 LCD 坐标属于哪个窗口，以及对应原图内部坐标。
wire        win_active;
wire [2:0]  win_id;
wire [10:0] img_xpos;
wire [10:0] img_ypos;
wire        bar_border;
wire        bar_fill;

// ROM 读地址与数据。
wire        rom_rd_en;
wire [18:0] rom_row_addr;
wire [15:0] rom_addr;
wire [15:0] rom_data;

// ROM 输出 RGB565 后立即扩展为 RGB888，再转灰度。
wire [23:0] src_rgb888;
wire [7:0]  src_gray;

// 当前阈值和 6 个窗口的显示使能。
wire [7:0]  threshold;
wire [5:0]  win_enable;

// pic_rom 的 q 端口是寄存输出，因此这些信号延迟一拍与 rom_data 对齐。
reg         rom_valid_d;
reg  [2:0]  win_id_d;
reg  [10:0] img_xpos_d;
reg  [10:0] img_ypos_d;
reg         bar_border_d;
reg         bar_fill_d;

// 每个处理窗口各自实例化一套 3x3 处理链，避免不同行/不同窗口扫描互相影响。
wire [7:0] gauss_gray_2;
wire [7:0] grad_gray_2;
wire       edge_2;
wire [7:0] gauss_gray_3;
wire [7:0] grad_gray_3;
wire       edge_3;
wire [7:0] gauss_gray_4;
wire [7:0] grad_gray_4;
wire       edge_4;
wire [7:0] gauss_gray_5;
wire [7:0] grad_gray_5;
wire       edge_5;

reg  [23:0] selected_pixel;

// sw_b[5:0] 全为 0 时，默认 6 个窗口全部显示；
// 否则 sw_b[0]~sw_b[5] 分别控制 6 个窗口是否显示。
assign win_enable = (sw_b[5:0] == 6'd0) ? 6'b111111 : sw_b[5:0];
assign rom_rd_en = win_active;

// ROM 地址计算：
// 图片宽度为 250，所以地址 = img_y * 250 + img_x。
// 250*y = 256*y - 4*y - 2*y，用移位和减法代替乘法器。
assign rom_row_addr = ({img_ypos, 8'd0} - {5'd0, img_ypos, 2'd0}) -
                      {6'd0, img_ypos, 1'b0};
assign rom_addr = rom_rd_en ? (rom_row_addr[15:0] + {5'd0, img_xpos}) : 16'd0;

assign pixel_data = selected_pixel;

multi_window_layout u_layout(
    .pixel_xpos (pixel_xpos),
    .pixel_ypos (pixel_ypos),
    .threshold  (threshold),
    .win_active (win_active),
    .win_id     (win_id),
    .img_x      (img_xpos),
    .img_y      (img_ypos),
    .bar_border (bar_border),
    .bar_fill   (bar_fill)
);

// 阈值控制：key_a[0..3] 调节 threshold，threshold 同时用于二值化和阈值条显示。
key_threshold_ctrl u_key_threshold_ctrl(
    .clk       (lcd_clk),
    .rst_n     (sys_rst_n),
    .key_in    (key_a),
    .threshold (threshold)
);

// 单端口图片 ROM，数据格式仍为 RGB565。
pic_rom pic_rom_inst(
    .clock   (lcd_clk),
    .address (rom_addr),
    .rden    (rom_rd_en),
    .q       (rom_data)
);

rgb565_to_rgb888 u_rgb565_to_rgb888(
    .rgb565 (rom_data),
    .rgb888 (src_rgb888)
);

rgb888_to_gray u_rgb888_to_gray(
    .rgb888 (src_rgb888),
    .gray   (src_gray)
);

// 窗口 2 显示高斯滤波图。该实例也会计算梯度/边缘，但本窗口只使用 gauss_gray_2。
image_proc_3x3 u_proc_gauss_win(
    .clk          (lcd_clk),
    .rst_n        (sys_rst_n),
    .pixel_valid  (rom_valid_d && (win_id_d == 3'd2)),
    .img_x        (img_xpos_d),
    .img_y        (img_ypos_d),
    .gray_in      (src_gray),
    .threshold    (threshold),
    .use_gaussian (sw_b[6]),
    .gauss_gray   (gauss_gray_2),
    .grad_gray    (grad_gray_2),
    .edge_flag    (edge_2)
);

// 窗口 3 显示 Sobel 梯度灰度图。
image_proc_3x3 u_proc_grad_win(
    .clk          (lcd_clk),
    .rst_n        (sys_rst_n),
    .pixel_valid  (rom_valid_d && (win_id_d == 3'd3)),
    .img_x        (img_xpos_d),
    .img_y        (img_ypos_d),
    .gray_in      (src_gray),
    .threshold    (threshold),
    .use_gaussian (sw_b[6]),
    .gauss_gray   (gauss_gray_3),
    .grad_gray    (grad_gray_3),
    .edge_flag    (edge_3)
);

// 窗口 4 显示 Sobel 二值边缘图。
image_proc_3x3 u_proc_edge_win(
    .clk          (lcd_clk),
    .rst_n        (sys_rst_n),
    .pixel_valid  (rom_valid_d && (win_id_d == 3'd4)),
    .img_x        (img_xpos_d),
    .img_y        (img_ypos_d),
    .gray_in      (src_gray),
    .threshold    (threshold),
    .use_gaussian (sw_b[6]),
    .gauss_gray   (gauss_gray_4),
    .grad_gray    (grad_gray_4),
    .edge_flag    (edge_4)
);

// 窗口 5 显示红色边缘叠加图。
image_proc_3x3 u_proc_overlay_win(
    .clk          (lcd_clk),
    .rst_n        (sys_rst_n),
    .pixel_valid  (rom_valid_d && (win_id_d == 3'd5)),
    .img_x        (img_xpos_d),
    .img_y        (img_ypos_d),
    .gray_in      (src_gray),
    .threshold    (threshold),
    .use_gaussian (sw_b[6]),
    .gauss_gray   (gauss_gray_5),
    .grad_gray    (grad_gray_5),
    .edge_flag    (edge_5)
);

// 对齐 ROM 输出：
// pic_rom 的输出 q 比 address/rden 晚一拍，所以窗口编号、窗口内坐标、阈值条标志也延迟一拍。
always @(posedge lcd_clk or negedge sys_rst_n) begin
    if (!sys_rst_n) begin
        rom_valid_d  <= 1'b0;
        win_id_d     <= 3'd0;
        img_xpos_d   <= 11'd0;
        img_ypos_d   <= 11'd0;
        bar_border_d <= 1'b0;
        bar_fill_d   <= 1'b0;
    end
    else begin
        rom_valid_d  <= rom_rd_en;
        win_id_d     <= win_id;
        img_xpos_d   <= img_xpos;
        img_ypos_d   <= img_ypos;
        bar_border_d <= bar_border;
        bar_fill_d   <= bar_fill;
    end
end

// 根据当前区域选择最终输出像素：
// 阈值条优先级最高，其次是 6 个图像窗口，其他区域显示黑色。
always @(*) begin
    selected_pixel = BLACK;

    if (bar_border_d)
        selected_pixel = WHITE;
    else if (bar_fill_d)
        selected_pixel = GREEN;
    else if (rom_valid_d) begin
        case (win_id_d)
            3'd0: begin
                if (win_enable[0])
                    selected_pixel = src_rgb888;                         // 原图
            end
            3'd1: begin
                if (win_enable[1])
                    selected_pixel = {src_gray, src_gray, src_gray};      // 灰度图
            end
            3'd2: begin
                if (win_enable[2])
                    selected_pixel = {gauss_gray_2, gauss_gray_2, gauss_gray_2};
            end
            3'd3: begin
                if (win_enable[3])
                    selected_pixel = {grad_gray_3, grad_gray_3, grad_gray_3};
            end
            3'd4: begin
                if (win_enable[4])
                    selected_pixel = edge_4 ? WHITE : BLACK;             // 二值边缘
            end
            3'd5: begin
                if (win_enable[5])
                    selected_pixel = edge_5 ? RED : src_rgb888;          // 红色边缘叠加
            end
            default: begin
                selected_pixel = BLACK;
            end
        endcase
    end
end

endmodule
