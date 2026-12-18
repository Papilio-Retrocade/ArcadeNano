// rom_loader.sv - stream a .rom image from the SD card (Companion mounts it as
// image 0) into the core's ROM download port. Part of ArcadeNano, GPL-3.0.
//
// Each 512 byte sector is received into a local buffer at SD speed, then
// replayed slowly (one byte per 16 clocks) so the toggle handshake into the
// core clock domain always sees stable data.
module rom_loader (
  input             clk,            // same clock as sd_card
  input             reset,

  input             img_mounted,    // pulse (image_mounted[0])
  input      [31:0] img_size,

  output reg [31:0] sd_lba,
  output reg        sd_rd,
  input             sd_busy,
  input             sd_done,
  input             sd_en,          // sector byte strobe
  input      [8:0]  sd_addr,
  input      [7:0]  sd_data,

  output reg        loading,        // holds the core in reset
  output reg        loaded,         // a ROM has been loaded at least once
  output reg        dn_toggle,
  output reg [15:0] dn_addr,
  output reg [7:0]  dn_data
);

reg [7:0] buf_mem [0:511];
always @(posedge clk) if (sd_en && sd_busy) buf_mem[sd_addr] <= sd_data;

reg [2:0]  st;
reg [31:0] nsec;
reg [8:0]  idx;
reg [4:0]  wait_cnt;
reg [7:0]  rd_q;
always @(posedge clk) rd_q <= buf_mem[idx];

localparam IDLE = 0, REQ = 1, WAITBUSY = 2, WAITDONE = 3, PLAY = 4, NEXT = 5;

always @(posedge clk) begin
  if (reset) begin
    st <= IDLE; loading <= 1'b0; loaded <= 1'b0; sd_rd <= 1'b0; sd_lba <= 32'd0; dn_toggle <= 1'b0;
  end else begin
    case (st)
      IDLE: if (img_mounted && img_size != 32'd0) begin
        nsec <= (img_size + 32'd511) >> 9; sd_lba <= 32'd0; loading <= 1'b1; st <= REQ;
      end
      REQ: begin sd_rd <= 1'b1; st <= WAITBUSY; end
      WAITBUSY: if (sd_busy) begin sd_rd <= 1'b0; st <= WAITDONE; end
      WAITDONE: if (sd_done) begin idx <= 9'd0; wait_cnt <= 5'd0; st <= PLAY; end
      PLAY: begin
        wait_cnt <= wait_cnt + 5'd1;
        if (wait_cnt == 5'd2) begin
          dn_data <= rd_q; dn_addr <= {sd_lba[6:0], idx};
        end
        if (wait_cnt == 5'd4) dn_toggle <= ~dn_toggle;
        if (wait_cnt == 5'd19) begin
          wait_cnt <= 5'd0;
          if (idx == 9'd511) st <= NEXT; else idx <= idx + 9'd1;
        end
      end
      NEXT: begin
        sd_lba <= sd_lba + 32'd1;
        if (sd_lba + 32'd1 >= nsec) begin loading <= 1'b0; loaded <= 1'b1; st <= IDLE; end
        else st <= REQ;
      end
      default: st <= IDLE;
    endcase
  end
end

endmodule
