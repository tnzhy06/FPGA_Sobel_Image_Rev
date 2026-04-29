module lcd_driver(
    input           lcd_clk,
    input           sys_rst_n,

    output          lcd_hs,
    output          lcd_vs,
    output          lcd_de,
    output  [23:0]  lcd_rgb,
    output          lcd_bl,
    output          lcd_rst,
    output          lcd_pclk,

    input   [23:0]  pixel_data,
    output  [10:0]  pixel_xpos,
    output  [10:0]  pixel_ypos
    );

// ATK-MD0700R-800480 typical timing values.
// The table does not provide separate HS/VS pulse widths, so this driver uses
// DE mode and keeps lcd_hs/lcd_vs at their inactive high level.
parameter [10:0] H_BACK  = 11'd46;
parameter [10:0] H_DISP  = 11'd800;
parameter [10:0] H_FRONT = 11'd210;
parameter [10:0] H_TOTAL = 11'd1056;

parameter [10:0] V_BACK  = 11'd23;
parameter [10:0] V_DISP  = 11'd480;
parameter [10:0] V_FRONT = 11'd22;
parameter [10:0] V_TOTAL = 11'd525;

localparam [10:0] H_ACT_BEGIN = H_BACK;
localparam [10:0] H_ACT_END   = H_BACK + H_DISP;
localparam [10:0] V_ACT_BEGIN = V_BACK;
localparam [10:0] V_ACT_END   = V_BACK + V_DISP;

reg [10:0] cnt_h;
reg [10:0] cnt_v;

wire active_area;
wire data_req_area;

assign lcd_bl   = 1'b1;
assign lcd_rst  = sys_rst_n;
assign lcd_pclk = lcd_clk;
assign lcd_hs   = 1'b1;
assign lcd_vs   = 1'b1;

assign active_area = (cnt_h >= H_ACT_BEGIN) && (cnt_h < H_ACT_END) &&
                     (cnt_v >= V_ACT_BEGIN) && (cnt_v < V_ACT_END);

// Request pixel_data one clock before lcd_de so registered ROM data can align
// with the active display pixel.
assign data_req_area = (cnt_h >= (H_ACT_BEGIN - 1'b1)) &&
                       (cnt_h <  (H_ACT_END   - 1'b1)) &&
                       (cnt_v >= V_ACT_BEGIN) &&
                       (cnt_v <  V_ACT_END);

assign lcd_de  = active_area;
assign lcd_rgb = active_area ? pixel_data : 24'd0;

assign pixel_xpos = data_req_area ? (cnt_h - (H_ACT_BEGIN - 1'b1)) : 11'd0;
assign pixel_ypos = data_req_area ? (cnt_v - V_ACT_BEGIN) : 11'd0;

always @(posedge lcd_clk or negedge sys_rst_n) begin
    if (!sys_rst_n)
        cnt_h <= 11'd0;
    else if (cnt_h == H_TOTAL - 1'b1)
        cnt_h <= 11'd0;
    else
        cnt_h <= cnt_h + 1'b1;
end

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
