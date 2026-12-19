/*
    sysctrl_scramble.v

    FPGA-Companion system control target for the Scramble wrapper.
    Protocol and structure follow NanoApple2/MiSTeryNano src/misc/sysctrl.v (GPL-3.0),
    reduced to what an arcade game needs: status, set-value (OSD variables),
    interrupt control and the menu XML ("CMD 8").

    OSD variable ids (see scramble.xml):
      R reset   C coinage   L lives   J cabinet   B Amidar bonus   T Super Cobra continues
      O rotate (0 off, 1 clockwise)   P test pattern   K scanlines
*/

module sysctrl_scramble (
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
  output reg [2:0]  opt_coin,     // coinage, semantic code (the core maps it per game)
  output reg [1:0]  opt_lives,    // 0 = 3, 1 = 4, 2 = 5, 3 = 255 (cheat)
  output reg        opt_cab,      // 0 upright, 1 cocktail
  output reg        opt_bonus,    // Amidar bonus life
  output reg        opt_cont,     // Super Cobra continues
  output reg        rotate,
  output reg        pattern,
  output reg [1:0]  scanl
);

reg [3:0] state;
reg [7:0] command;
reg [7:0] id;

reg coldboot = 1'b1;
reg sys_int  = 1'b1;
assign int_out_n = (int_in != 8'h00 || sys_int) ? 1'b0 : 1'b1;

// DIP options: the core turns these generic codes into the bit layout of the loaded game

// menu XML (gzip) generated from scramble.xml by scripts/make_xml_hex.py
reg [11:0] menu_rom_addr;
reg [7:0]  menu_rom_data;
reg [7:0] menu_xml[2048];
initial $readmemh("scramble_xml.hex", menu_xml);
always @(posedge clk) menu_rom_data <= menu_xml[menu_rom_addr];

always @(posedge clk) begin
  if (reset) begin
    state <= 4'd0;
    int_ack <= 8'h00;
    coldboot <= 1'b1;
    sys_int <= 1'b1;
    system_reset <= 2'b00;      // runs from power-up; the OSD Reset button pulses R
    opt_coin <= 3'd0; opt_lives <= 2'd0; opt_cab <= 1'b0; opt_bonus <= 1'b0; opt_cont <= 1'b1;
    rotate <= 1'b1; pattern <= 1'b0; scanl <= 2'd0;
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

        // CMD 3: button state, none
        if (command == 8'd3) data_out <= 8'h00;

        // CMD 4: OSD variable. 2nd byte = id, 3rd byte = value
        if (command == 8'd4) begin
          if (state == 4'd0) id <= data_in;
          if (state == 4'd1) begin
            if (id == "R") system_reset <= data_in[1:0];
            if (id == "C") opt_coin  <= data_in[2:0];
            if (id == "J") opt_cab   <= data_in[0];
            if (id == "L") opt_lives <= data_in[1:0];
            if (id == "B") opt_bonus <= data_in[0];
            if (id == "T") opt_cont  <= data_in[0];
            if (id == "O") rotate    <= data_in[0];
            if (id == "P") pattern   <= data_in[0];
            if (id == "K") scanl     <= data_in[1:0];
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
