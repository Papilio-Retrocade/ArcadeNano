// top.sv - Scramble on the Papilio Retrocade (Tang Primer 20K + ESP32-S3 / FPGA-Companion)
//
// Core: MiSTer Arcade-Scramble (MikeJ / Katsumi Degawa / Sorgelig ..., see ../../../LICENSES.md).
// ROM: loaded from a .rom file on the SD card (Companion file selector), never in the bitstream.
// Video: core 256x224 RGB332 -> SDRAM frame buffer -> 768x576 HDMI, optional 90 degree rotation.
// Wrapper parts derived from harbaum Pacman-TangNano9k / MiSTeryNano / NanoApple2 (GPL-3.0).

module top (
  input  clk_in,                 // 27 MHz

  input  pmod_companion_clk,
  input  pmod_companion_ss,
  output pmod_companion_dout,
  input  pmod_companion_din,
  output pmod_companion_intn,

  output       tmds_clk_n,
  output       tmds_clk_p,
  output [2:0] tmds_d_n,
  output [2:0] tmds_d_p,

  // SD card (in the Tang's slot)
  output       sd_clk,
  inout        sd_cmd,
  inout  [3:0] sd_dat,

  // 16 bit SDRAM
  output        O_sdram_clk,
  output        O_sdram_cs_n,
  output        O_sdram_cas_n,
  output        O_sdram_ras_n,
  output        O_sdram_wen_n,
  inout  [15:0] IO_sdram_dq,
  output [12:0] O_sdram_addr,
  output [1:0]  O_sdram_ba,
  output [1:0]  O_sdram_dqm
);

// ---------------------------------------------------------------- clocks
wire clk_pixel_x5, clk_pixel, clk_sdram, clk_core;
wire pll_lock_h, pll_lock_c;

pll_174m pll_hdmi (.clkout(clk_pixel_x5), .lock(pll_lock_h), .clkin(clk_in));   // 174 MHz
pll_25m pll_c     (.clkout(clk_core), .lock(pll_lock_c), .clkin(clk_in));   // 810 MHz VCO / 2 / 16 = 25.31 MHz (1.25% fast)

Gowin_CLKDIV clk_div_5 (.clkout(clk_pixel), .hclkin(clk_pixel_x5), .resetn(pll_lock_h));   // 34.8 MHz

CLKDIV clk_div_2 (.CLKOUT(clk_sdram), .HCLKIN(clk_pixel_x5), .RESETN(pll_lock_h), .CALIB(1'b0));
defparam clk_div_2.DIV_MODE = "2";
defparam clk_div_2.GSREN = "false";                                                         // 87 MHz

wire pll_lock = pll_lock_h;      // pixel and SDRAM side run as soon as the HDMI PLL locks (the core PLL has its own reset)

// reset synchronisers
reg [3:0] rst_pix_sr = 4'hf, rst_core_sr = 4'hf;
always @(posedge clk_pixel) rst_pix_sr  <= { rst_pix_sr[2:0],  ~pll_lock };
always @(posedge clk_core)  rst_core_sr <= { rst_core_sr[2:0], ~pll_lock_c };
wire rst_pix  = rst_pix_sr[3];
wire rst_core = rst_core_sr[3];

// 48 kHz audio clock for HDMI
reg clk_audio;
reg [8:0] aclk_cnt;
always @(posedge clk_pixel) begin
  if (aclk_cnt < 9'd361) aclk_cnt <= aclk_cnt + 9'd1;
  else begin aclk_cnt <= 9'd0; clk_audio <= ~clk_audio; end
end

// ------------------------------------------------- FPGA-Companion link
wire mcu_sys_strobe, mcu_hid_strobe, mcu_osd_strobe, mcu_sdc_strobe, mcu_start;
wire [7:0] mcu_data_out, sys_data_out, hid_data_out, sdc_data_out;
wire hid_int, sdc_int;
wire [7:0] int_ack;

mcu_spi mcu_spi_inst (
  .clk(clk_pixel), .reset(rst_pix),
  .spi_io_ss(pmod_companion_ss), .spi_io_clk(pmod_companion_clk),
  .spi_io_din(pmod_companion_din), .spi_io_dout(pmod_companion_dout),
  .mcu_sys_strobe(mcu_sys_strobe), .mcu_hid_strobe(mcu_hid_strobe),
  .mcu_osd_strobe(mcu_osd_strobe), .mcu_sdc_strobe(mcu_sdc_strobe),
  .mcu_start(mcu_start),
  .mcu_sys_din(sys_data_out), .mcu_hid_din(hid_data_out),
  .mcu_osd_din(8'h55), .mcu_sdc_din(sdc_data_out),
  .mcu_dout(mcu_data_out)
);

// USB gamepads and keyboard. joystick bits: 0 right, 1 left, 2 down, 3 up,
// 4..7 = the four action buttons. Select opens the OSD (never reaches the core).
wire [7:0] joystick0, joystick1;
wire [7:0] xb0, xb1;
wire [7:0] usb_kbd;
wire kbd_strobe;
hid hid_inst (
  .clk(clk_pixel), .reset(rst_pix),
  .data_in_strobe(mcu_hid_strobe), .data_in_start(mcu_start),
  .data_in(mcu_data_out), .data_out(hid_data_out),
  .db9_port(6'd0), .irq(hid_int), .iack(int_ack[1]),
  .usb_kbd(usb_kbd), .kbd_strobe(kbd_strobe),
  .joystick0(joystick0), .joystick1(joystick1), .numpad(),
  .mouse_btns(), .mouse_x(), .mouse_y(), .mouse_strobe(),
  .joystick0ax(), .joystick0ay(), .joystick1ax(), .joystick1ay(),
  .joystick_strobe(), .extra_button0(xb0), .extra_button1(xb1)
);

wire [1:0] system_reset;
wire [2:0] opt_coin;
wire [1:0] opt_lives;
wire opt_cab, opt_bonus, opt_cont;
wire rotate, pattern;
wire [1:0] scanl;
sysctrl_scramble sysctrl_inst (
  .clk(clk_pixel), .reset(rst_pix),
  .data_in_strobe(mcu_sys_strobe), .data_in_start(mcu_start),
  .data_in(mcu_data_out), .data_out(sys_data_out),
  .int_out_n(pmod_companion_intn), .int_in({4'd0, sdc_int, 1'b0, hid_int, 1'b0}), .int_ack(int_ack),
  .system_reset(system_reset), .opt_coin(opt_coin), .opt_lives(opt_lives), .opt_cab(opt_cab), .opt_bonus(opt_bonus), .opt_cont(opt_cont), .rotate(rotate), .pattern(pattern), .scanl(scanl)
);

// ------------------------------------------------- SD card and ROM loader
wire [63:0] sd_img_size;
wire [7:0]  sd_img_mounted;
wire [31:0] sd_lba;
wire        sd_rd, sd_busy, sd_done, sd_en;
wire [8:0]  sd_addr;
wire [7:0]  sd_byte;

sd_card #(.CLK_DIV(3'd0)) sd_card_inst (
  .rstn(~rst_pix), .clk(clk_pixel),
  .sdclk(sd_clk), .sdcmd(sd_cmd), .sddat(sd_dat),
  .data_strobe(mcu_sdc_strobe), .data_start(mcu_start),
  .data_in(mcu_data_out), .data_out(sdc_data_out),
  .irq(sdc_int), .iack(int_ack[3]),
  .image_size(sd_img_size), .image_mounted(sd_img_mounted),
  .rstart({7'd0, sd_rd}), .wstart(8'd0), .rsector(sd_lba), .rsrc(),
  .rbusy(sd_busy), .rdone(sd_done),
  .inbyte(8'd0), .outen(sd_en), .outaddr(sd_addr), .outbyte(sd_byte)
);

wire        loading, loaded, dn_toggle;
wire [15:0] dn_addr;
wire [7:0]  dn_data;
rom_loader loader (
  .clk(clk_pixel), .reset(rst_pix),
  .img_mounted(sd_img_mounted[0]), .img_size(sd_img_size[31:0]),
  .sd_lba(sd_lba), .sd_rd(sd_rd), .sd_busy(sd_busy), .sd_done(sd_done),
  .sd_en(sd_en), .sd_addr(sd_addr), .sd_data(sd_byte),
  .loading(loading), .loaded(loaded),
  .dn_toggle(dn_toggle), .dn_addr(dn_addr), .dn_data(dn_data)
);

// ------------------------------------------------- inputs (pixel clock domain)
// Keyboard (raw HID usage codes, bit 7 = release): 5 coin, 1 / 2 start, arrows, space = fire
reg [8:0] kbd_keys;    // 0 right, 1 left, 2 down, 3 up, 4 coin, 5 start1, 6 start2, 7 fire, 8 bomb
reg kbd_strobe_d;
always @(posedge clk_pixel) begin
  kbd_strobe_d <= kbd_strobe;
  if (rst_pix) kbd_keys <= 9'd0;
  else if (kbd_strobe != kbd_strobe_d) begin
    case (usb_kbd[6:0])
      7'h4f: kbd_keys[0] <= ~usb_kbd[7];
      7'h50: kbd_keys[1] <= ~usb_kbd[7];
      7'h51: kbd_keys[2] <= ~usb_kbd[7];
      7'h52: kbd_keys[3] <= ~usb_kbd[7];
      7'h22: kbd_keys[4] <= ~usb_kbd[7];   // 5
      7'h1e: kbd_keys[5] <= ~usb_kbd[7];   // 1
      7'h1f: kbd_keys[6] <= ~usb_kbd[7];   // 2
      7'h2c: kbd_keys[7] <= ~usb_kbd[7];   // space
      7'h1d: kbd_keys[8] <= ~usb_kbd[7];   // z = bomb
      default: ;
    endcase
  end
end

// Galaga is a 2 player alternating game: both players share the controls (as on MiSTer).
// A = coin, B = 1P start, X = 2P start, Y = fire; either pad or the keyboard.
wire [8:0] in_word = {
  joystick0[4] | joystick1[4] | kbd_keys[8],       // 8 bomb (pad A)
  joystick0[7] | joystick1[7] | kbd_keys[7],       // 7 fire (pad X)
  joystick0[6] | joystick1[6] | kbd_keys[6],       // 6 start 2 (right stick click, key 2)
  joystick0[5] | joystick1[5] | kbd_keys[5],       // 5 start 1 (left stick click or B, key 1)
  xb0[2] | xb1[2] | kbd_keys[4],                   // 4 coin (pad View/Select, key 5)
  joystick0[3] | joystick1[3] | kbd_keys[3],       // 3 up
  joystick0[2] | joystick1[2] | kbd_keys[2],       // 2 down
  joystick0[1] | joystick1[1] | kbd_keys[1],       // 1 left
  joystick0[0] | joystick1[0] | kbd_keys[0] };     // 0 right
reg [8:0] in_pix;
always @(posedge clk_pixel) in_pix <= in_word;

// cross into the core domain (slow signals, two flop synchronisers)
reg [8:0]  in_c1, in_c2;
reg [7:0]  opt_c1, opt_c2;
reg [2:0]  ctl_c1, ctl_c2;        // reset, rotate, pattern
reg        ld_c1, ld_c2;
reg        dn_t1, dn_t2, dn_t3;
reg [15:0] dn_addr_c;
reg [7:0]  dn_data_c;
reg        dn_wr_c;
always @(posedge clk_core) begin
  in_c1 <= in_pix;       in_c2 <= in_c1;
  opt_c1 <= { opt_cont, opt_bonus, opt_cab, opt_lives, opt_coin };  opt_c2 <= opt_c1;
  ctl_c1 <= { pattern, rotate, system_reset[0] }; ctl_c2 <= ctl_c1;
  ld_c1 <= loading;      ld_c2 <= ld_c1;
  dn_t1 <= dn_toggle; dn_t2 <= dn_t1; dn_t3 <= dn_t2;
  dn_wr_c <= (dn_t2 != dn_t3);
  if (dn_t2 != dn_t3) begin dn_addr_c <= dn_addr; dn_data_c <= dn_data; end
end

// ------------------------------------------------- the Scramble core
wire [7:0] vr, vg, vb;
wire       hbl, vbl;
wire [9:0] aud;
wire core_reset = rst_core | ctl_c2[0] | ld_c2;

// clock enables from the 25 MHz core clock (as in the MiSTer top)
reg [1:0] cdiv;
reg [3:0] c179;
reg ce_12, ce_6p, ce_6n, ce_1p79;
always @(posedge clk_core) begin
  cdiv <= cdiv + 2'd1;
  ce_12 <= cdiv[0];
  ce_6p <= cdiv[0] & ~cdiv[1];
  ce_6n <= cdiv[0] &  cdiv[1];
  ce_1p79 <= 1'b0;
  c179 <= c179 - 4'd1;
  if (c179 == 4'd0) begin c179 <= 4'd13; ce_1p79 <= 1'b1; end
end
wire vce = ce_6p;

// inputs, active low towards the core (as in the MiSTer top, Scramble mapping)
wire m_right = in_c2[0], m_left = in_c2[1], m_down = in_c2[2], m_up = in_c2[3];
wire m_coin = in_c2[4], m_start1 = in_c2[5], m_start2 = in_c2[6], m_fire_a = in_c2[7], m_fire_b = in_c2[8];
wire [7:0] input0 = ~{ m_coin, 1'b0, m_left, m_right, m_fire_a, 1'b0, m_fire_b, m_up };
wire [7:0] input1 = ~{ m_start1, m_start2, m_left, m_right, m_fire_a, m_fire_b, 2'b00 };
wire [7:0] input2 = ~{ 1'b0, m_down, 1'b0, m_up, 3'b000, m_down };
// Game selection: the last byte of the .rom file (offset 0xFFFF) is the MiSTer `mod` byte
// (0 Scramble, 1 Amidar, 2 Frogger, 3 Super Cobra). It is cleared at the start of every load.
reg [7:0] mod_r = 8'd0;
wire mod_wr = dn_wr_c && (dn_addr_c == 16'hFFFF);
always @(posedge clk_core) begin
  if (ld_c1 && !ld_c2) mod_r <= 8'd0;
  else if (mod_wr) mod_r <= dn_data_c;
end
wire is_amidar = (mod_r == 8'd1), is_frogger = (mod_r == 8'd2), is_scobra = (mod_r == 8'd3);
wire [1:0] hwsel = is_frogger ? 2'd1 : is_scobra ? 2'd2 : 2'd0;

// generic OSD options -> the DIP bit layout of each game (bits as in the MiSTer MRAs)
wire [2:0] o_coin  = opt_c2[2:0];
wire [1:0] o_lives = opt_c2[4:3];
wire       o_cab   = opt_c2[5], o_bonus = opt_c2[6], o_cont = opt_c2[7];
// coinage codes: 0 1c/1cr, 1 2c/1cr, 2 1c/2cr, 3 1c/3cr, 4 1c/4cr, 5 4c/3cr, 6 free (99 cr)
reg [1:0] coin_v;
always @* begin
  if (is_scobra) case (o_coin)       // 99cr, 1c/1cr, 2c/1cr, 4c/3cr
    3'd6: coin_v = 2'd0;  3'd0: coin_v = 2'd1;  3'd1: coin_v = 2'd2;  3'd5: coin_v = 2'd3;  default: coin_v = 2'd1;
  endcase else if (is_frogger || is_amidar) case (o_coin)   // 1c/1cr, 2c/1cr
    3'd1: coin_v = 2'd1;  default: coin_v = 2'd0;
  endcase else case (o_coin)         // Scramble: 1c/1cr .. 1c/4cr
    3'd2: coin_v = 2'd1;  3'd3: coin_v = 2'd2;  3'd4: coin_v = 2'd3;  default: coin_v = 2'd0;
  endcase
end
wire [7:0] sw0 = 8'hFF;
wire [7:0] sw1 = is_scobra ? { 6'b111111, (o_lives != 2'd0), o_cont } :     // Super Cobra: bit 8 continues, bit 9 lives
                 is_amidar ? { 6'b111111, ~o_lives } :                        // Amidar: 255, 5, 4, 3 (reverse order)
                             { 6'b111111, o_lives };
wire [7:0] sw2 = { 4'b1111, o_cab, is_amidar ? o_bonus : coin_v[1], coin_v[0], 1'b1 };

scramble_top scramble_inst (
  .O_VIDEO_R(vr), .O_VIDEO_G(vg), .O_VIDEO_B(vb),
  .O_HSYNC(), .O_VSYNC(), .O_HBLANK(hbl), .O_VBLANK(vbl),
  .dl_addr(dn_addr_c), .dl_data(dn_data_c), .dl_wr(dn_wr_c && !mod_wr),
  .pause(1'b0),
  .hs_address(11'd0), .hs_data_out(), .hs_data_in(8'd0), .hs_write(1'b0),
  .O_AUDIO(aud),
  .I_HWSEL({30'd0, hwsel}), .I_GALAXIAN_VIDEO(1'b0),
  .I_PA(sw0 & input0), .I_PB(sw1 & input1), .I_PC(sw2 & input2), .I_PD(8'hFF),
  .RESET(core_reset), .clk(clk_core),
  .ena_12(ce_12), .ena_6(ce_6p), .ena_6b(ce_6n), .ena_1_79(ce_1p79),
  .FlipVertical(1'b0)
);

// audio: 1.79 MHz unsigned 10-bit -> low-pass, DC removal, gain, hold stable for the HDMI clock domain
reg [3:0] a_div = 4'd0; reg [9:0] a_hold = 10'd0;
reg signed [17:0] a_lp = 18'sd0, a_dc = 18'sd0;
reg [15:0] audio = 16'd0;
wire signed [17:0] a_in = {4'd0, aud, 4'd0};
wire signed [17:0] a_diff = a_lp - a_dc;
wire signed [17:0] a_amp = a_diff <<< 2;
reg [9:0] a_win = 10'd0;
always @(posedge clk_core) begin
  a_div <= (a_div == 4'd13) ? 4'd0 : a_div + 4'd1;
  if (a_div == 4'd0) begin
    a_lp <= a_lp + ((a_in - a_lp) >>> 3);
    a_dc <= a_dc + ((a_lp - a_dc) >>> 14);
  end
  a_win <= (a_win == 10'd527) ? 10'd0 : a_win + 10'd1;
  if (a_win == 10'd0)
    audio <= (a_amp > 18'sd32767) ? 16'h7fff : (a_amp < -18'sd32768) ? 16'h8000 : a_amp[15:0];
end

// ------------------------------------------------- frame buffer
wire        wr_en, wr_full;
wire [15:0] wr_addr;
wire [7:0]  wr_data;

gal_capture capture (
  .clk(clk_core), .reset(rst_core),
  .rot(ctl_c2[1]), .pat(ctl_c2[2]),
  .video_ce(vce), .hblank(hbl), .vblank(vbl), .rgb({vr[7:5], vg[7:5], vb[7:6]}),
  .wr_en(wr_en), .wr_addr(wr_addr), .wr_data(wr_data), .wr_full(wr_full)
);

wire        req_toggle, req_half;
wire [15:0] req_base;
wire [8:0]  req_words, lb_raddr;
wire [15:0] lb_q;

gal_fb fb (
  .clk_sdram(clk_sdram), .clk_core(clk_core), .clk_pix(clk_pixel), .reset(~pll_lock),
  .wr_en(wr_en), .wr_addr(wr_addr), .wr_data(wr_data), .wr_full(wr_full),
  .req_toggle(req_toggle), .req_base(req_base), .req_words(req_words), .req_half(req_half),
  .lb_raddr(lb_raddr), .lb_q(lb_q),
  .sd_clk(O_sdram_clk), .sd_cs_n(O_sdram_cs_n), .sd_ras_n(O_sdram_ras_n),
  .sd_cas_n(O_sdram_cas_n), .sd_we_n(O_sdram_wen_n),
  .sd_addr(O_sdram_addr), .sd_ba(O_sdram_ba), .sd_dqm(O_sdram_dqm), .sd_dq(IO_sdram_dq)
);

// ------------------------------------------------- HDMI
wire [23:0] rgb, rgb_g;
reg rot_p1, rot_p2;
always @(posedge clk_pixel) begin rot_p1 <= rotate; rot_p2 <= rot_p1; end


wire [10:0] cx;
wire [9:0]  cy;
wire [2:0]  tmds;
wire        tmds_clock;
// scanlines: darken every second output line (vertical games: every second column, the original raster direction)
wire dim_sel = rot_p2 ? cx[0] : cy[0];
reg [23:0] rgb_s;
always @(posedge clk_pixel) begin
  if (scanl == 2'd0 || !dim_sel) rgb_s <= rgb_g;
  else if (scanl == 2'd1) rgb_s <= { rgb_g[23:16] - rgb_g[23:18], rgb_g[15:8] - rgb_g[15:10], rgb_g[7:0] - rgb_g[7:2] };   // 75 %
  else rgb_s <= { 1'b0, rgb_g[23:17], 1'b0, rgb_g[15:9], 1'b0, rgb_g[7:1] };                                               // 50 %
end

// on-screen display (Companion menu), drawn over the final picture
reg osd_hs_n, osd_vs_n;
always @(posedge clk_pixel) begin osd_hs_n <= ~(cx == 11'd871); osd_vs_n <= ~(cy == 10'd586); end

wire [5:0] osd_r, osd_g, osd_b;
osd_u8g2 osd_inst (
  .clk(clk_pixel), .reset(rst_pix),
  .data_in_strobe(mcu_osd_strobe), .data_in_start(mcu_start), .data_in(mcu_data_out),
  .hs(osd_hs_n), .vs(osd_vs_n),
  .r_in(rgb_s[23:18]), .g_in(rgb_s[15:10]), .b_in(rgb_s[7:2]),
  .r_out(osd_r), .g_out(osd_g), .b_out(osd_b), .osd_status()
);
assign rgb = { osd_r, 2'b00, osd_g, 2'b00, osd_b, 2'b00 };

ELVDS_OBUF tmds_bufds [3:0] (
  .I({tmds_clock, tmds}),
  .O({tmds_clk_p, tmds_d_p}),
  .OB({tmds_clk_n, tmds_d_n})
);


gal_scan scan (
  .clk(clk_pixel), .rot(rot_p2), .cx(cx), .cy(cy), .rgb(rgb_g),
  .req_toggle(req_toggle), .req_base(req_base), .req_words(req_words), .req_half(req_half),
  .lb_raddr(lb_raddr), .lb_q(lb_q)
);

// audio: core output is unsigned 16 bit, HDMI wants signed
reg [15:0] aud_s1, aud_s2;
always @(posedge clk_pixel) begin aud_s1 <= audio; aud_s2 <= aud_s1; end

hdmi #(.VIDEO_ID_CODE(65), .VIDEO_WIDE(0), .VIDEO_REFRESH_RATE(60),
    .AUDIO_RATE(48000), .AUDIO_BIT_WIDTH(16),
    .VENDOR_NAME( { "MiST", 32'd0} ),
    .PRODUCT_DESCRIPTION( {"Scramble Arcade", 24'd0} )
) hdmi_inst (
  .clk_pixel_x5(clk_pixel_x5),
  .clk_pixel(clk_pixel),
  .clk_audio(clk_audio),
  .reset(rst_pix),
  .rgb(rgb),
  .audio_sample_word( { aud_s2, aud_s2 } ),
  .tmds(tmds),
  .tmds_clock(tmds_clock),
  .cx(cx),
  .cy(cy)
);

endmodule
