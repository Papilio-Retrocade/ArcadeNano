# gw_sh build for Donkey Kong on the Papilio Retrocade
# usage (from this directory):  gw_sh build_retrocade.tcl
set_device GW2A-LV18PG256C8/I7 -name GW2A-18C

add_file src/top.sv
add_file src/gal_fb.sv
add_file src/gal_video.sv
add_file src/rom_loader.sv
add_file src/gowin_clkdiv.v
add_file src/pll/pll_174m_20k.v
add_file src/pll/pll_24m.v
foreach f {audio_clock_regeneration_packet.sv audio_info_frame.sv audio_sample_packet.sv auxiliary_video_information_info_frame.sv hdmi.sv packet_assembler.sv packet_picker.sv serializer.sv source_product_description_info_frame.sv tmds_channel.sv} {
  add_file src/hdmi/$f
}
add_file src/misc/mcu_spi.v
add_file src/misc/hid.v
add_file src/misc/osd_u8g2.v
add_file src/misc/sysctrl_dkong.v
add_file src/misc/sd_card.v
add_file src/misc/sd_rw.v
add_file src/misc/sdcmd_ctrl.v
# Donkey Kong core (Verilog + T80 + T48 VHDL)
foreach f {T80_Pack T80_Reg T80_MCode T80_ALU T80 T80pa} { add_file src/core/T80/$f.vhd }
foreach f {t48_pack-p t48_comp_pack-p alu_pack-p cond_branch_pack-p decoder_pack-p dmem_ctrl_pack-p pmem_ctrl_pack-p t48_core_comp_pack-p syn_ram-e timer psw p1 p2 opc_table opc_decoder int dmem_ctrl pmem_ctrl decoder db_bus cond_branch clock_ctrl bus_mux alu t48_core} { add_file src/core/t48/$f.vhd }
add_file src/core/dpram.vhd
foreach f {Log2highacc natural_log LFSR resistive_two_way_mixer astable_555_vco resistor_capacitor_low_pass_filter resistor_capacitor_high_pass_filter rate_of_change_limiter invertor_square_wave_oscilator dk_walk} { add_file src/core/mister-discrete/$f.sv }
foreach f {dkong_dma i8035ip dkong_vram dkong_sound dkong_obj dkong_logic dkong_hv_count dkong_col_pal dkong_bram dkong_adec dkongjr_iir_filter radarscp_stars dkong_top} { add_file src/core/$f.v }
foreach f {dkong_wav_sound dkong_soundboard dkongjr_dac} { add_file src/core/$f.sv }
add_file src/dkong.cst
add_file src/dkong.sdc

set_option -synthesis_tool gowinsynthesis
set_option -output_base_name dkong_retrocade
set_option -verilog_std sysv2017
set_option -vhdl_std vhd2008
set_option -top_module top
set_option -use_mspi_as_gpio 1
set_option -use_sspi_as_gpio 1
set_option -use_done_as_gpio 0
set_option -use_ready_as_gpio 0
set_option -use_jtag_as_gpio 0
set_option -rw_check_on_ram 0
set_option -user_code 00000007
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
