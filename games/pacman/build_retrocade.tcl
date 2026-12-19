# gw_sh build for Pac-Man on the Papilio Retrocade
# usage (from this directory):  gw_sh build_retrocade.tcl
set_device GW2A-LV18PG256C8/I7 -name GW2A-18C

add_file src/top.sv
add_file src/video.v
add_file src/ram.v
add_file src/gowin_clkdiv.v
add_file src/pll/pll_240m_20k.v
add_file src/pll/pll_174m_20k.v
foreach f {audio_clock_regeneration_packet.sv audio_info_frame.sv audio_sample_packet.sv auxiliary_video_information_info_frame.sv hdmi.sv packet_assembler.sv packet_picker.sv serializer.sv source_product_description_info_frame.sv tmds_channel.sv} {
  add_file src/hdmi/$f
}
foreach f {T80.vhd T80_ALU.vhd T80_MCode.vhd T80_Pack.vhd T80_Reg.vhd T80sed.vhd} {
  add_file src/T80/$f
}
foreach f {pacman_5e pacman_5f pacman_6e pacman_6f pacman_6h pacman_6j 82s123_7f 82s126_1m 82s126_3m 82s126_4a} {
  add_file src/roms/$f.v
}
add_file src/misc/mcu_spi.v
add_file src/misc/hid.v
add_file src/misc/osd_u8g2.v
add_file src/misc/sysctrl_arcade.v
add_file src/pacman.cst
add_file src/pacman.sdc

set_option -synthesis_tool gowinsynthesis
set_option -output_base_name pacman_retrocade
set_option -verilog_std sysv2017
set_option -vhdl_std vhd2008
set_option -top_module top
set_option -use_mspi_as_gpio 1
set_option -use_sspi_as_gpio 1
set_option -use_done_as_gpio 0
set_option -use_ready_as_gpio 0
set_option -use_jtag_as_gpio 0
set_option -rw_check_on_ram 0
set_option -user_code 00000001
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
