/*
    sysctrl_centipede.v

    FPGA-Companion system control target for the Centipede wrapper.
    Protocol and structure follow NanoApple2/MiSTeryNano src/misc/sysctrl.v (GPL-3.0),
    reduced to what an arcade game needs: status, set-value (OSD variables),
    interrupt control and the menu XML ("CMD 8").

    OSD variable ids (see centipede.xml):
      R reset   L lives   B bonus   D difficulty   C coinage   G language   T game time   S trackball speed
      O rotate (0 off, 1 counter-clockwise)   P test pattern
*/

module sysctrl_centipede (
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
  output [7:0]      dip_sw1,
  output [7:0]      dip_sw2,
  output reg [2:0]  tb_speed,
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

// Centipede DIP switches, bit layout from the MiSTer MRA (defaults 1F,1F,04)
reg [1:0] r_lang, r_lives, r_bonus, r_coin;
reg       r_diff, r_min;
reg [2:0] r_time, r_bcoin;
// Centipede DIPs from the MRA: sw1 = lang 1:0, lives 3:2, bonus 5:4, difficulty 6, credit min 7;
// sw2 = coinage 1:0, game time 4:2, bonus coins 7:5 (defaults 54, 02)
assign dip_sw1 = { r_min, r_diff, r_bonus, r_lives, r_lang };
assign dip_sw2 = { r_bcoin, r_time, r_coin };

// menu XML (gzip) generated from centipede.xml by scripts/make_xml_hex.py
reg [11:0] menu_rom_addr;
reg [7:0]  menu_rom_data;
reg [7:0] menu_xml[2048];
initial $readmemh("centipede_xml.hex", menu_xml);
always @(posedge clk) menu_rom_data <= menu_xml[menu_rom_addr];

always @(posedge clk) begin
  if (reset) begin
    state <= 4'd0;
    int_ack <= 8'h00;
    coldboot <= 1'b1;
    sys_int <= 1'b1;
    system_reset <= 2'b00;      // runs from power-up; the OSD Reset button pulses R
    r_lang <= 2'd0; r_lives <= 2'd1; r_bonus <= 2'd1; r_diff <= 1'b1; r_min <= 1'b0; r_coin <= 2'd2; r_time <= 3'd0; r_bcoin <= 3'd0; tb_speed <= 3'd0;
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
            if (id == "L") r_lives <= data_in[1:0];
            if (id == "B") r_bonus <= data_in[1:0];
            if (id == "D") r_diff  <= data_in[0];
            if (id == "C") r_coin  <= data_in[1:0];
            if (id == "G") r_lang  <= data_in[1:0];
            if (id == "T") r_time  <= data_in[2:0];
            if (id == "S") tb_speed <= data_in[2:0];
            if (id == "L") r_lives <= data_in[1:0];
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
