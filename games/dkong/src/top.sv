// top.sv - Donkey Kong on the Papilio Retrocade (Tang Primer 20K + ESP32-S3 / FPGA-Companion)
//
// Core: MiSTer Arcade-DonkeyKong (Katsumi Degawa / Sorgelig ..., see ../../../LICENSES.md).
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
pll_24m pll_c     (.clkout(clk_core), .lock(pll_lock_c), .clkin(clk_in));   // 783 MHz / 32 = 24.47 MHz (core wants 24.576)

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
  .joystick_strobe(), .extra_button0(), .extra_button1()
);

wire [1:0] system_reset;

wire [7:0] dip_sw1;
wire rotate, pattern;
wire [1:0] scanl;
sysctrl_dkong sysctrl_inst (
  .clk(clk_pixel), .reset(rst_pix),
  .data_in_strobe(mcu_sys_strobe), .data_in_start(mcu_start),
  .data_in(mcu_data_out), .data_out(sys_data_out),
  .int_out_n(pmod_companion_intn), .int_in({4'd0, sdc_int, 1'b0, hid_int, 1'b0}), .int_ack(int_ack),
  .system_reset(system_reset), .dip_sw1(dip_sw1), .rotate(rotate), .pattern(pattern), .scanl(scanl)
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
wire [16:0] dn_addr;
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
  joystick0[6] | joystick1[6] | kbd_keys[8],       // 8 bomb (pad X)
  joystick0[7] | joystick1[7] | kbd_keys[7],       // 7 fire (pad Y)
  kbd_keys[6],                                     // 6 start 2 (keyboard 2)
  joystick0[5] | joystick1[5] | kbd_keys[5],       // 5 start 1 (pad B)
  joystick0[4] | joystick1[4] | kbd_keys[4],       // 4 coin (pad A)
  joystick0[3] | joystick1[3] | kbd_keys[3],       // 3 up
  joystick0[2] | joystick1[2] | kbd_keys[2],       // 2 down
  joystick0[1] | joystick1[1] | kbd_keys[1],       // 1 left
  joystick0[0] | joystick1[0] | kbd_keys[0] };     // 0 right
reg [8:0] in_pix;
always @(posedge clk_pixel) in_pix <= in_word;

// cross into the core domain (slow signals, two flop synchronisers)
reg [8:0]  in_c1, in_c2;
reg [7:0]  sw1_c1, sw1_c2;
reg [2:0]  ctl_c1, ctl_c2;        // reset, rotate, pattern
reg        ld_c1, ld_c2;
reg        dn_t1, dn_t2, dn_t3;
reg [16:0] dn_addr_c;
reg [7:0]  dn_data_c;
reg        dn_wr_c;
always @(posedge clk_core) begin
  in_c1 <= in_pix;       in_c2 <= in_c1;
  sw1_c1 <= dip_sw1; sw1_c2 <= sw1_c1;
  ctl_c1 <= { pattern, rotate, system_reset[0] }; ctl_c2 <= ctl_c1;
  ld_c1 <= loading;      ld_c2 <= ld_c1;
  dn_t1 <= dn_toggle; dn_t2 <= dn_t1; dn_t3 <= dn_t2;
  dn_wr_c <= (dn_t2 != dn_t3);
  if (dn_t2 != dn_t3) begin dn_addr_c <= dn_addr; dn_data_c <= dn_data; end
end

// ------------------------------------------------- the Donkey Kong core
wire [3:0]  vr, vg, vb;
wire        hbl0, vbl, clk_pix_o;
wire [15:0] audio;
wire core_reset = rst_core | ctl_c2[0] | ld_c2;

// pixel enable = rising edge of the core's pixel clock output; hblank is delayed 8 pixels as in MiSTer
reg cpd, vce;
reg [8:0] hbl_sr;
always @(posedge clk_core) begin
  cpd <= clk_pix_o; vce <= clk_pix_o & ~cpd;
  if (clk_pix_o & ~cpd) hbl_sr <= {hbl_sr[7:0], hbl0};
end
wire hbl = hbl_sr[8];

wire m_right = in_c2[0], m_left = in_c2[1], m_down = in_c2[2], m_up = in_c2[3];
// coin and start taps from the keyboard path can be shorter than the game's 60 Hz polling: stretch them to ~85 ms
reg [21:0] coin_h, s1_h, s2_h;
reg coin_d, s1_d, s2_d;
always @(posedge clk_core) begin
  coin_d <= in_c2[4]; s1_d <= in_c2[5]; s2_d <= in_c2[6];
  if (in_c2[4] & ~coin_d) coin_h <= 22'h1fffff; else if (coin_h != 0) coin_h <= coin_h - 22'd1;
  if (in_c2[5] & ~s1_d)   s1_h   <= 22'h1fffff; else if (s1_h != 0)   s1_h   <= s1_h - 22'd1;
  if (in_c2[6] & ~s2_d)   s2_h   <= 22'h1fffff; else if (s2_h != 0)   s2_h   <= s2_h - 22'd1;
end
wire m_coin = in_c2[4] | (coin_h != 0), m_start1 = in_c2[5] | (s1_h != 0), m_start2 = in_c2[6] | (s2_h != 0), m_fire = in_c2[7] | in_c2[8];

// ROMs (loaded from the SD image): main 32 KB, sound CPU 4 KB, sample ROM 12 KB (walk, jump)
reg [7:0] cpu_rom [0:32767];
reg [7:0] snd_rom [0:4095];
reg [7:0] wav_rom [0:12287];
wire [15:0] main_rom_a;
wire [11:0] sub_rom_a;
wire [18:0] wav_rom_a;
reg  [7:0] main_rom_do, sub_rom_do, wav_rom_do;
always @(posedge clk_core) begin
  if (dn_wr_c && dn_addr_c < 17'h8000) cpu_rom[dn_addr_c[14:0]] <= dn_data_c;
  main_rom_do <= cpu_rom[main_rom_a[14:0]];
end
always @(posedge clk_core) begin
  if (dn_wr_c && dn_addr_c >= 17'hE000 && dn_addr_c < 17'hF000) snd_rom[dn_addr_c[11:0]] <= dn_data_c;
  sub_rom_do <= snd_rom[sub_rom_a];
end
always @(posedge clk_core) begin
  if (dn_wr_c && dn_addr_c >= 17'h10000 && dn_addr_c < 17'h13000) wav_rom[dn_addr_c[16:0] - 17'h10000] <= dn_data_c;
  wav_rom_do <= (wav_rom_a[18:16] == 3'b001 && wav_rom_a[15:0] < 16'd12288) ? wav_rom[wav_rom_a[13:0]] : 8'h80;
end

dkong_top dkong (
  .I_CLK_24576M(clk_core), .I_RESETn(~core_reset),
  .I_U1(~m_up), .I_D1(~m_down), .I_L1(~m_left), .I_R1(~m_right), .I_J1(~m_fire),
  .I_U2(~m_up), .I_D2(~m_down), .I_L2(~m_left), .I_R2(~m_right), .I_J2(~m_fire),
  .I_S1(~m_start1), .I_S2(~m_start2), .I_C1(~m_coin),
  .I_DIP_SW(sw1_c2),
  .I_DKJR(1'b0), .I_DK3B(1'b0), .I_RADARSCP(1'b0), .I_PESTPLCE(1'b0),
  .O_PIX(clk_pix_o),
  .flip_screen(1'b0), .use_emulated_sfx(1'b1), .H_OFFSET(9'd0), .V_OFFSET(9'd0),
  .O_SOUND_DAT(audio),
  .O_VGA_R(vr), .O_VGA_G(vg), .O_VGA_B(vb),
  .O_H_BLANK(hbl0), .O_V_BLANK(vbl), .O_VGA_H_SYNCn(), .O_VGA_V_SYNCn(),
  .DL_ADDR(dn_addr_c[15:0]), .DL_WR(dn_wr_c && !dn_addr_c[16]), .DL_DATA(dn_data_c),
  .MAIN_CPU_A(main_rom_a), .MAIN_CPU_DO(main_rom_do),
  .SND_ROM_A(sub_rom_a), .SND_ROM_DO(sub_rom_do),
  .WAV_ROM_A(wav_rom_a), .WAV_ROM_DO(wav_rom_do),
  .paused(1'b0),
  .hs_address(16'd0), .hs_data_out(), .hs_data_in(8'd0), .hs_write(1'b0), .hs_access(1'b0)
);

// ------------------------------------------------- frame buffer
wire        wr_en, wr_full;
wire [15:0] wr_addr;
wire [7:0]  wr_data;

gal_capture #(.H(224), .CCW(0), .XSTART(0)) capture (
  .clk(clk_core), .reset(rst_core),
  .rot(ctl_c2[1]), .pat(ctl_c2[2]),
  .video_ce(vce), .hblank(hbl), .vblank(vbl), .rgb({vr[3:1], vg[3:1], vb[3:2]}),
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


gal_scan #(.H(224)) scan (
  .clk(clk_pixel), .rot(rot_p2), .cx(cx), .cy(cy), .rgb(rgb_g),
  .req_toggle(req_toggle), .req_base(req_base), .req_words(req_words), .req_half(req_half),
  .lb_raddr(lb_raddr), .lb_q(lb_q)
);

// audio: core output is signed 16 bit
// box-car average over 512 core clocks (about 48 kHz) in the core domain, then a stable-value capture in the pixel domain
reg [24:0] aud_acc;
reg [8:0]  aud_n;
reg [15:0] aud_avg;
always @(posedge clk_core) begin
  aud_n <= aud_n + 9'd1;
  if (aud_n == 9'd0) begin aud_avg <= aud_acc[24:9]; aud_acc <= {{9{audio[15]}}, audio}; end
  else aud_acc <= aud_acc + {{9{audio[15]}}, audio};
end
reg [15:0] aud_s1, aud_s2, aud_s3;
always @(posedge clk_pixel) begin
  aud_s1 <= aud_avg; aud_s2 <= aud_s1;
  if (aud_s1 == aud_s2) aud_s3 <= aud_s2;
end

hdmi #(.VIDEO_ID_CODE(65), .VIDEO_WIDE(0), .VIDEO_REFRESH_RATE(60),
    .AUDIO_RATE(48000), .AUDIO_BIT_WIDTH(16),
    .VENDOR_NAME( { "MiST", 32'd0} ),
    .PRODUCT_DESCRIPTION( {"DonkeyKong", 24'd0} )
) hdmi_inst (
  .clk_pixel_x5(clk_pixel_x5),
  .clk_pixel(clk_pixel),
  .clk_audio(clk_audio),
  .reset(rst_pix),
  .rgb(rgb),
  .audio_sample_word( { aud_s3, aud_s3 } ),
  .tmds(tmds),
  .tmds_clock(tmds_clock),
  .cx(cx),
  .cy(cy)
);

endmodule
