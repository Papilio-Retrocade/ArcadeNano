# Galaga fit check (synthesis only)

Upstream: https://github.com/MiSTer-devel/Arcade-Galaga_MiSTer cloned to `../upstream` (not committed).
`galaga_patched.vhd` = `upstream/rtl/galaga.vhd` with two sed patches (see ../../../docs/PORTING_GALAGA.md);
`dpram.vhd` here replaces the Altera altsyncram version. Run `gw_sh fit.tcl` (synthesis only, no P&R).
