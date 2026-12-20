/* top.sv - Pac-Man on the Papilio Retrocade (GW2A-LV18PG256, ESP32-S3 FPGA-Companion)
 *
 * Derived from harbaum/Pacman-TangNano9k tangnano20k/src/top.sv (GPL-3.0).
 * Retrocade changes: pins, no buttons/DualShock; USB pads, DIP switches and
 * reset come from FPGA-Companion over SPI (mcu_spi, hid, sysctrl_arcade).
 * ROMs are NOT in the bitstream: pacman.rom is loaded from the SD card at run time
 * (rom_loader + rom_ram), see ../../docs/PORTING_PACMAN.md.
 */

// enable for 16:9 (1024*576) instead of 4:3 (768*576) video
`define WIDE

module top(
  input clk_in,                 // 27 MHz

  // ESP32-S3 FPGA-Companion SPI link
  input  pmod_companion_clk,
  input  pmod_companion_ss,
  input  pmod_companion_din,    // MOSI
  output pmod_companion_dout,   // MISO
  output pmod_companion_intn,

  output       tmds_clk_n,
  output       tmds_clk_p,
  output [2:0] tmds_d_n,
  output [2:0] tmds_d_p,

  // SD card (ROM image mounted by FPGA-Companion)
  output       sd_clk,
  inout        sd_cmd,
  inout  [3:0] sd_dat
);

`ifdef WIDE
// 1024x576p@60hz: 240.7 MHz HDMI clock
// actual hdmi clock = 239.14 MHz
// actual pixel clock = 47.828 MHz
// 47828000 / 48000 / 2 - 1 = 497
`define PLL pll_240m 
`define AUDIO_DIVISOR 9'd497
`define VIDEO_WIDE 1
`define PIXEL_CLOCK 47828000
`else
// 768x576p@60hz:  174.8 MHz HDMI clock, actual pixel clock = 34.8 MHz
// actual hdmi clock = 174 MHz
// actual pixel clock = 34.8 MHz
// 34800000 / 48000 / 2 - 1 = 361
`define PLL pll_174m 
`define AUDIO_DIVISOR 9'd361
`define VIDEO_WIDE 0
`define PIXEL_CLOCK  34800000
`endif

wire resetn;
wire [1:0] system_reset;          // from Companion variable R
assign resetn = ~system_reset[0];

wire [2:0] tmds;
wire tmds_clock;

wire clk_pixel;
wire clk_pixel_x5;

wire sys_resetn;                  // game reset: also held while no ROM is loaded
wire hdmi_resetn;                 // HDMI/OSD stay alive so the menu can load a ROM

`PLL pll_inst (
        .clkout(clk_pixel_x5), //output clkout
        .lock(pll_lock),
        .clkin(clk_in)
    );

Gowin_CLKDIV clk_div_5 (
        .clkout(clk_pixel),    // output clkout
        .hclkin(clk_pixel_x5), // input hclkin
        .resetn(pll_lock)      // input resetn
    );

// generate 48khz audio clock
reg clk_audio;
reg [8:0] aclk_cnt;
always @(posedge clk_pixel) begin
    // divisor = pixel clock / 48000 / 2 - 1
    if(aclk_cnt < `AUDIO_DIVISOR)
        aclk_cnt <= aclk_cnt + 9'd1;
    else begin
        aclk_cnt <= 9'd0;
        clk_audio <= ~clk_audio;
    end
end

/* -------------------- HDMI video and audio -------------------- */

// differential output
ELVDS_OBUF tmds_bufds [3:0] (
        .I({tmds_clock, tmds}),
        .O({tmds_clk_p, tmds_d_p}),
        .OB({tmds_clk_n, tmds_d_n})
);

logic [23:0] rgb;                // rgb color signal after scanlines and OSD
logic [23:0] rgb_g;              // rgb from the game video
logic [10:0] cx;                 // horizontal pixel counter
logic [9:0]  cy;                 // vertical pixel counter
reg [9:0] audio_out_register;    // register holding the single pacman audio channel
wire [15:0] audio_out = { {2{audio_out_register[9]}}, audio_out_register, 4'b0000 };

hdmi #(.VIDEO_ID_CODE(65), .VIDEO_WIDE(`VIDEO_WIDE), .VIDEO_REFRESH_RATE(60),
    .AUDIO_RATE(48000), .AUDIO_BIT_WIDTH(16),
    .VENDOR_NAME( { "MiST", 32'd0} ),
    .PRODUCT_DESCRIPTION( {"Pacman Arcade", 24'd0} )
) hdmi(
  .clk_pixel_x5(clk_pixel_x5),
  .clk_pixel(clk_pixel),
  .clk_audio(clk_audio),
  .reset(!hdmi_resetn),
  .rgb(rgb),
  .audio_sample_word( { audio_out, audio_out} ),
  .tmds(tmds),
  .tmds_clock(tmds_clock),
  .cx(cx),
  .cy(cy)
);

wire [7:0] cpu_dout;
wire [15:0] addr;
wire rd_n, wr_n;
wire cpu_en, mem_en;

timing timing_i (
    .clk(clk_pixel),
    .reset_n(sys_resetn),
    .cpu_en(cpu_en),
    .mem_en(mem_en)
);

/* -------------------- 4 * 4k main CPU ROM -------------------- */

wire [7:0] dout_rom_6e;
rom_ram #(.AW(12), .DW(8), .BASE(16'h0000)) pacman_6e_inst (
    .clk(clk_pixel), .ce(mem_en), .ad(addr[11:0]), .dout(dout_rom_6e),
    .dn_wr(dn_wr), .dn_addr(dn_addr_r), .dn_data(dn_data_r)
);

wire [7:0] dout_rom_6f;
rom_ram #(.AW(12), .DW(8), .BASE(16'h1000)) pacman_6f_inst (
    .clk(clk_pixel), .ce(mem_en), .ad(addr[11:0]), .dout(dout_rom_6f),
    .dn_wr(dn_wr), .dn_addr(dn_addr_r), .dn_data(dn_data_r)
);

wire [7:0] dout_rom_6h;
rom_ram #(.AW(12), .DW(8), .BASE(16'h2000)) pacman_6h_inst (
    .clk(clk_pixel), .ce(mem_en), .ad(addr[11:0]), .dout(dout_rom_6h),
    .dn_wr(dn_wr), .dn_addr(dn_addr_r), .dn_data(dn_data_r)
);

wire [7:0] dout_rom_6j;
rom_ram #(.AW(12), .DW(8), .BASE(16'h3000)) pacman_6j_inst (
    .clk(clk_pixel), .ce(mem_en), .ad(addr[11:0]), .dout(dout_rom_6j),
    .dn_wr(dn_wr), .dn_addr(dn_addr_r), .dn_data(dn_data_r)
);

/* -------------------- FPGA-Companion link (ESP32-S3 over SPI) -------------------- */
// clk_pixel (47.8 MHz) is the system clock here as well.
wire mcu_sys_strobe, mcu_hid_strobe, mcu_osd_strobe, mcu_sdc_strobe, mcu_start;
wire [7:0] mcu_data_out, sys_data_out, hid_data_out, sdc_data_out;
wire hid_int, sdc_int;
wire [7:0] int_ack;

mcu_spi mcu_spi_inst (
  .clk(clk_pixel), .reset(!pll_lock),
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
// 4..7 = the four action buttons (A/B/X/Y or Cross/Circle/Square/Triangle).
// Select is used by Companion to open the OSD and never reaches the core.
wire [7:0] joystick0, joystick1;
wire [7:0] usb_kbd;
wire kbd_strobe;
hid hid_inst (
  .clk(clk_pixel), .reset(!pll_lock),
  .data_in_strobe(mcu_hid_strobe), .data_in_start(mcu_start),
  .data_in(mcu_data_out), .data_out(hid_data_out),
  .db9_port(6'd0), .irq(hid_int), .iack(int_ack[1]),
  .usb_kbd(usb_kbd), .kbd_strobe(kbd_strobe),
  .joystick0(joystick0), .joystick1(joystick1), .numpad(),
  .mouse_btns(), .mouse_x(), .mouse_y(), .mouse_strobe(),
  .joystick0ax(), .joystick0ay(), .joystick1ax(), .joystick1ay(),
  .joystick_strobe(), .extra_button0(), .extra_button1()
);

wire [1:0] scanl;
wire [7:0] dip_a;       // DIP switch port 0x5080, built from the OSD lists
sysctrl_arcade sysctrl_inst (
  .clk(clk_pixel), .reset(!pll_lock),
  .data_in_strobe(mcu_sys_strobe), .data_in_start(mcu_start),
  .data_in(mcu_data_out), .data_out(sys_data_out),
  .int_out_n(pmod_companion_intn), .int_in({4'd0, sdc_int, 1'b0, hid_int, 1'b0}), .int_ack(int_ack),
  .system_reset(system_reset),
  .dip_a(dip_a),
  .scanl(scanl)
);

/* -------------------- SD card and ROM loader (pacman.rom) -------------------- */
wire [63:0] sd_img_size;
wire [7:0]  sd_img_mounted;
wire [31:0] sd_lba;
wire        sd_rd, sd_busy, sd_done, sd_en;
wire [8:0]  sd_addr;
wire [7:0]  sd_byte;

sd_card #(.CLK_DIV(3'd1)) sd_card_inst (
  .rstn(pll_lock), .clk(clk_pixel),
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
  .clk(clk_pixel), .reset(!pll_lock),
  .img_mounted(sd_img_mounted[0]), .img_size(sd_img_size[31:0]),
  .sd_lba(sd_lba), .sd_rd(sd_rd), .sd_busy(sd_busy), .sd_done(sd_done),
  .sd_en(sd_en), .sd_addr(sd_addr), .sd_data(sd_byte),
  .loading(loading), .loaded(loaded),
  .dn_toggle(dn_toggle), .dn_addr(dn_addr), .dn_data(dn_data)
);
// same clock domain: turn the toggle into a one cycle write strobe
reg dn_t_d, dn_wr;
reg [15:0] dn_addr_r;
reg [7:0]  dn_data_r;
always @(posedge clk_pixel) begin
  dn_t_d <= dn_toggle;
  dn_wr <= (dn_toggle != dn_t_d);
  dn_addr_r <= dn_addr; dn_data_r <= dn_data;
end


/* -------------------- scanlines and on-screen menu -------------------- */
reg [23:0] rgb_s;
always @(posedge clk_pixel) begin
  if (scanl == 2'd0 || !cy[0]) rgb_s <= rgb_g;
  else if (scanl == 2'd1) rgb_s <= { rgb_g[23:16] - rgb_g[23:18], rgb_g[15:8] - rgb_g[15:10], rgb_g[7:0] - rgb_g[7:2] };
  else rgb_s <= { 1'b0, rgb_g[23:17], 1'b0, rgb_g[15:9], 1'b0, rgb_g[7:1] };
end
reg osd_hs_n, osd_vs_n;
always @(posedge clk_pixel) begin osd_hs_n <= ~(cx == 11'd1185); osd_vs_n <= ~(cy == 10'd586); end
wire [5:0] osd_r, osd_g, osd_b;
osd_u8g2 osd_inst (
  .clk(clk_pixel), .reset(!pll_lock),
  .data_in_strobe(mcu_osd_strobe), .data_in_start(mcu_start), .data_in(mcu_data_out),
  .hs(osd_hs_n), .vs(osd_vs_n),
  .r_in(rgb_s[23:18]), .g_in(rgb_s[15:10]), .b_in(rgb_s[7:2]),
  .r_out(osd_r), .g_out(osd_g), .b_out(osd_b), .osd_status()
);
assign rgb = { osd_r, 2'b00, osd_g, 2'b00, osd_b, 2'b00 };

/* -------------------- buttons and switches -------------------- */
// Keyboard (raw HID usage codes from Companion, bit 7 = key release):
// 5 coin, 1 / 2 start, arrow keys = player 1 stick (MAME-style)
reg [6:0] kbd_keys;       // 0 right, 1 left, 2 down, 3 up, 4 coin, 5 start1, 6 start2
reg kbd_strobe_d;
always @(posedge clk_pixel) begin
  kbd_strobe_d <= kbd_strobe;
  if (!sys_resetn) kbd_keys <= 7'd0;
  else if (kbd_strobe != kbd_strobe_d) begin
    case (usb_kbd[6:0])
      7'h4f: kbd_keys[0] <= ~usb_kbd[7];
      7'h50: kbd_keys[1] <= ~usb_kbd[7];
      7'h51: kbd_keys[2] <= ~usb_kbd[7];
      7'h52: kbd_keys[3] <= ~usb_kbd[7];
      7'h22: kbd_keys[4] <= ~usb_kbd[7];   // 5
      7'h1e: kbd_keys[5] <= ~usb_kbd[7];   // 1
      7'h1f: kbd_keys[6] <= ~usb_kbd[7];   // 2
      default: ;
    endcase
  end
end

// active low inputs of the original board
wire p1_right = ~(joystick0[0] | kbd_keys[0]), p1_left = ~(joystick0[1] | kbd_keys[1]),
     p1_down  = ~(joystick0[2] | kbd_keys[2]), p1_up   = ~(joystick0[3] | kbd_keys[3]);
wire coin1  = ~(joystick0[4] | joystick1[4] | kbd_keys[4]);   // action button 1 of either pad
wire start1 = ~(joystick0[5] | joystick1[5] | kbd_keys[5]);   // action button 2
wire start2 = ~(joystick0[6] | joystick1[6] | kbd_keys[6]);   // action button 3
// 2nd player directions are not wired in Phase A (upright cabinet, shared stick)
wire p2_right = ~joystick1[0], p2_left = ~joystick1[1], p2_down = ~joystick1[2], p2_up = ~joystick1[3];

//  credit, coin2, coin1, test_l, p1 down, p1 right, p1 left, p1 up
wire [7:0] buttons_a = { 2'b11, coin1, 1'b1, p1_down, p1_right, p1_left, p1_up };
// cocktail/upright, start2, start1, test, p2 down, p2 right, p2 left, p2 up
wire [7:0] buttons_b = { 1'b1, start2, start1, 1'b1, p2_down, p2_right, p2_left, p2_up };
// register the inputs: keeps USB/keyboard/DIP logic out of the CPU read path (timing)
reg [7:0] buttons_a_r, buttons_b_r, dip_a_r;
always @(posedge clk_pixel) begin
  buttons_a_r <= buttons_a;
  buttons_b_r <= buttons_b;
  dip_a_r     <= dip_a;
end

// dip switches and buttons
wire [7:0] dout_ports =  
    (addr[11:0] == 12'h000)?buttons_a_r:
    (addr[11:0] == 12'h040)?buttons_b_r:
    (addr[11:0] == 12'h080)?dip_a_r:       // DIP switches (OSD)
    8'hff;
    
wire [7:0] cpu_din = 
    (!m1_n && !iorq_n)?irq_vector:
    (addr[14:12] == 3'h0)?dout_rom_6e:  // roms from 0x1000 ...
    (addr[14:12] == 3'h1)?dout_rom_6f:
    (addr[14:12] == 3'h2)?dout_rom_6h:
    (addr[14:12] == 3'h3)?dout_rom_6j:  // ... to 0x3fff
    (addr[14:12] == 3'h4)?dout_ram:     // ram from 0x4000 to 0x4fff
    (addr[14:12] == 3'h5)?dout_ports:   // ports at 0x5xxx
    8'hff;

/* -------------------- audio -------------------- */

// 32 * 4bit registers
reg [3:0] audio_regs [31:0];

always @(posedge clk_pixel) begin
    if (!sys_resetn) begin   
        // set all three volume registers to 0 to start silent
        audio_regs[5'h15 + 0 * 5] <= 4'd0;
        audio_regs[5'h15 + 1 * 5] <= 4'd0;
        audio_regs[5'h15 + 2 * 5] <= 4'd0;
    end else begin
        // CPU writes one of the 32 4-bit audio registers
        if(mem_en && (wr_n == 1'b0) && (mreq_n == 1'b0) && (addr[14:5] == 10'b101_0000_010))
            audio_regs[addr[4:0]] <= cpu_dout[3:0];
    end
end

// https://www.walkofmind.com/programming/pie/wsg3.htm

// extract audio register values for the current channel
wire [4:0] ch_offset = audio_ch * 5'd5;
wire [3:0] wave   = audio_regs[5'h05 + ch_offset];
wire [3:0] volume = audio_regs[5'h15 + ch_offset];
wire [19:0] freq  = {
    audio_regs[5'h14 + ch_offset],
    audio_regs[5'h13 + ch_offset],
    audio_regs[5'h12 + ch_offset],
    audio_regs[5'h11 + ch_offset],
    (audio_ch == 2'd0)?audio_regs[5'h10]:4'h0 };

// each of the two wave proms contains 8 wave forms with 32 samples each

// the wave table is addressed from 5 bits of the sample counters of the
// three channels and with 3 bits to select one of the eight waves
wire [7:0] wave_addr = { wave[2:0], audio_ch_cnt[audio_ch][17:13] };

// select the wave signal one of the two proms, mke it signed and scale by volume
wire [7:0] dout_wave = volume * ((wave[3]?dout_wave_b:dout_wave_a)-4'd7);

reg audio_rd;

wire [3:0] dout_wave_a;
rom_ram #(.AW(8), .DW(4), .BASE(16'h6120)) prom_82s126_1m_inst (
    .clk(clk_pixel), .ce(audio_rd), .ad(wave_addr), .dout(dout_wave_a),
    .dn_wr(dn_wr), .dn_addr(dn_addr_r), .dn_data(dn_data_r)
);

wire [3:0] dout_wave_b;
rom_ram #(.AW(8), .DW(4), .BASE(16'h6220)) prom_82s126_3m_inst (
    .clk(clk_pixel), .ce(audio_rd), .ad(wave_addr), .dout(dout_wave_b),
    .dn_wr(dn_wr), .dn_addr(dn_addr_r), .dn_data(dn_data_r)
);

reg [9:0] audio_cnt;  // counter to divide system clock down to audio clock
reg [1:0] audio_ch;   // audio channel counter 0, 1 &2

reg [19:0] audio_ch_cnt [2:0];  // 20 bit frequency counter for each channel
reg [9:0] audio_sum;            // register to add the three channels

always @(posedge clk_pixel) begin
    if (!sys_resetn) begin       
        audio_cnt <= 10'd0;
        audio_ch <= 2'd0;
        audio_sum <= 10'd0;
        audio_rd <= 1'b0;
    end else begin
        // audio runs at 24khz and the three channels are processed seperately,
        // so the base audio handling runs at 72kHz

        // trigger rom read half a cycle earlier
        audio_rd <= 1'b0;
        if(audio_cnt == `PIXEL_CLOCK/72000/2)
            audio_rd <= 1'b1;

        if(audio_cnt < `PIXEL_CLOCK/72000)
            audio_cnt <= audio_cnt + 10'd1;
        else begin         
            // 72kHz ...
            audio_cnt <= 10'd0;

            // run a seperate sample counter for each audio channel
            audio_ch_cnt[audio_ch] <= audio_ch_cnt[audio_ch] + freq;           

            // cycle at 24khz through all three channels
            if(audio_ch < 2'd2) begin
                audio_ch <= audio_ch + 2'd1;
    
                audio_sum <= audio_sum + { {2{dout_wave[7]}}, dout_wave };           
            end else begin              
                audio_ch <= 2'd0;
               
                audio_out_register <= audio_sum;
                audio_sum <= { {2{dout_wave[7]}}, dout_wave };
            end
        end
    end
end

/* -------------------- interrupt handling -------------------- */
wire vbi;
reg int_n, int_en;
wire mreq_n, iorq_n, m1_n;
reg [7:0] irq_vector;

always @(posedge clk_pixel) begin
    if (!sys_resetn) begin
        irq_vector <= 0;
        int_n <= 1'b1;
        int_en <= 0;
    end else begin
        if(mem_en) begin

            // CPU writes
            if((wr_n == 1'b0)) begin
                // cpu writes interrupt vector using OUT
                if((iorq_n == 1'b0) && (m1_n == 1'b1))
                    irq_vector <= cpu_dout; 

                // cpu writes interrupt enable
                if((mreq_n == 1'b0) && (addr[14:0] == 15'h5000))
                    int_en <= cpu_dout[0];
            end

            // interrupt acknowledge
            if(!m1_n && !iorq_n)
                int_n <= 1'b1;
        end

        // latch VBI
        if(vbi)
            int_n <= 1'b0;
    end
end

/* -------------------- Z80 CPU -------------------- */
T80sed t80sed (
    .CLK_n(clk_pixel),   
    .RESET_n(sys_resetn),
	.CLKEN(cpu_en),

	.WAIT_n(1'b1),
	.INT_n(int_n || !int_en),
	.NMI_n(1'b1),
	.BUSRQ_n(1'b1),

	.M1_n(m1_n),
	.MREQ_n(mreq_n),
	.IORQ_n(iorq_n),
	.RD_n(rd_n),
	.WR_n(wr_n),
	.A(addr),
	.DI(cpu_din),
	.DO(cpu_dout)
);

wire resetPixel;

AsyncMetaRst u_AyncMetaRst_hdmi (
  .clk(clk_pixel), 
  .rstIn(~(resetn & pll_lock & loaded & ~loading)), 
  .rstOut(resetPixel)
);

Reset_Sync u_Reset_Sync (
  .resetn(sys_resetn),
  .ext_reset(resetPixel),
  .clk(clk_pixel)
);

wire resetPixelH;
AsyncMetaRst u_AyncMetaRst_hdmi_only (
  .clk(clk_pixel),
  .rstIn(~(resetn & pll_lock)),
  .rstOut(resetPixelH)
);
Reset_Sync u_Reset_Sync_hdmi (
  .resetn(hdmi_resetn),
  .ext_reset(resetPixelH),
  .clk(clk_pixel)
);

/* -------------------- pacman video (incl. RAM) -------------------- */
wire [7:0] dout_ram;
video #(.VIDEO_WIDE(`VIDEO_WIDE)) video_inst (
	.clk(clk_pixel),
	.resetn(sys_resetn),

    // Z80 CPU interface to video memory
    .mem_en(mem_en && !mreq_n && addr[14:12] == 3'h4 ),          // 4k vram at 0x4xxx
    .mem_spr_en(mem_en && !mreq_n && (addr[14:4] == 11'h506)),   // 16 bytes spriteram at 0x506x
    .mem_addr(addr[11:0]),
    .mem_din(cpu_dout),
    .mem_dout(dout_ram),
    .mem_wr_n(wr_n),

    .vbi(vbi),

    // output rgb data
    .r(rgb_g[23:16]),
    .g(rgb_g[15:8]),
    .b(rgb_g[7:0]),

    // input video counters
    .x(cx),
    .y(cy),

    // ROM download (tile/sprite graphics and colour PROMs)
    .dn_wr(dn_wr), .dn_addr(dn_addr_r), .dn_data(dn_data_r)
);

endmodule

// timing generator
module timing (
    input clk,
    input reset_n,
    output reg cpu_en,
    output reg mem_en
);
    reg [31:0] clk_cnt = 0;
    wire [31:0] base = `PIXEL_CLOCK / 3000000;

    always @(posedge clk or negedge reset_n) begin
        if (~reset_n) begin
            clk_cnt <= 16'b0;
            cpu_en <= 1'b0;
            mem_en <= 1'b0;
        end else begin
            cpu_en <= 1'b0;
            mem_en <= 1'b0;
           
            if(clk_cnt == base/2)
                mem_en <= 1'b1;

            if(clk_cnt < base)
                clk_cnt <= clk_cnt + 1;
            else begin 
                clk_cnt <= 16'b0;
                cpu_en <= 1'b1;
            end
        end
    end
endmodule

module AsyncMetaRst (input clk, input rstIn, output rstOut);

reg a = 1'b1, b = 1'b0;

always @(posedge clk)
begin
   if (rstIn)
   begin
      a <= 1'b0;
      b <= 1'b0;
   end
   else   
   begin
      b <= a;
      a <= 1'b1;
   end   
end

assign rstOut = b;

endmodule

module Reset_Sync (
 input clk,
 input ext_reset,
 output resetn
);

 reg [15:0] reset_cnt = 0;
 
 always @(posedge clk or negedge ext_reset) begin
     if (~ext_reset)
         reset_cnt <= 16'b0;
     else
         reset_cnt <= reset_cnt + !resetn;
 end
 
 assign resetn = &reset_cnt;

endmodule
