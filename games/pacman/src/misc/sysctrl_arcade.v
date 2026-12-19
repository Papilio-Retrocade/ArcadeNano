/*
    sysctrl_arcade.v

    FPGA-Companion system control target for the arcade wrappers.
    Protocol and structure follow NanoApple2/MiSTeryNano src/misc/sysctrl.v (GPL-3.0),
    reduced to what an arcade game needs: status, set-value (OSD variables),
    interrupt control and the menu XML ("CMD 8").

    OSD variable ids (see pacman.xml):
      R reset (bit0 = hold game in reset)   C coinage   L lives
      B bonus life   D difficulty   G ghost names
*/

module sysctrl_arcade (
  input             clk,
  input             reset,

  input             data_in_strobe,
  input             data_in_start,
  input [7:0]       data_in,
  output reg [7:0]  data_out,

  output            int_out_n,
  input [7:0]       int_in,
  output reg [7:0]  int_ack,

  output reg [1:0]  system_reset,
  output [7:0]      dip_a,
  output reg [1:0]  scanl
);

reg [3:0] state;
reg [7:0] command;
reg [7:0] id;

reg coldboot = 1'b1;
reg sys_int  = 1'b1;
assign int_out_n = (int_in != 8'h00 || sys_int) ? 1'b0 : 1'b1;

// Pac-Man DIP switches (MAME "pacman" IN1 / port 0x5080), default 0xC9
reg [1:0] dip_coin;     // 0 free, 1 = 1C/1C, 2 = 1C/2C, 3 = 2C/1C
reg [1:0] dip_lives;    // 0 = 1, 1 = 2, 2 = 3, 3 = 5
reg [1:0] dip_bonus;    // 0 = 10000, 1 = 15000, 2 = 20000, 3 = none
reg       dip_diff;     // 1 normal, 0 hard
reg       dip_ghost;    // 1 normal, 0 alternate names
assign dip_a = { dip_ghost, dip_diff, dip_bonus, dip_lives, dip_coin };

// menu XML (gzip) generated from pacman.xml by scripts/make_xml_hex.py
reg [11:0] menu_rom_addr;
reg [7:0]  menu_rom_data;
reg [7:0] menu_xml[2048];
initial $readmemh("pacman_xml.hex", menu_xml);
always @(posedge clk) menu_rom_data <= menu_xml[menu_rom_addr];

always @(posedge clk) begin
  if (reset) begin
    state <= 4'd0;
    int_ack <= 8'h00;
    coldboot <= 1'b1;
    sys_int <= 1'b1;
    scanl <= 2'd0;
    system_reset <= 2'b00;      // game runs from power-up; the OSD Reset button pulses R
    dip_coin <= 2'd1; dip_lives <= 2'd2; dip_bonus <= 2'd0; dip_diff <= 1'b1; dip_ghost <= 1'b1;
  end else begin
    int_ack <= 8'h00;
    if (int_ack[0]) sys_int <= 1'b0;

    if (data_in_strobe) begin
      if (data_in_start) begin
        state <= 4'd0;
        command <= data_in;
        menu_rom_addr <= 12'd0;
        data_out <= 8'h00;
      end else begin
        if (state != 4'd15) state <= state + 4'd1;

        // CMD 0: status (pattern that does not appear on an unprogrammed device)
        if (command == 8'd0) begin
          if (state == 4'd0) data_out <= 8'h5c;
          if (state == 4'd1) data_out <= 8'h42;
          if (state == 4'd2) data_out <= 8'h00;    // core id 0: menu comes from the core
        end

        // CMD 1 (LEDs) and CMD 2 (RGB color) are accepted and ignored.
        // CMD 3: button state, none
        if (command == 8'd3) data_out <= 8'h00;

        // CMD 4: OSD variable. 2nd byte = id, 3rd byte = value
        if (command == 8'd4) begin
          if (state == 4'd0) id <= data_in;
          if (state == 4'd1) begin
            if (id == "R") system_reset <= data_in[1:0];
            if (id == "K") scanl <= data_in[1:0];
            if (id == "C") dip_coin  <= data_in[1:0];
            if (id == "L") dip_lives <= data_in[1:0];
            if (id == "B") dip_bonus <= data_in[1:0];
            if (id == "D") dip_diff  <= data_in[0];
            if (id == "G") dip_ghost <= data_in[0];
          end
        end

        // CMD 5: interrupt control
        if (command == 8'd5) begin
          if (state == 4'd0) int_ack <= data_in;
          data_out <= { int_in[7:1], sys_int };
        end

        // CMD 6: system interrupt source (bit0 coldboot)
        if (command == 8'd6) begin
          data_out <= { 7'b0000000, coldboot };
          if (state == 4'd0) coldboot <= 1'b0;
        end

        // CMD 7: serial ports, none
        if (command == 8'd7) data_out <= 8'd0;

        // CMD 8: read menu XML
        if (command == 8'd8) begin
          data_out <= menu_rom_data;
          menu_rom_addr <= menu_rom_addr + 12'd1;
        end
      end
    end
  end
end

endmodule
