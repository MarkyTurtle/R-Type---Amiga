# R-Type – Amiga

[![Build](https://github.com/MarkyTurtle/R-Type---Amiga/actions/workflows/build.yml/badge.svg)](https://github.com/MarkyTurtle/R-Type---Amiga/actions/workflows/build.yml)

Reverse-engineering and annotated disassembly of the Amiga **R-Type** (Electric Dreams, 1989; Amiga version by Factor 5, produced by Rainbow Arts). The aim is to learn how the game was put together.

![title](original/docs/title.png)

| Folder | Contents |
|---|---|
| [`original/`](original/) | Byte-identical, annotated disassembly of the original disk, the extraction tools and documentation |
| [`enhanced/`](enhanced/README.md) | The game on an ordinary AmigaDOS (OFS) disk, bootable on Kickstart 1.3: files read with the 4489_byteloader, ZX0-packed, cached in spare memory, high scores saved to a block of their own. A title menu with cheats (infinite lives, invincibility, start stage, full weapons, stage skip, sound test) and options. A faster display: a corkscrew scroller that draws only what changes, and 50 Hz (an in-between picture between the game's 25 Hz frames, with run-ahead and a third buffer: a new picture in 98-100% of PAL frames; the enemy bullets as hardware sprites; cheaper game logic - collisions, enemy bullets, object draws - and the objects' blank rows left out of their blits). Arcade-style options: the Bits stop enemy bullets, and balanced collisions with the scenery for the ship, the red laser and the Force. Runs on the A500 and the A1200. Next: smaller logic savings, the raster disk on the machines; future work: memory optimisations, CD32 pad, a blitter queue |

Documentation is in [`original/docs/`](original/docs/README.md):

- [DISK_FORMAT.md](original/docs/DISK_FORMAT.md) – disk, track formats, boot process, loaders
- [GAME.md](original/docs/GAME.md) – how the program is organised
- [DATA_FORMATS.md](original/docs/DATA_FORMATS.md) – levels, checkpoints, waves, scrolling, objects
- [GRAPHICS.md](original/docs/GRAPHICS.md) – screen layout, tiles, map, BOBs, sprites
- [MUSIC.md](original/docs/MUSIC.md) – TFMX title music and the in-game sequencer
- [OBJECTS.md](original/docs/OBJECTS.md) – every enemy and object, with pictures

The same findings are added as comments in the source files. What's left is listed in [TODO.md](original/docs/TODO.md).

## Graphics

![R-9 tilt frames](original/gfx/sprites_ship.png)

![Stage 1 map](original/gfx/level1_map.png)

Stage 1's full map and the R-9's tilt frames, rendered straight from the disk data. See [`original/gfx/`](original/gfx/) for all eight levels, their tile sets and enemies.

## Progress

- [x] IPF decoded, all files extracted with checksums verified
- [x] Bootblock – [`original/src/bootblock.s`](original/src/bootblock.s)
- [x] Stage-2 loader / credits – [`original/src/stage2.s`](original/src/stage2.s)
- [x] Game program – [`original/src/game.s`](original/src/game.s): byte-identical, every label named, every routine commented
- [x] Level code – [`original/src/levels/`](original/src/levels/) (8 levels): every enemy and boss named after the arcade's and commented line by line
- [x] Shared title file and jingle player – [`original/src/shared.s`](original/src/shared.s); the TFMX title-music replay – [`original/src/tfmx.s`](original/src/tfmx.s)
- [x] Documented: disk, code structure, data, graphics and music formats; object gallery ([OBJECTS.md](original/docs/OBJECTS.md))
- [x] Graphics extracted to PNG ([`original/gfx/`](original/gfx/)), sound effects and instrument samples to WAV ([`original/sfx/`](original/sfx/), [`original/music/`](original/music/))
- [x] All the music rendered by running the game's own player code in a 68000 emulator ([`original/music/songs/`](original/music/songs/README.md))
- [x] Disk rebuild: an extended ADF built from the sources, booted in WinUAE and level 1 played
- [x] Level B (the tiles, map, music and graphics) as sources: labelled blocks that level A points into by label, so both can be assembled anywhere
- [x] Enhanced version: AmigaDOS disk, file cache, title menu and cheats, A1200 support; every level checked frame by frame against the original in an emulator, and played through in WinUAE
- [x] Enhanced display: the corkscrew scroller, clipped BOBs and 50 Hz with run-ahead; the screen checked against the original's drawing code in an emulator, and played through on an A500 and an A1200
- [x] Enhanced options (Dec 2026): the enemy bullets as hardware sprites, the Bits stopping enemy bullets and balanced scenery collisions as in the arcade; level 5's boss loop fixed
- [x] Cheaper logic and blits (Dec 2026): the enemy bullets, the Force and ship collisions and the object draws faster, checked against the original routines frame by frame (`logic_check.py`), and the objects' blank rows left out of their blits (3.8-20.5% less blitting by stage); stage 3, the busiest, from 22 to 3 game frames in 990 without an in-between picture
- [x] The music players: every level's player as source, byte for byte, with the shared player's names and comments (Dec 2026); the title tune checked in an independent TFMX player
- [ ] Still open: smaller logic savings (the map scan, the other per-object tests); future work: the memory optimisations, CD32 pad support, a blitter queue – see [TODO.md](original/docs/TODO.md)

## Game data

All files extracted from the disk are in [`original/files/`](original/files/) (see `manifest.json` for load addresses, tracks and SHA-1s). To regenerate them from a disk image and check the sources:

```sh
python3 -I original/tools/extract.py path/to/R-Type.ipf original/files/
python3 -I original/tools/verify.py      # needs vasmm68k_mot

# rebuild a bootable disk image (WinUAE extended ADF) from the sources
VASM=vasmm68k_mot python3 -I original/tools/build_disk.py --from-source R-Type.adf
```

The same is done on every push by a GitHub Action (`.github/workflows/build.yml`): it builds vasm, checks that all the sources assemble byte-identical (and that each level's A and B still assemble together, `check_levelab.py`), builds `R-Type.adf` from the sources, builds the enhanced disk and runs its tests in a 68000 emulator, and attaches both disks to the run as artifacts (*Actions* → the run → *Artifacts*).
