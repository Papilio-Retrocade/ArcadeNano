// gal_fb.sv - SDRAM frame buffer for the Galaga port (Papilio Retrocade)
//
// Display image (DW x DH, 8 bit RGB332) lives in the 16 bit SDRAM, linear:
//   byte address a = dy*DW + dx, word address a>>1, byte lane a[0]
// Core side (clk_core): single byte writes through an async FIFO.
// Scan-out side (clk_pix): one source row is fetched into a line buffer per
// two output lines (2x vertical scaling), ping-pong between two halves.
//
// SDRAM: W9825G6KH (4 banks x 8192 rows x 512 cols x 16 bit), CL2, burst 1,
// every access is ACTIVATE / READ|WRITE with auto-precharge (6 clocks).
// Part of the Papilio ArcadeNano project, GPL-3.0.

module gal_fb (
  input             clk_sdram,        // ~87 MHz
  input             clk_core,         // core clock, write side
  input             clk_pix,          // pixel clock, read side
  input             reset,            // asynchronous, active high

  // write port, clk_core domain
  input             wr_en,
  input      [15:0] wr_addr,
  input      [7:0]  wr_data,
  output            wr_full,

  // line fetch request, clk_pix domain (toggle handshake, params held stable)
  input             req_toggle,
  input      [15:0] req_base,         // first word address of the row
  input      [8:0]  req_words,        // number of words to fetch
  input             req_half,         // line buffer half

  // line buffer read port, clk_pix domain (1 clock latency)
  input      [8:0]  lb_raddr,         // {half, word[7:0]}
  output reg [15:0] lb_q,

  // SDRAM pins
  output            sd_clk,
  output            sd_cs_n,
  output            sd_ras_n,
  output            sd_cas_n,
  output            sd_we_n,
  output reg [12:0] sd_addr,
  output reg [1:0]  sd_ba,
  output reg [1:0]  sd_dqm,
  inout      [15:0] sd_dq
);

assign sd_clk = clk_sdram;

// ------------------------------------------------------------------
// asynchronous write FIFO: 256 x 24 (addr16, data8)
// ------------------------------------------------------------------
reg [23:0] fifo_mem [0:255];
reg [8:0]  wptr, wptr_g;               // clk_core
reg [8:0]  rptr, rptr_g;               // clk_sdram
reg [8:0]  rptr_g_s1, rptr_g_s2;       // rptr gray in clk_core
reg [8:0]  wptr_g_s1, wptr_g_s2;       // wptr gray in clk_sdram

function [8:0] bin2gray(input [8:0] b); bin2gray = b ^ (b >> 1); endfunction

wire [8:0] rptr_bin_in_core;           // gray -> bin (clk_core side)
assign rptr_bin_in_core[8] = rptr_g_s2[8];
genvar gi;
generate for (gi = 7; gi >= 0; gi = gi - 1) begin : g2b_r
  assign rptr_bin_in_core[gi] = rptr_bin_in_core[gi+1] ^ rptr_g_s2[gi];
end endgenerate
wire [8:0] wptr_bin_in_sdram;
assign wptr_bin_in_sdram[8] = wptr_g_s2[8];
generate for (gi = 7; gi >= 0; gi = gi - 1) begin : g2b_w
  assign wptr_bin_in_sdram[gi] = wptr_bin_in_sdram[gi+1] ^ wptr_g_s2[gi];
end endgenerate

assign wr_full = ((wptr - rptr_bin_in_core) >= 9'd250);

always @(posedge clk_core or posedge reset) begin
  if (reset) begin
    wptr <= 9'd0; wptr_g <= 9'd0; rptr_g_s1 <= 9'd0; rptr_g_s2 <= 9'd0;
  end else begin
    rptr_g_s1 <= rptr_g; rptr_g_s2 <= rptr_g_s1;
    if (wr_en && !wr_full) begin
      wptr <= wptr + 9'd1;
      wptr_g <= bin2gray(wptr + 9'd1);
    end
  end
end
always @(posedge clk_core)
  if (wr_en && !wr_full) fifo_mem[wptr[7:0]] <= { wr_addr, wr_data };

reg [23:0] fifo_q;
always @(posedge clk_sdram) fifo_q <= fifo_mem[rptr[7:0]];
wire fifo_empty = (rptr == wptr_bin_in_sdram);

// ------------------------------------------------------------------
// line buffer: 512 x 16, write clk_sdram, read clk_pix
// ------------------------------------------------------------------
reg [15:0] lb_mem [0:511];
reg        lb_we;
reg [8:0]  lb_waddr;
reg [15:0] lb_wdata;
always @(posedge clk_sdram) if (lb_we) lb_mem[lb_waddr] <= lb_wdata;
always @(posedge clk_pix)   lb_q <= lb_mem[lb_raddr];

// ------------------------------------------------------------------
// request synchroniser
// ------------------------------------------------------------------
reg req_s1, req_s2, req_s3;
always @(posedge clk_sdram) begin req_s1 <= req_toggle; req_s2 <= req_s1; req_s3 <= req_s2; end
wire req_new = (req_s2 != req_s3);

reg        fetch_pending;
reg [15:0] f_base;
reg [8:0]  f_words;
reg        f_half;

// ------------------------------------------------------------------
// SDRAM state machine
// ------------------------------------------------------------------
localparam CMD_NOP = 4'b0111, CMD_ACT = 4'b0011, CMD_RD = 4'b0101, CMD_WR = 4'b0100,
           CMD_PRE = 4'b0010, CMD_REF = 4'b0001, CMD_MRS = 4'b0000;

reg [3:0] cmd;
assign { sd_cs_n, sd_ras_n, sd_cas_n, sd_we_n } = cmd;

reg [15:0] dq_out;
reg        dq_oe;
assign sd_dq = dq_oe ? dq_out : 16'hzzzz;

// read data sampling: the SDRAM data is captured on the NEGATIVE edge of clk_sdram, half a clock before the
// positive edge it is nominally used at (found on hardware with a word-varying test pattern; sampling at the
// positive edge corrupts neighbouring words of a burst).
reg [15:0] dq_n;
always @(negedge clk_sdram) dq_n <= sd_dq;

localparam S_INIT = 0, S_IDLE = 1, S_WR = 2, S_RD = 3, S_REF = 4, S_INIT2 = 5;
reg [2:0]  state;
reg [3:0]  step;
reg [15:0] initcnt;
reg [4:0]  initstep;
reg [9:0]  refcnt;
reg        refresh_due;
reg [8:0]  fcnt;
wire [14:0] cur_wa = f_base[14:0] + {6'd0, fcnt};
localparam [3:0] RD_CAP = 4'd6;   // step at which read data is captured = last step of the loop (tune on hardware)

always @(posedge clk_sdram or posedge reset) begin
  if (reset) begin
    state <= S_INIT; initcnt <= 16'd0; initstep <= 5'd0; cmd <= CMD_NOP;
    rptr <= 9'd0; rptr_g <= 9'd0; wptr_g_s1 <= 9'd0; wptr_g_s2 <= 9'd0;
    dq_oe <= 1'b0; lb_we <= 1'b0; fetch_pending <= 1'b0; refcnt <= 10'd0; refresh_due <= 1'b0;
    sd_dqm <= 2'b11; sd_addr <= 13'd0; sd_ba <= 2'd0; step <= 4'd0; fcnt <= 9'd0;
  end else begin
    wptr_g_s1 <= wptr_g; wptr_g_s2 <= wptr_g_s1;
    cmd <= CMD_NOP;
    lb_we <= 1'b0;
    dq_oe <= 1'b0;
    if (req_new) begin
      fetch_pending <= 1'b1; f_base <= req_base; f_words <= req_words; f_half <= req_half;
    end

    // refresh timer: one auto refresh every ~7 us (8192 rows / 64 ms)
    if (refcnt >= 10'd600) begin refcnt <= 10'd0; refresh_due <= 1'b1; end
    else refcnt <= refcnt + 10'd1;

    case (state)
      // ---- power-up: 200 us wait, precharge all, 2 refresh, load mode ----
      S_INIT: begin
        sd_dqm <= 2'b11;
        initcnt <= initcnt + 16'd1;
        if (initcnt == 16'd17400) begin       // ~200 us at 87 MHz
          cmd <= CMD_PRE; sd_addr <= 13'b0010000000000; initstep <= 5'd0; state <= S_INIT2;
        end
      end
      S_INIT2: begin
        initstep <= initstep + 5'd1;
        case (initstep)
          5'd3: begin cmd <= CMD_REF; end
          5'd10: begin cmd <= CMD_REF; end
          5'd17: begin cmd <= CMD_MRS; sd_ba <= 2'b00; sd_addr <= 13'b000_1_00_010_0_011; end  // CL2, read burst 8, single write
          5'd21: begin state <= S_IDLE; refresh_due <= 1'b0; sd_dqm <= 2'b00; end
          default: ;
        endcase
      end

      S_IDLE: begin
        step <= 4'd0;
        if (refresh_due) begin
          state <= S_REF; refresh_due <= 1'b0;
          cmd <= CMD_PRE; sd_addr <= 13'b0010000000000;     // precharge all (safe)
        end else if (fetch_pending) begin
          fetch_pending <= 1'b0; fcnt <= 9'd0; state <= S_RD;
        end else if (!fifo_empty) begin
          state <= S_WR;
        end
      end

      // ---- single byte write (6 clocks) ----
      S_WR: begin
        step <= step + 4'd1;
        case (step)
          4'd0: begin  // ACTIVE
            cmd <= CMD_ACT;
            sd_ba <= fifo_q[23:22];                     // wa[14:13]
            sd_addr <= { 9'd0, fifo_q[21:18] };       // row = wa[12:9]
          end
          4'd2: begin  // WRITE with auto precharge
            cmd <= CMD_WR;
            sd_addr <= { 2'b00, 1'b1, 1'b0, fifo_q[17:9] };   // A10=1 (auto precharge), column = wa[8:0]
            dq_out <= { fifo_q[7:0], fifo_q[7:0] };
            dq_oe  <= 1'b1;
            sd_dqm <= fifo_q[8] ? 2'b01 : 2'b10;                // lane 0 -> low byte (dqm[0] low enables)
          end
          4'd3: begin dq_oe <= 1'b0; sd_dqm <= 2'b00; end
          4'd7: begin rptr <= rptr + 9'd1; rptr_g <= bin2gray(rptr + 9'd1); state <= S_IDLE; end
          default: ;
        endcase
      end

      // ---- row fetch: bursts of 8 words (aligned), 14 clocks per burst ----
      S_RD: begin
        step <= (step == 4'd13) ? 4'd0 : step + 4'd1;
        case (step)
          4'd0: begin
            cmd <= CMD_ACT;
            sd_ba <= cur_wa[14:13];
            sd_addr <= { 9'd0, cur_wa[12:9] };
            sd_dqm <= 2'b00;
          end
          4'd2: begin
            cmd <= CMD_RD;
            sd_addr <= { 2'b00, 1'b1, 1'b0, cur_wa[8:0] };   // auto precharge, burst start (8 word aligned)
          end
          default: ;
        endcase
        if (step >= 4'd6 && step <= 4'd13) begin
          lb_wdata <= dq_n;
          lb_waddr <= { f_half, fcnt[7:0] };
          lb_we <= 1'b1;
          fcnt <= fcnt + 9'd1;
          if (step == 4'd13 && fcnt + 9'd1 >= f_words) state <= S_IDLE;
        end
      end

      S_REF: begin
        step <= step + 4'd1;
        case (step)
          4'd2: cmd <= CMD_REF;
          4'd9: state <= S_IDLE;
          default: ;
        endcase
      end
      default: state <= S_IDLE;
    endcase
  end
end

endmodule
