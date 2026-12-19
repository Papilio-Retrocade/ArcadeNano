# gw_sh build for Centipede on the Papilio Retrocade
# usage (from this directory):  gw_sh build_retrocade.tcl
set_device GW2A-LV18PG256C8/I7 -name GW2A-18C

add_file src/top.sv
add_file src/gal_fb.sv
add_file src/gal_video.sv
add_file src/rom_loader.sv
add_file src/gowin_clkdiv.v
add_file src/pll/pll_174m_20k.v
add_file src/pll/pll_12m.v
foreach f {audio_clock_regeneration_packet.sv audio_info_frame.sv audio_sample_packet.sv auxiliary_video_information_info_frame.sv hdmi.sv packet_assembler.sv packet_picker.sv serializer.sv source_product_description_info_frame.sv tmds_channel.sv} {
  add_file src/hdmi/$f
}
add_file src/misc/mcu_spi.v
add_file src/misc/hid.v
add_file src/misc/osd_u8g2.v
add_file src/misc/sysctrl_centipede.v
add_file src/misc/sd_card.v
add_file src/misc/sd_rw.v
add_file src/misc/sdcmd_ctrl.v
# Centipede core (Verilog + T65 VHDL)
foreach f {T65_Pack T65_MCode T65_ALU T65} { add_file src/core/$f.vhd }
foreach f {dpram spram color_ram pf_ram_dp trackball} { add_file src/core/$f.v }
foreach f {synchronizer delay_line latch_delay_line pokey_countdown_timer pokey_poly_4 pokey_poly_5 pokey_poly_17_9 pokey_noise_filter pokey_keyboard_scanner syncreset_enable_divider complete_address_decoder pokey} { add_file src/core/pokey/$f.v }
add_file src/core/centipede.v
add_file src/centipede.cst
add_file src/centipede.sdc

set_option -synthesis_tool gowinsynthesis
set_option -output_base_name centipede_retrocade
set_option -verilog_std sysv2017
set_option -vhdl_std vhd2008
set_option -top_module top
set_option -use_mspi_as_gpio 1
set_option -use_sspi_as_gpio 1
set_option -use_done_as_gpio 0
set_option -use_ready_as_gpio 0
set_option -use_jtag_as_gpio 0
set_option -rw_check_on_ram 0
set_option -user_code 00000006
set_option -bit_security 1
set_option -power_on_reset_monitor 1
set_option -timing_driven 1
set_option -ireg_in_iob 1
set_option -oreg_in_iob 1
set_option -ioreg_in_iob 1
set_option -multi_boot 0
set_option -mspi_jump 0
set_option -correct_hold_violation 1

run all
