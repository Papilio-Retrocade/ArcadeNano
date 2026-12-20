// rom_ram.v - read-only (to the game) memory that the ROM loader fills at run time.
// Replaces the bin2v generated pROM modules. Same read timing as the pROM it
// replaces (synchronous read, 1 cycle). BASE is the offset of this ROM inside
// the 25,376 byte pacman.rom image. All on clk_pixel, so no clock crossing.
module rom_ram #(parameter AW = 12, parameter DW = 8, parameter [15:0] BASE = 16'h0000) (
  input                clk,
  input                ce,
  input      [AW-1:0]  ad,
  output reg [DW-1:0]  dout,
  input                dn_wr,
  input      [15:0]    dn_addr,
  input      [7:0]     dn_data
);
reg [DW-1:0] mem [0:(1<<AW)-1];
wire [15:0] off = dn_addr - BASE;
wire hit = dn_wr && dn_addr >= BASE && off < (16'd1 << AW);
always @(posedge clk) begin
  if (hit) mem[off[AW-1:0]] <= dn_data[DW-1:0];
  if (ce)  dout <= mem[ad];
end
endmodule
