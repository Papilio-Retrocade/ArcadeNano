// gal_video.sv - Galaxian video capture (core clock domain) and HDMI scan-out
// (pixel clock domain) around the SDRAM frame buffer gal_fb.
// Part of the Papilio ArcadeNano project, GPL-3.0.

// ---------------------------------------------------------------------
// Capture: core RGB332 pixels (256x224 active) -> byte address in the
// display image. rot=0: dx=x, dy=y, DW=256.  rot=1 (90 deg clockwise):
// dx=223-y, dy=x, DW=224.  pat=1 replaces the core video by a test pattern.
// ---------------------------------------------------------------------
module gal_capture #(parameter H = 224, parameter CCW = 1, parameter XSTART = 0) (
  input             clk,
  input             reset,
  input             rot,
  input             pat,
  // core video
  input             video_ce,
  input             hblank,
  input             vblank,
  input      [7:0]  rgb,
  // frame buffer write port
  output reg        wr_en,
  output reg [15:0] wr_addr,
  output reg [7:0]  wr_data,
  input             wr_full
);

reg drop_seen;   // sticky: a game pixel arrived while the FIFO was full (shown as magenta corner in test pattern)


reg [8:0] x, y;
reg       hb_d;

wire [8:0] y223 = (H - 9'd1) - y;
// address arithmetic registered one clock after the pixel
reg        px_v;
reg [8:0]  px_x, px_y;
reg [7:0]  px_c;

// test pattern generator state
reg [8:0] tx, ty;
reg [2:0] tdiv;

// pattern colour for (x,y): corner marks make rotation visible
//   top-left red block, top-right green block, bottom-left blue block,
//   white frame, 32 pixel grey checker elsewhere
function [7:0] pat_color(input [8:0] px, input [8:0] py);
  begin
    if (px < 9'd32 && py < 9'd32)            pat_color = 8'b111_000_00;  // red
    else if (px >= 9'd224 && py < 9'd32)     pat_color = 8'b000_111_00;  // green
    else if (px < 9'd32 && py >= 9'd192)     pat_color = 8'b000_000_11;  // blue
    else if (px == 9'd0 || px == 9'd255 || py == 9'd0 || py == (H - 9'd1)) pat_color = 8'hFF;
    else if (py >= 9'd64 && py < 9'd80)    pat_color = px[0] ? 8'hFF : 8'h00;   // 1 px columns
    else if (py >= 9'd80 && py < 9'd96)    pat_color = py[0] ? 8'hFF : 8'h00;   // alternate rows
    else if (py >= 9'd96 && py < 9'd112)   pat_color = px[1] ? 8'h1F : 8'h00;   // 2 px columns, cyan-ish
    else if (py >= 9'd112 && py < 9'd128)  pat_color = (px[1:0]==2'd0) ? 8'h00 : (px[1:0]==2'd1) ? 8'h49 : (px[1:0]==2'd2) ? 8'hB6 : 8'hFF; // order test gray ramp
    else if (px[5] ^ py[5])                  pat_color = {px[7:5], py[7:5], 2'b01};
    else                                     pat_color = 8'b001_001_01;
  end
endfunction

always @(posedge clk) begin
  px_v <= 1'b0;
  if (reset) begin
    x <= 9'd0; y <= 9'd0; hb_d <= 1'b1; tx <= 9'd0; ty <= 9'd0; tdiv <= 3'd0;
  end else if (pat) begin
    // one pixel every 8 clocks (2.3 Mpixel/s at 18.45 MHz)
    tdiv <= tdiv + 3'd1;
    if (tdiv == 3'd0 && !wr_full) begin
      px_v <= 1'b1; px_x <= tx; px_y <= ty; px_c <= (tx < 9'd32 && ty < 9'd32 && drop_seen) ? 8'hE3 :
                       (ty >= 9'd40 && ty < 9'd48) ? (drop_cnt[4'd15 - tx[7:4]] ? 8'hFF : 8'h24) :
                       pat_color(tx, ty);
      if (tx == 9'd255) begin
        tx <= 9'd0;
        ty <= (ty == (H - 9'd1)) ? 9'd0 : ty + 9'd1;
      end else tx <= tx + 9'd1;
    end
  end else if (video_ce) begin
    hb_d <= hblank;
    if (vblank) y <= 9'd0;
    if (hblank) begin
      // the first XSTART columns never come out of the core (blanked): write them black during blanking
      if (!hb_d) begin
        x <= 9'd0;
        if (!vblank) y <= y + 9'd1;            // an active line just ended
      end else if (XSTART != 0 && !vblank && y < H && x < XSTART) begin
        px_v <= 1'b1; px_x <= x; px_y <= y; px_c <= 8'h00; x <= x + 9'd1;
      end
    end else if (!vblank) begin
      if (x < 9'd256 && y < H) begin
        px_v <= 1'b1; px_x <= x; px_y <= y; px_c <= rgb;
      end
      x <= x + 9'd1;
    end
  end
end

// per-frame drop flag: drop_cur collects drops in the running frame, drop_seen holds the last full frame
// (frozen while the test pattern is selected, so it can be read there)
reg [15:0] drop_cur, drop_cnt; reg vb_d;
always @(posedge clk) begin
  if (reset) begin drop_seen <= 1'b0; drop_cur <= 16'd0; drop_cnt <= 16'd0; vb_d <= 1'b0; end
  else if (!pat) begin
    if (wr_en && wr_full && drop_cur != 16'hFFFF) drop_cur <= drop_cur + 16'd1;
    vb_d <= vblank;
    if (vblank && !vb_d) begin drop_seen <= (drop_cur != 16'd0); drop_cnt <= drop_cur; drop_cur <= 16'd0; end
  end
end

// stage 2: address
wire [16:0] a_lin = {px_y, 8'd0} + px_x;              // unrotated: y*256 + x
wire [16:0] a_rot = CCW ? ((9'd255 - px_x) * H + px_y)   // ccw: dx=y, dy=255-x
                        : (px_x * H + (H - 9'd1 - px_y)); // cw: x*224 + (223-y)
always @(posedge clk) begin
  wr_en   <= px_v;
  wr_data <= px_c;
  wr_addr <= rot ? a_rot[15:0] : a_lin[15:0];
end

endmodule


// ---------------------------------------------------------------------
// Scan-out: HDMI custom mode 65 (768x576 visible, 976x597 total).
// Image is 2x scaled, centred:
//   rot=0: 512x448 at (128,64)   rot=1: 448x512 at (160,32)
// One source row is fetched per two output lines, one line ahead.
// ---------------------------------------------------------------------
module gal_scan #(parameter H = 224) (
  input             clk,
  input             rot,           // quasi static (synchronised by the caller)
  input      [10:0] cx,
  input      [9:0]  cy,
  output reg [23:0] rgb,

  output reg        req_toggle,
  output reg [15:0] req_base,
  output reg [8:0]  req_words,
  output reg        req_half,

  output reg [8:0]  lb_raddr,
  input      [15:0] lb_q
);

localparam [10:0] WR = 2*H;
wire [10:0] xoff  = rot ? (11'd768 - WR) / 2 : 11'd128;
wire [9:0]  yoff  = rot ? 10'd32  : (10'd576 - WR[9:0]) / 2;
wire [10:0] w2    = rot ? WR : 11'd512;
wire [9:0]  h2    = rot ? 10'd512 : WR[9:0];
wire [8:0]  nwrd  = rot ? H/2 : 9'd128;      // words per source row

// ---- row prefetch: at the start of line n request the row for line n+1
wire [9:0] m = (cy == 10'd596) ? 10'd0 : cy + 10'd1;
wire       m_in    = (m >= yoff) && (m < yoff + h2);
wire [9:0] m_rel   = m - yoff;
wire [8:0] m_row   = m_rel[9:1];
wire       m_first = m_in && !m_rel[0];
wire [15:0] m_base = rot ? ({7'd0, m_row} * (H/2)) : ({7'd0, m_row} * 16'd128);

always @(posedge clk) begin
  if (cx == 11'd0 && m_first) begin
    req_base  <= m_base;
    req_words <= nwrd;
    req_half  <= m_row[0];
    req_toggle <= ~req_toggle;
  end
end

// ---- display: two stage pipeline, aligned to cx by looking 3 pixels ahead
localparam DLY = 3;          // extra latency of the inferred line buffer BSRAM (measured on hardware)
wire [10:0] cxa  = cx + 11'd3 + DLY;
wire [10:0] xin  = cxa - xoff;
wire        in_x = (cxa >= xoff) && (xin < w2);
wire [9:0]  y_rel = cy - yoff;
wire        in_y = (cy >= yoff) && (cy < yoff + h2);
wire        half = y_rel[1];                    // (y_rel>>1)[0]

reg        inimg_d, sel_d, inimg_d2, sel_d2;
reg [DLY-1:0] inimg_x;
reg [DLY:0]   sel_x;      // one stage longer than inimg_x: the pixel select must line up with the word data
always @(posedge clk) begin
  lb_raddr <= { half, xin[9:2] };         // word = pixel>>1 = xin>>2 (2x scale)
  inimg_d  <= in_x && in_y;
  sel_d    <= xin[1];                           // second pixel of the word
  inimg_x  <= { inimg_x[DLY-2:0], inimg_d };
  sel_x    <= { sel_x[DLY-1:0], sel_d };
  inimg_d2 <= inimg_x[DLY-1];
  sel_d2   <= sel_x[DLY];
end

wire [7:0] pix = sel_d2 ? lb_q[15:8] : lb_q[7:0];
always @(posedge clk) begin
  if (inimg_d2) rgb <= { pix[7:5], pix[7:5], pix[7:6], pix[4:2], pix[4:2], pix[4:3], pix[1:0], pix[1:0], pix[1:0], pix[1:0] };
  else         rgb <= 24'h000000;
end

initial req_toggle = 1'b0;

endmodule
