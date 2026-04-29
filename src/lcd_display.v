module lcd_display(
    input             lcd_clk,      // LCD pixel clock
    input             sys_rst_n,    // Reset, active low

    input      [10:0] pixel_xpos,   // Requested pixel x coordinate
    input      [10:0] pixel_ypos,   // Requested pixel y coordinate
    input      [7:0]  key_a,        // Keys, active high
    input      [7:0]  sw_b,         // Switches, active high
    output     [23:0] pixel_data    // RGB888 pixel data
    );

localparam [10:0] IMG_WIDTH  = 11'd250;
localparam [10:0] IMG_HEIGHT = 11'd200;

localparam [23:0] BLACK = 24'h000000;
localparam [23:0] WHITE = 24'hFFFFFF;
localparam [23:0] RED   = 24'hFF0000;
localparam [23:0] GREEN = 24'h00E060;

wire        win_active;
wire [2:0]  win_id;
wire [10:0] img_xpos;
wire [10:0] img_ypos;
wire        bar_border;
wire        bar_fill;

wire        rom_rd_en;
wire [18:0] rom_row_addr;
wire [15:0] rom_addr;
wire [15:0] rom_data;
wire [23:0] src_rgb888;
wire [7:0]  src_gray;
wire [7:0]  threshold;
wire [5:0]  win_enable;

reg         rom_valid_d;
reg  [2:0]  win_id_d;
reg  [10:0] img_xpos_d;
reg  [10:0] img_ypos_d;
reg         bar_border_d;
reg         bar_fill_d;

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

assign win_enable = (sw_b[5:0] == 6'd0) ? 6'b111111 : sw_b[5:0];
assign rom_rd_en = win_active;

// 250 * y = 256*y - 4*y - 2*y，避免乘法器。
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

key_threshold_ctrl u_key_threshold_ctrl(
    .clk       (lcd_clk),
    .rst_n     (sys_rst_n),
    .key_in    (key_a),
    .threshold (threshold)
);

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

// 四个处理窗口分别维护行缓存，避免 6 个窗口扫描互相干扰。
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
                    selected_pixel = src_rgb888;
            end
            3'd1: begin
                if (win_enable[1])
                    selected_pixel = {src_gray, src_gray, src_gray};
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
                    selected_pixel = edge_4 ? WHITE : BLACK;
            end
            3'd5: begin
                if (win_enable[5])
                    selected_pixel = edge_5 ? RED : src_rgb888;
            end
            default: begin
                selected_pixel = BLACK;
            end
        endcase
    end
end

endmodule
