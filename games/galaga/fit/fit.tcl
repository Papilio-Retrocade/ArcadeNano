set_device GW2A-LV18PG256C8/I7 -name GW2A-18C
add_file dpram.vhd
foreach f {sp_palette mb88 sound_seq sound_samples sound_lpf rgb galaga_video bg_palette sound_machine stars_machine stars gen_video gen_ram} { add_file ../upstream/rtl/$f.vhd }
foreach f {T80se T80_Reg T80_Pack T80_MCode T80_ALU T80} { add_file ../upstream/rtl/cpu/$f.vhd }
add_file galaga_patched.vhd
add_file fit_top.v
set_option -synthesis_tool gowinsynthesis
set_option -output_base_name fit
set_option -verilog_std sysv2017
set_option -vhdl_std vhd2008
set_option -top_module fit_top
run syn
