// LCD 时序驱动模块。
// 该模块只负责 LCD 扫描时序，不做图像处理：
// 1. 用行计数器 cnt_h 和场计数器 cnt_v 产生 800x480 有效显示区域；
// 2. 在有效显示区域输出 lcd_de 和 RGB888 数据；
// 3. 提前一个像素时钟给出 pixel_xpos/pixel_ypos，让上游模块有时间准备 pixel_data。

module lcd_driver(
    input           lcd_clk,     // LCD 像素时钟
    input           sys_rst_n,   // 低有效复位

    output          lcd_hs,      // 行同步，本工程使用 DE 模式，保持高电平
    output          lcd_vs,      // 场同步，本工程使用 DE 模式，保持高电平
    output          lcd_de,      // 数据使能，高电平表示 RGB 数据有效
    output  [23:0]  lcd_rgb,     // RGB888 输出到 LCD
    output          lcd_bl,      // LCD 背光使能
    output          lcd_rst,     // LCD 复位输出
    output          lcd_pclk,    // LCD 像素时钟输出

    input   [23:0]  pixel_data,  // 上游模块提供的当前像素 RGB888 数据
    output  [10:0]  pixel_xpos,  // 请求的像素 X 坐标
    output  [10:0]  pixel_ypos   // 请求的像素 Y 坐标
    );

// ATK-MD0700R-800480 常用时序参数。
// H_BACK/H_DISP/H_FRONT/H_TOTAL 分别表示行方向后肩、有效区、前肩、总周期。
parameter [10:0] H_BACK  = 11'd46;
parameter [10:0] H_DISP  = 11'd800;
parameter [10:0] H_FRONT = 11'd210;
parameter [10:0] H_TOTAL = 11'd1056;

// V_BACK/V_DISP/V_FRONT/V_TOTAL 分别表示场方向后肩、有效区、前肩、总周期。
parameter [10:0] V_BACK  = 11'd23;
parameter [10:0] V_DISP  = 11'd480;
parameter [10:0] V_FRONT = 11'd22;
parameter [10:0] V_TOTAL = 11'd525;

// 有效显示区的开始和结束位置。
localparam [10:0] H_ACT_BEGIN = H_BACK;
localparam [10:0] H_ACT_END   = H_BACK + H_DISP;
localparam [10:0] V_ACT_BEGIN = V_BACK;
localparam [10:0] V_ACT_END   = V_BACK + V_DISP;

reg [10:0] cnt_h;  // 行扫描计数器，0 到 H_TOTAL-1 循环
reg [10:0] cnt_v;  // 场扫描计数器，0 到 V_TOTAL-1 循环

wire active_area;    // 当前计数位置是否在 LCD 有效显示区
wire data_req_area;  // 提前一个像素的数据请求区域

assign lcd_bl   = 1'b1;       // 背光常开
assign lcd_rst  = sys_rst_n;  // LCD 复位跟随系统复位
assign lcd_pclk = lcd_clk;    // 输出像素时钟给 LCD
assign lcd_hs   = 1'b1;       // DE 模式下 HS/VS 保持非有效电平
assign lcd_vs   = 1'b1;

// active_area 对应真正输出到屏幕上的 800x480 像素区域。
assign active_area = (cnt_h >= H_ACT_BEGIN) && (cnt_h < H_ACT_END) &&
                     (cnt_v >= V_ACT_BEGIN) && (cnt_v < V_ACT_END);

// pixel_data 通常来自 ROM 或经过流水线处理的逻辑，有一个时钟延迟。
// 因此这里提前 1 个 lcd_clk 给出坐标请求，下一拍 lcd_de 有效时数据正好对齐。
assign data_req_area = (cnt_h >= (H_ACT_BEGIN - 1'b1)) &&
                       (cnt_h <  (H_ACT_END   - 1'b1)) &&
                       (cnt_v >= V_ACT_BEGIN) &&
                       (cnt_v <  V_ACT_END);

assign lcd_de  = active_area;
assign lcd_rgb = active_area ? pixel_data : 24'd0;

// 在数据请求区域输出有效坐标；非请求区域坐标输出 0，避免上游误读 ROM。
assign pixel_xpos = data_req_area ? (cnt_h - (H_ACT_BEGIN - 1'b1)) : 11'd0;
assign pixel_ypos = data_req_area ? (cnt_v - V_ACT_BEGIN) : 11'd0;

// 行计数器：每个像素时钟加 1，到一行总周期末尾回到 0。
always @(posedge lcd_clk or negedge sys_rst_n) begin
    if (!sys_rst_n)
        cnt_h <= 11'd0;
    else if (cnt_h == H_TOTAL - 1'b1)
        cnt_h <= 11'd0;
    else
        cnt_h <= cnt_h + 1'b1;
end

// 场计数器：只有一行结束时才加 1，到一帧总周期末尾回到 0。
always @(posedge lcd_clk or negedge sys_rst_n) begin
    if (!sys_rst_n)
        cnt_v <= 11'd0;
    else if (cnt_h == H_TOTAL - 1'b1) begin
        if (cnt_v == V_TOTAL - 1'b1)
            cnt_v <= 11'd0;
        else
            cnt_v <= cnt_v + 1'b1;
    end
end

endmodule
