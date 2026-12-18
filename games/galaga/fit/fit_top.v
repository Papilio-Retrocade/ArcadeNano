module fit_top(input clk, input reset, input [15:0] dn_addr, input [7:0] dn_data, input dn_wr,
  input [7:0] pad, input [7:0] dsa, input [7:0] dsb, output [7:0] vid, output hs, output vs, output [15:0] audio);
  wire [2:0] r,g; wire [1:0] b;
  galaga g0(.clock_18(clk), .reset(reset), .video_r(r), .video_g(g), .video_b(b), .video_hs(hs), .video_vs(vs), .audio(audio),
    .service(pad[7]), .self_test(pad[6]), .coin1(pad[0]), .start1(pad[1]), .up1(1'b1), .down1(1'b1), .left1(pad[2]), .right1(pad[3]), .fire1(pad[4]),
    .coin2(1'b1), .start2(pad[5]), .up2(1'b1), .down2(1'b1), .left2(1'b1), .right2(1'b1), .fire2(1'b1),
    .dip_switch_a(dsa), .dip_switch_b(dsb), .dn_addr(dn_addr), .dn_data(dn_data), .dn_wr(dn_wr), .flip_screen(1'b0), .pause(1'b0), .h_offset(4'sd0), .v_offset(4'sd0),
    .hs_address(16'd0), .hs_data_in(8'd0), .hs_write(1'b0));
  assign vid = {r,g[2:1],b[1:0]} ^ {5'd0,g[0],2'b0};
endmodule
