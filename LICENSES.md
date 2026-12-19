# Licences (check each core's file headers before adding it)

| Component | Source | Licence found | Notes |
|---|---|---|---|
| Pac-Man hardware model | MiSTer-devel/Arcade-Pacman_MiSTer `rtl/pacman*.vhd` (MikeJ) | BSD-style: keep notice, also for synthesised form, no endorsement | GitHub shows no repo licence; headers only |
| hiscore.v | same repo | GPL-3.0 (Steremberg/Gregory) | copyleft applies to builds including it |
| T80, sn76489 | same repo `rtl/cpu`, `rtl/sn76489` | to copy from each file's notice | TODO |
| harbaum Pacman-TangNano9k | harbaum/Pacman-TangNano9k | GPL-3.0 | |
| Galaxian hardware model | MiSTer-devel/Arcade-Galaxian_MiSTer `rtl/*.vhd` (Katsumi Degawa, 2004) | "freeware for non-commercial use" (file headers) | Jack decided (Dec 18 2026): the core `.bin` may be released; ROMs never. Original author terms say non-commercial, keep that notice with the release |
| Scramble hardware, also running Amidar, Frogger and Super Cobra (scramble*.vhd, i82c55, YM2149, dpram*) | MiSTer-devel/Arcade-Scramble_MiSTer `rtl/` (MikeJ, fpgaarcade; Katsumi Degawa lineage) | MikeJ files BSD-style; check each file header before release | Same distribution policy as the other cores; T80 and YM2149 notices to be copied |
| Space Invaders hardware (mw8080, invaders*, T8080se/T80, cosmo_stars) | MiSTer-devel/Arcade-SpaceInvaders_MiSTer `rtl/` (Daniel Wallner BSD-style headers, Paul Walsh/fpgaarcade, MiSTer adaptations) | BSD-style headers (keep notices); other parts: check headers before release | Same distribution policy as the other cores; the colour overlay map in the ROM builder comes from the MiSTer MRA |
| Centipede (centipede.v, color_ram, pf_ram_dp, trackball, POKEY, T65) | MiSTer-devel/Arcade-Centipede_MiSTer `rtl/` (Brad Parker 2015; Jim Gregory trackball, GPL-3 header; POKEY by Mark Watson 2013; T65 by Daniel Wallner/MorsiMorsi, BSD-style) | GPL-3 (trackball) and BSD-style headers (keep notices); check other headers before release | Download-only core, same distribution policy as the other cores; no ROMs in the repo; Gowin fix: sync PROM as inferred array |
| Donkey Kong (dkong_*, i8035ip, T48, T80, mister-discrete sound) | MiSTer-devel/Arcade-DonkeyKong_MiSTer `rtl/` (Katsumi Degawa 2003-2004 "freeware for non-commercial use", gaz68 DMA, slingshot, Sorgelig; T80 Daniel Wallner, T48 Arnim Laeuger, BSD-style) | **Non-commercial only**: NOT bundled in official releases or on boards; download-only like the other cores, user supplies own ROM | Wrapper changes: sprite/main RAMs inferred (Gowin), forward-referenced nets declared before use, 12 KB sample ROM subset |
| On-screen menu (osd_u8g2.v) | MiSTeryNano / NanoApple2 / C64Nano `osd_u8g2.v` (Till Harbaum) | GPL-3.0 | Used unchanged in every game build for the OSD overlay; builds that include it are covered by GPL-3.0 for that part |

Rule: no ROMs ship. Cores with non-commercial or educational-only terms (darfpga, Donkey Kong) follow the distribution policy below (Galaxian and Donkey Kong: core release approved by Jack) and kept out of official release assets.

Distribution policy for non-commercial cores (Jack, Dec 18 2026): the Retrocade board ships with no arcade cores and no ROMs preloaded, and is never sold bundled with games. Core `.bin` files are free downloads that the user sends to the board, and the user supplies their own ROMs. This is Jack's reading of "non-commercial", not legal advice; if an author objects, remove the download.
