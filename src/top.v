// 顶层模块：
// 1. 例化 LCD PLL，产生 LCD 像素时钟。
// 2. 例化 lcd_driver，产生 LCD 时序和当前像素坐标。
// 3. 例化 lcd_display，根据坐标输出 RGB888 像素数据。
// 4. 复位采用 sw_b[7] 电平控制：sw_b[7]=1 正常运行，sw_b[7]=0 保持复位。
module top(
    input           sys_clk,   // 板载系统时钟，送入 PLL
    input   [7:0]   key_a,     // 按键，高电平有效；key_a[0..3] 控制阈值
    input   [7:0]   sw_b,      // 开关，高电平有效；sw_b[7] 为系统运行/复位控制
    output          lcd_hs,    // LCD 行同步
    output          lcd_vs,    // LCD 场同步
    output          lcd_de,    // LCD 数据有效信号
    output  [23:0]  lcd_rgb,   // LCD RGB888 输出
    output          lcd_bl,    // LCD 背光
    output          lcd_rst,   // LCD 复位
    output          lcd_pclk   // LCD 像素时钟
    );

wire        lcd_clk_w;     // PLL 输出的 LCD 像素时钟
wire        locked_w;      // PLL 锁定标志，锁定后时钟稳定
wire        rst_n_w;       // 内部低有效复位，送给显示时序和图像处理模块
wire [23:0] pixel_data_w;  // lcd_display 生成的 RGB888 像素数据
wire [10:0] pixel_xpos_w;  // lcd_driver 请求的当前像素 X 坐标
wire [10:0] pixel_ypos_w;  // lcd_driver 请求的当前像素 Y 坐标

// sw_b[7] 是系统复位电平：
// - sw_b[7] = 1：如果 PLL 已锁定，则系统正常运行；
// - sw_b[7] = 0：lcd_driver/lcd_display 一直保持复位状态。
assign rst_n_w = locked_w & sw_b[7];

lcd_pll u_lcd_pll(
    .inclk0 (sys_clk),
    .areset (1'b0),      // PLL 不由外部复位脚控制，保持持续工作
    .c0     (lcd_clk_w),
    .locked (locked_w)
);

// LCD 时序模块：
// 输入 RGB888 pixel_data，输出 LCD 引脚时序，同时提前一个像素给出坐标请求。
lcd_driver u_lcd_driver(
    .lcd_clk    (lcd_clk_w),
    .sys_rst_n  (rst_n_w),

    .lcd_hs     (lcd_hs),
    .lcd_vs     (lcd_vs),
    .lcd_de     (lcd_de),
    .lcd_rgb    (lcd_rgb),
    .lcd_bl     (lcd_bl),
    .lcd_rst    (lcd_rst),
    .lcd_pclk   (lcd_pclk),

    .pixel_data (pixel_data_w),
    .pixel_xpos (pixel_xpos_w),
    .pixel_ypos (pixel_ypos_w)
);

// 图像显示与处理模块：
// 根据 pixel_xpos/pixel_ypos 读取 ROM 并生成 6 个窗口和阈值条。
lcd_display u_lcd_display(
    .lcd_clk    (lcd_clk_w),
    .sys_rst_n  (rst_n_w),

    .pixel_xpos (pixel_xpos_w),
    .pixel_ypos (pixel_ypos_w),
    .key_a      (key_a),
    .sw_b       (sw_b),
    .pixel_data (pixel_data_w)
);

endmodule
