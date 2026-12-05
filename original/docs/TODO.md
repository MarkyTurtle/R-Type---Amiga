# R-Type (Amiga) – what's left to do

State on 27 Nov 2026. All 13 sources reassemble byte-identical (`tools/verify.py`). Each item says where to start. Ticked items are done and kept for reference.

## 1. The game program (`src/game.s`)

- [x] **Comments**: every routine in `game.s` has a header or block comment; line comments on the core loop, game states, interrupts, scrolling, objects, collisions, the ship, weapons, missiles and the anti-air laser. (More line comments can always be added inside the longer routines.)
- [x] **Name the remaining labels**: all `L_`/`D_` labels in `game.s` are named (and in every other source, see section 2).
- [x] **Variables in `DATA`**: all named (the missile arrays, Force state bytes, title variables and death/level counters included).
- [x] **First-pass artefacts**: the 16 `dc.l` values the generator had turned into code labels are numbers again (mask offsets, frame sizes, ground-laser moves, the copper list, the high-score table). The copper list is one instruction per line, the high-score table one entry per line.
- [x] **Frame pacing**: the game is locked to 25 Hz (`Flip50Hz` clear); the ship and Bits move at 50 Hz from the VBL. See `GAME.md`.
- [x] **`PalCheck`** (was `TimerCheck`): times one frame with CIA-A timer B against the TOD (vertical sync) counter; an NTSC frame is too short, so the game hangs on NTSC machines when a game starts. Still to confirm in WinUAE with an NTSC configuration.
- [x] **Title / attract sequence**: states renamed to what they show, title letters, text lists, name entry commented; the Amiga team credits documented in `GAME.md`.
- [x] **Force behaviour**: state machine, docking, launching and weapon selection commented (`GAME.md`).
- [x] **Bits**: trailing movement via a position ring buffer (`UpdateBits`).
- [x] **Homing missiles**: launch, forward, seek (nearest enemy above/below) and home states commented.
- [x] **POW Armor** (was the "walker"): the default wave object and power-up carrier. Its jump/slide/walk states, jump arc and animations, and `ReleasePowerUp`, are commented.
- [x] **Map cell bits 12–15**: what each weapon does with them, confirmed in the engine and level 1's tile routine (`DrawMap` comment, GRAPHICS.md).

## 2. Level code (`src/levels/level1-8.s`)

- [x] **Name the objects**: all 8 levels (GAME.md, *The stages*). Uncertain: Bug (level 1), the rear tower (3), Pursuer (5), the Capsule (6), the Crawler and the Sonar (7).
- [x] **Object gallery** (`docs/OBJECTS.md`): one picture per definition with its stats and routines. Labels are read from the sources.
- [x] **Comment the enemy and boss behaviours**: a header comment for every enemy and boss in all 8 levels, and line comments through every enemy, boss, level-frame and ending routine and the jingle player (`tools/line_comments.py` adds them by label anchor and copies them to the identical routines in other levels). Writing them corrected several headers: the Wick always dives, the Cannon pod is only knocked out, the Bellmite throws its shells, the Capsule shuttles back and forth, the Slither splits when a body segment is shot, the rear tower stops taking hits if it finishes building.
- [x] **Level start / per-frame routines** (`LevelInit`, `LevelFrame`): commented for every level (the boss sequences, the battleship, the ending).
- [x] **Wave lists**: one entry per line with the definition names (`tools/format_waves.py`); the parameters of every object in DATA_FORMATS.md; the parameter lists in the level files labelled and laid out (Pata-Pata groups, Bug and Cytron paths, Cancer positions).
- [x] **Tile animation routines** (`LV_TileAnims`, level 1) and **map patches**: level 1's are the Blasters, gun batteries built into the map.
- [x] **Level 3** (the battleship): the scroll script moves the 26-row map in x and y; parts are map cells patched in and out (`PatchMap`) plus invisible targets that follow the scroll. The rear tower's stages fall due at 0, 196, 220, 280, 340 and 440 damage once it has taken 80.
- [x] **Unnamed labels**: none left in the level files or `game.s` (`tools/localise_labels.py` turns branch labels local, `tools/format_waves.py` lays out the wave lists). `shared.s` and `stage2.s` are fully named too.
- [x] **Code hidden as data**: level 4's Geld routines, reached only through a pointer table, are code again.
- [x] **Original bugs the enhanced build fixes** (under `ENHANCED`, which only `enhanced/tools/build.py` defines): level 8's core animation used a long with bit 30 set as an address (wrong on a 68020); level 7's SonarMuzzles stops part way through its 16 directions and the original read on into the zeros after part A.
- [x] **Level 7: the object list loops** in the emulator (`enhanced/tools/level_run.py 7`, frame 5697, the ship invincible and parked): found and fixed in the enhanced version (Dec 2026). A bug in the original: `ObjAlloc` never checks that `ObjPoolPop` found a free object. With all 41 in use (enemies left alive, as with an invincible ship) `a0` is left as it was, the object being updated, and the caller sets it up again and puts it on the active list a second time: the list goes round for ever. Enhanced: `ObjPoolPop` gives a spare object then, which `ObjInsert` leaves off the list, so the new object just isn't there (resident.s `PoolPopHook`, `InsertHook`). Level 7 now runs 7000 frames with the pool full again and again.

## 3. Data and assets

- [x] **Level 3's 30 KB**: 239 more tiles (441–679: flames, explosions, battleship parts) not placed in the stored map.
- [x] **How level 3 uses tiles 441–679**: they are written into the map by `PatchMap` - 64 blocks in level 3's data use 237 of the 239 (gun mounts, the engine flame, the core chamber, wrecks).
- [x] **Level B layout**: tiles, map, music player and samples, BOB graphics, movement tables - `tools/levelb_layout.py`, `docs/levelb_layout.txt`, DATA_FORMATS.md.
- [x] **HUD**: the score/lives/beam-meter layout in the 3-plane HUD and the font used (`DigitFont`, `DrawChar`, `$2CEB8`).
- [x] **Extract the HUD and the title-screen graphics** to PNG: `gfx/hud.png`, `gfx/font_game.png`, `gfx/font_digits.png` (`tools/render_hud.py`); the title picture is `docs/title.png`.
- [x] **Map flag overlays**: `gfx/levelN_flags.png` (solid / destructible / animated), made by `tools/render_gfx.py`.
- [x] Tiles, maps, BOBs, sprites, shots and weapons rendered to `gfx/`; the `$6000` block mapped end to end.
- [x] Sound effects decoded and extracted to `sfx/`.

## 4. Music

- [x] **In-game music data**: sample, period and data tables located for all 9 players; 73 samples extracted to `music/`.
- [x] **Songs per player**: two tunes (level, boss) and three jingles; every player's song and pattern addresses in MUSIC.md.
- [x] **Convert the in-game songs**: `tools/render_music.py` runs the players in a 68000 emulator and mixes the Paula output; `music/songs/*.mp3`. 
- [x] ~~**ProTracker conversion** of the songs~~: not to be done (decided 4 Dec 2026: not worth the effort; the songs are rendered to `music/songs/`).
- [x] **Level 8's ending music**: a third player variant with 32-row (`$82`) patterns.
- [x] **The music players' command interface**: MUSIC.md, *Commands*.
- [x] **Which TFMX**: the original TFMX format (ExoticA lists R-Type with Turrican and X-Out, before TFMX Pro); its archive has the tune as mdat.title / smpl.title (not compared byte for byte).
- [x] **TFMX replay source**: `src/tfmx.s`, byte-identical (jump table, entry points, the track/pattern/macro command handlers and data named; and every internal routine named: play tick, track step, pattern and macro loops, vibrato, portamento, envelope, file loading).
- [x] **Test the TFMX data**: the game's own replay plays it in the emulator (`music/songs/title.mp3`), and an independent TFMX replay (libtfmxaudiodecoder, 4 Dec 2026) loads `mdat.rtypetitle` / `smpl.rtypetitle` as they are and plays the same music (MUSIC.md). The in-game tunes are not TFMX.

## 5. Boot and disk

- [x] Bootblock and stage 2: fully annotated.
- [x] **High-score saving**: tested on the enhanced disk (WinUAE, A500, A1200): scores save and load back.
- [x] **Rebuild a disk**: `tools/build_disk.py` writes an extended ADF from `files/` or from the sources (`--from-source`), self-verified by decoding every track.
- [x] **Boot the rebuilt ADF in WinUAE** (A500 512K and 1 MB) and play through; test high-score saving on it. The enhanced disk has since been played through on an A500 and an A1200 (Dec 2026).  Booted and level 1 played (27 Nov 2026); the rest of the levels and the saving still to test.

## 6. Tooling

- [x] **Continuous build**: a GitHub Action assembles and verifies the sources and publishes the ADF built from them.
- [x] **Build**: `tools/build_disk.py --from-source` assembles every source into a disk image (`tools/verify.py` checks them against `files/`).
- [x] **Cross-reference**: `tools/xref.py` (which routines read/write each label).
- [ ] Retire `work`-style one-off generators once all sources are hand-maintained (`bootstrap_source.py`, `gen_source.py`, `trace68k.py` are kept only for reference).

## 7. Enhanced version (`enhanced/`)

The `original/` sources stay byte-identical; changes go in a separate `enhanced/` tree.

**Status (Dec 2026).** Done and on `main`: the AmigaDOS disk with the file cache, the title menu and cheats, 68020/A1200 fixes, the level data reorganised, the corkscrew scroller with clipped BOBs, 50 Hz (an in-between picture between the game's 25 Hz frames) with run-ahead, the cheaper drawing and a third shown buffer on stages 2-8 (a new picture in 98-100% of PAL frames on every stage), the raster-time disk, and the title's fire button going straight back to the menu. Played through on an A500 and an A1200 (run-ahead still to be played on the machines). The enemy bullets as hardware sprites, level 5's boss loop, the cheaper collisions and the arcade-style options (9) (Dec 2026) done too, and checked on the machine; then (4 Dec) the cheaper enemy bullets, Force and ship collisions and object draws, checked against the original routines (`logic_check.py`), and the objects' blank rows left out of their blits (`TrimBob`): stage 3 now misses the in-between picture in 3 game frames of 990. Open: the rest of *More 50 Hz* (8: the raster disk on the machines; the logic savings done, 4 Dec). The music players' disassembly (5) done (4 Dec 2026). Future work (decided 4 Dec 2026): the memory optimisations (5), CD32 pad support (4), the blitter queue.

**Order (decided 27 Nov 2026):**
1. [x] **The AmigaDOS disk** (below): the 4489 byte loader, ZX0-packed files on an OFS disk, the patched load calls, high-score saving.
2. [x] **A title menu** in the style of the GnG and NZS enhanced versions: `START GAME`, `OPTIONS` (the cheats, a sound test, `EXIT`; the input option comes with the CD32 pad). `enhanced/src/menu.s` (the title menu, loaded with the title file to the top of memory) and `resident.s` (the cheats' hooks, loaded once to `$49D48`), as the engine has no room left; see `enhanced/README.md`.
3. [x] **The cheats**, on the options page: infinite lives, invincibility, start stage (1-8), full weapons (the Force at full strength, both Bits, the missiles, a chosen laser), the stage-skip key. A game with cheats gets no high-score place.
4. [ ] **CD32 pad support** (future work, decided 4 Dec 2026) as the enhanced controller option. The original already reads button 2 (or Space) for the Force, as the arcade does, so the option adds the pad's extra buttons (read through the CD32 pad's serial protocol on port 2) for a third function, such as charging the beam or autofire.
5. **Level data:**
   - [x] Level B sources (`original/src/levels/levelN_b.s`, labelled `incbin` blocks), level A's pointers into B by label; A and B assemble together anywhere (`tools/check_levelab.py`). Together, B starts 3.9–9.1K lower than `$4D300`.
   - [x] The music players disassembled (4 Dec 2026): each level's `LvMusic` (and level 8's `LvMusicEnd`) is source in its `levelN_b.s`, byte for byte, written by `tools/gen_music.py` with the shared player's names and comments (MUSIC.md, *Source*).
   - [x] `enhanced/`: one file per level (A and B together, B straight after A), one load. In play, 30.4K (stage 1) to 108.8K (stage 6) were free in one block at the top; with the scroller, 15.4K to 100.7K (up to its draw lists at `$7C400`).
   - [x] Trim what the levels don't use: the tiles nothing shows (9K, 7K of it on stage 6; `LEVEL_TRIM`). Level 3's 30K of extra tiles turned out to be used (`PatchMap`). See `docs/DATA_FORMATS.md`.
   - [ ] **Future optimisations** (future work, decided 4 Dec 2026; stage 1 is the tightest: 176.8K of level data, 14.4K free in one block in play). The one-plane masks would also make room on stage 1 for a third display buffer (*More 50 Hz* below):
     - **One-plane BOB masks**: every mask row is the same in all 4 planes (stages 1, 2, 4-8; some stage 3 objects differ). Stored once: 32.7K, 23.4K, 13.1K, 34.9K, 28.7K, 10.1K, 31.2K, 10.1K saved (stages 1-8). Needs a drawing routine with one blit per plane (4 instead of 1) via a hook, and a speed check on busy scenes.
     - **Merge duplicate tiles**: stage 1 has 36 (4.5K), stage 6 228 (28.5K, 124 of them blank), others 3-48. Renumber the map, map patches, `PatchMap` blocks, level code's cell lists and stage 1's tile animations.
     - **Resample stage 1's music samples** to 3/4 rate (~2.5K; adjust the period table).
     - **BOB frames no animation or code uses**: union of each object's animations and the frames its code sets; probably a few K.
   - [x] **Invincibility: a crash at stage 1's boss** (seen in WinUAE, Dec 2026). Not reproduced in the emulators (the ship parked, held at 12 places, or flying with autofire: the boss is reached and killed), but very likely the object pool running out, as in level 7 (section 2): with invincibility the ship never dies, so enemies left alive pile up until all 41 objects are in use, and the original then puts an object on the active list twice and hangs. Fixed with that (Dec 2026); checked: invincibility on through the end of stage 1, no crash.
6. [x] **The corkscrew scroller and 50 Hz** (section "Display and drawing speed-ups" below, with the frame times measured). The scroller is done (merged): frames take about half as long. 50 Hz is done (merged, Dec 2026): a half-way picture between game frames, the game still at 25 Hz; with run-ahead (Dec 2026) 96-100% of PAL frames get a new picture on every stage. Memory: the two screens now take 2 × 55.3K with 96-pixel side margins and 32-line top and bottom margins for BOB clipping; with clipping in the BOB routine instead, three smaller buffers (about 34-39K each, plus the corkscrew's run-on) fit in about the same space. Decided (27 Nov 2026): level 3's vertical scroll wraps the buffers vertically with a **copper split** (no taller buffers, to save memory); **50 Hz by interpolation** as in NZS: the game logic stays at 25 Hz (it would run twice as fast at 50) and in-between frames are drawn.
7. [x] **Title screen: fire returns to the menu.** Done (Dec 2026): any press on the credits, the high scores (also while they are typed out) or the title on its way puts the finished title and its menu up at once (`TitleNow`, `menu.s`; `test_menu.py` checks both screens are byte for byte the title reached the usual way).
8. [ ] **More 50 Hz** (the priority now, 2 Dec 2026; section *More 50 Hz* below, in order): with run-ahead, the cheaper drawing and the third buffer (done), and since then the cheaper logic and the trimmed blits (4 Dec), 98-100% of PAL frames get a new picture on every stage in the model; stage 3 misses the in-between picture in 3 game frames of 990. Next: check on the machine with the raster disk (the model leaves out the display's DMA).
9. [x] **Arcade-style options** (Dec 2026; `enhanced/README.md`, *Arcade-style options*), on by default, each on the options page: **bits stop bullets** (the original lets enemy bullets through the Bits) and **balanced collisions** with the scenery - the ship tested at two points on its nose (4 lines in either way, against the original's 6 into a floor and 5 into a ceiling), the red laser's top and bottom and the cells in front of the ship when fired, the Force's box corners; and (5 Dec) the blue reflect laser hits a Blaster's right half too, which it bounced off in the original. Not cheats; `level_run.py` runs with them off.

Each feature on its own branch, tested in WinUAE, then merged to `main` and the branch deleted (as in GnG). Merged: `enhanced/disk`, `enhanced/menu`, `levels/b-source`, `enhanced/scroller`, `enhanced/50hz` (all merged branches can be deleted). Since then the smaller changes (the red helix, the title's fire button, run-ahead) went straight to `main`, each checked by CI.

### A normal AmigaDOS disk

Replace the custom-track loader with one that reads a standard AmigaDOS (11-sector, `$4489`) disk that has a proper file system, so the disk can be copied, browsed and checked with ordinary tools.

- [x] **Loader** (`enhanced/src/disk.s`, `stage2.s`): the 4489 byte loader from [MarkyTurtle/infinitedreams](https://github.com/MarkyTurtle/infinitedreams) (`src-singledisk/demo-redux/4489Loader/`: disassembled, TOD-timed fork of [4489/4489_byteloader](https://github.com/4489/4489_byteloader)).
  - Interface: d0 = disk offset, d1 = length, d2 = drive, a0 = destination, a1 = MFM buffer. It returns d0 = 0 on success.
  - It needs `$1760` words of MFM buffer. The game's `TRACK_BUFFER` at `$7C400` has room (`$7C400`–`$7F2C0`); check nothing else uses that area while loading.
- [x] **Compress the files with ZX0** (`enhanced/tools/build.py`; the files now take about 600K). The files don't fit on an 880K disk as they are. The custom tracks hold about 987K, which is why the original uses long tracks.
  - Use the 68000 ZX0 decompressor already in infinitedreams (`src-singledisk/demo-redux/zx0/unzx0_68000.s`, Emmanuel Marty, 88 bytes; a0 = packed data, a1 = destination). Pack with [salvador](https://github.com/emmanuel-marty/salvador) in its default format: `unzx0_68000.s` reads that one, not `-classic`.
  - Measured with salvador (track padding trimmed, level B files packed from their unpacked form):

    | | on disk now | ZX0 |
    |---|---:|---:|
    | bootblock (stays unpacked) | 1,024 | 1,024 |
    | title picture | 41,920 | 17,846 |
    | stage 2 | 5,184 | 1,817 |
    | music (`$52300`) | 131,296 | 92,982 |
    | game program | 23,872 | 13,030 |
    | `$6000` block | 161,136 | 77,918 |
    | shared file | 32,760 | 11,463 |
    | level A files (8) | 78,624 | 25,887 |
    | level B files (8; now ByteKiller) | 511,056 | 334,246 |
    | **total** | **986,872** | **576,213** |

  - The files take about 580K on the OFS disk, leaving about 260K free. ZX0 also beats the original ByteKiller packing of the level B files by about 35%.
  - **Where to unpack.** ZX0 unpacks forwards, the opposite of the original's backwards `Decrunch`, so the in-place trick changes:
    - Load the packed data at the *end* of the destination area plus salvador's safety margin and unpack forwards. Or use salvador's backwards mode (`-b`, which needs the backwards 68000 decompressor) to keep the original's layout.
    - Check memory per file. Level B now loads at `$4CB00` and unpacks to `$4D300`, ending at up to `$7975B`, close to `TRACK_BUFFER` at `$7C400`.
  - Time how long the 68000 takes to unpack the largest files (`$6000` block, level B) on an A500 against the original load times.
- [x] **File-system layout**: an **OFS** disk (`DOS\0`) with each file in **contiguous** blocks (`enhanced/tools/ofs.py`; `xdftool fsck` finds it clean).
  - It was FFS (`DOS\1`) first, but Kickstart 1.3 only boots (and reads) `DOS\0` floppies. OFS data blocks carry a 24-byte header, so the loaders read a file's run of blocks and squeeze the headers out (`OFSCompact`) - still no file-system code in the game.
  - Have the build tool write the disk and an offset/length table that the loader assembles in.
  - Optionally add a small root-directory/file-header lookup instead, so the files can be replaced without rebuilding.
- [x] **Patch the load calls** in the bootblock, stage 2 (title, music, game program, `$6000` block, shared file) and `LevelTable`/`LoadLevel` (level A/B by track) to use file offsets instead of track numbers.
- [x] **Bootblock**: a standard `DOS\0` bootblock that loads stage 2 with the byte loader (or through trackdisk.device before taking over the machine).
- [x] **Saving high scores**: written in `enhanced/src/disk.s` (read the track, replace the block, MFM-encode the 11 sectors, write the track); no Rob Northen code was to hand. Still to try on the new disk in WinUAE.
  - The byte loader is read-only.
  - Writing to an AmigaDOS disk means MFM-encoding and writing a whole 11-sector track, or reading, modifying and rewriting the sector.
  - Keep the high-score table as a one-block file in a fixed place, so the save never touches the file system's bitmap or directory.
  - Keep the checksum check so a bad or missing table falls back to the default.
- [x] **Build**: `enhanced/tools/build.py` writes `enhanced/build/rtype.adf` and checks it; `enhanced/tools/test_disk.py` runs the bootblock, stage 2's and the engine's loads and the high-score save in a 68000 emulator; CI builds and tests it.
- [x] **Tested in WinUAE**: boots, all 8 stages load (using the stage skip), high scores save and load back. Merged to main.
- [x] Tried: 512K slow RAM (the file cache), an A1200, 512K and 1MB chip on Kickstart 1.2/1.3. Still to try: booting from DF1 (Kickstart 2.0+).

### Cheat mode

The original already has a hidden trainer: entering **`sumita.`** as a high-score name sets `CheatMode` (see `St_HighScore`). Lives are then never lost (each death adds 1 point instead), no points are scored, high scores aren't saved, and the title's "freeplay" line reads "trainer". The ship still dies on contact.

- [x] **Make it reachable**: the title menu's options page (`enhanced/src/menu.s`). The cheats there are new flags (`CheatFlags`); the original's trainer is left as it was.
- [x] **Options**, each a flag the code already has a natural place for (done as hooks, see `enhanced/README.md`):
  - Infinite lives: the existing `CheatMode` test in `ShipRespawn`.
  - Invincibility: skip the ship's death in the collision code (`ShipHitsMap`, the enemy and bullet checks), so the ship flies through.
  - Keep the score: drop the `CheatMode` test in `AddScore` (and don't save those scores).
  - Level select: start at any of the 8 levels (`Level`, `LoadLevel`), and maybe at any checkpoint.
  - Full weapons: start with the Force, both Bits and a chosen laser.
- [x] **Stage skip (enhanced, for testing)**: N in play ends the stage (`enhanced/src/cheats.s`); `CheatFlags` holds a bit per cheat for the menu to set.
- [x] **Keys**: the keyboard interrupt (`Level2Int`) only reads Space (fire 2) and P (pause); cheat toggles can be added there (done: N, the stage skip, `CheatKeys`).  The ship itself is steered by the joystick in port 2 (`JOY1DAT`), so keyboard play in an emulator goes through its joystick mapping.

### Display and drawing speed-ups (as in GnG and NZS)

The enhanced version doesn't need to keep the original memory layout, so the display code can be rebuilt freely: move buffers, code and data wherever suits.

**What the original already does.** The cheap wins are already taken:
- The playfield is **interleaved** (4 planes, 52 bytes each, `$D0` per line).
- BOBs are **pre-masked**: the mask is stored once per plane line, so each BOB is a single cookie-cut blit (`ObjAnimDraw`, minterm `$CA`).

**The big cost is elsewhere.** `DrawMap` redraws the whole 20 × 13 tile background, about 260 small A→D blits plus CPU set-up, into the back buffer every frame. That redraw is also how the BOBs get erased, and it's probably why the game is locked to 25 Hz.

**Measured** (`enhanced/tools/timing.py`: each level on a cycle-counted 68000 with the PAL frame's interrupts and the blitter's time; the ship invincible, firing in bursts, 2600 frames from the start of each level). A PAL frame is 142,102 CPU cycles; a game frame (25 Hz) has two.

| Level | Average game frame | Longest | Over 1 PAL frame | Over 2 |
|---|---|---|---|---|
| 1 | 176K (124%) | 258K | 94% | 0 |
| 2 | 188K (132%) | 240K | 96% | 0 |
| 3 | 175K (123%) | 286K | 98% | 1 |
| 4 | 177K (124%) | 305K | 96% | 6 |
| 5 | 191K (135%) | 242K | 99% | 0 |
| 6 | 180K (127%) | 228K | 98% | 0 |
| 7 | 186K (131%) | 345K | 99% | 56 |
| 8 | 155K (109%) | 180K | 96% | 0 |

- `DrawMap` is about 128K cycles of every game frame on every level: 73K of blitter time (with BLTPRI on, the CPU waits it out) and 55K of CPU setting up 260 blits. That's 90% of a PAL frame before anything else is drawn.
- Everything else (objects, shots, bullets, the level code, the score) averages 27-63K a game frame (level 8 least, level 5 most), the interrupts 10K a PAL frame.
- Without the full redraw (one new column of 13 tiles a frame, about 6K), plus erasing the BOBs from a pristine buffer (roughly what drawing them costs, so about another 20-40K), the average frame comes to roughly 60-110K: inside one PAL frame. The busiest scenes (level 7's 345K) still won't be.
- Not modelled: the display's own DMA taking memory cycles from the blitter, so real times are somewhat longer.

**The design** (Dec 2026):
- *Geometry.* The display fetches 20 words a plane line and shows 304 pixels of them (DIW `$2C91`-`$FCC1`, BPLCON1 for the fine scroll), 192 lines. A buffer: 208 lines (13 tile rows) of 4 planes x 21 words (the 20 fetched and one more, never shown): 168 bytes a line, 34,944 bytes. Three of them (two shown in turn, one pristine with only the tiles) are 104.8K, against the 113.1K of today's two.
- *Corkscrew.* The bitplane pointers move on 2 bytes for every 16 pixels scrolled. In an interleaved buffer each plane's line is a 'row' of the corkscrew: the word that scrolls off the left of one plane-row becomes the hidden 21st word of the one before. Map column c, plane-row R, is always at buffer + 2c + 42R, so the same column is at the same offset in all three buffers. The buffers grow by 2 bytes a column scrolled: 2 x (columns in the level) at the end of each, about 0.5K at most.
- *New columns.* When the scroll reaches a new column it is drawn into the pristine buffer, and each shown buffer copies it from there when that buffer is next drawn (each shown buffer catches up to the pristine one on its own, so one hidden word is enough even with the two a frame apart). 13 A->D blits of one word for a column, instead of 260.
- *BOBs.* Each frame a shown buffer first gets back, from the pristine buffer, the rectangles its BOBs covered two frames ago (a list per buffer), then its new columns, then this frame's BOBs, clipped (`display.s`).
- *Clipping.* Lines: to the 192 shown. Words: to the 20 fetched plus one either side, the hidden words: a BOB clipped on the left starts one word early (the shift needs it), one clipped on the right ends on its masked last word. Done first in today's layout (with today's margins as the hidden words), checked against the original pixel for pixel by `enhanced/tools/screen_compare.py`.
- *Vertical scroll (level 3).* The 13 rows wrap with a copper split (the bitplane pointers back to the top of the buffer at the right line), rows drawn as columns are; a BOB across the split is two blits.
- *Map changes* (tile animations, destroyed blocks, `PatchMap`): the tile drawn into the pristine buffer and both shown ones.
- *Room for the code:* the 8.3K the buffers free.

- [x] **Double-buffered corkscrew scroll with a pristine buffer** (as in GnG and NZS). Done (Dec 2026, `enhanced/src/scroller.s`, see `enhanced/README.md`): the average frame went from 155-191K cycles to 70-116K. Done differently from the plan below in two ways: new columns, tile animations and map changes are all found by one scan of the visible map against a shadow of the pristine buffer; and the vertical scroll's copper split is a detour through COP2LC from the engine's wait for line $EC.
- (the original plan, superseded by the above:)
  - Keep a pristine background buffer and two display buffers that scroll by moving the bitplane pointers. Each frame draws only the newly exposed column of tiles (or part of it), into all three buffers.
  - Erase BOBs by copying their rectangles back from the pristine buffer. This replaces the full-screen tile redraw.
  - Handle the wrap at the end of the buffer (the corkscrew), and `BPLCON1` fine scroll.
- [x] **Vertical scrolling**: `UpdateScroll` also moves `ScrollY`/`FineScrollY` (maps up to 26 rows, 13 visible). Done with the copper split (stage 3 is the only stage that scrolls vertically).
  - Decided: wrap vertically as well, with a copper split (buffers stay screen-height, to save memory).
- [x] **Map changes go to the pristine buffer too** (the scan finds them): tile animations (`LV_TileAnims`), destructible blocks (map bit 12) and map patches must redraw their tile into the pristine buffer and both display buffers.
  - Treat level 3 (the battleship) and level 4 (map copy) separately.
- [x] **50 Hz**: with the background no longer redrawn, try unlocking the 25 Hz frame rate. Done by interpolation (`enhanced/README.md`, *50 Hz*). Still to try: cheaper pictures (the busiest moments still fall back to 25 Hz): restoring the BOBs' rectangles with fewer, larger blits, or only the BOBs that moved.
  - Decided: as in NZS, keep the logic at 25 Hz (it is tuned for 25: at 50 everything would run twice as fast) and draw interpolated in-between frames (scroll position and objects halfway), dropping to plain 25 Hz in busy scenes.
  - The ship and the Bits already move at 50 Hz from the VBL.
### More 50 Hz

**Measured** (Dec 2026, `enhanced/tools/timing.py`; stages 1, 5, 7, 2600 game frames each). A game frame has two PAL frames: in the first the logic and the half-way picture, in the second the game frame's own picture. The half-way picture is left out when the logic leaves too little of the first frame for it.
- 20-33% of game frames have no half-way picture (682, 850 and 512 of 2600). In those the logic takes 73-82K cycles (median; up to 122K), against 48-52K where there is one.
- A picture takes 94-126 raster lines (43-57K cycles), median; 171-185 lines at the busiest.
- Of a picture: the BOBs' cookie-cut blits about 19K, copying back from the pristine buffer about 10K, and the CPU setting up the blits about 15K (`ClipDraw`, `AddRect`, `RenderMid`).
- The CPU waits for a flip 44% of the time. Logic and two pictures fit in a game frame's two PAL frames nearly always; what doesn't fit is the logic and one picture in the first.
- The model leaves out the display's own DMA, which takes memory cycles from the blitter, so real times are longer. The raster disk (`build.py --raster`) shows them on the machine.

**What could be done** (in priority order, 2 Dec 2026; the next work on the enhanced version). With run-ahead, new pictures come in 96-100% of PAL frames; what is left is the busiest game frames, mostly on stages 3 and 7. The CPU still sits still while the blitter has the bus (about a fifth of all time: `AddRect` and `Bring`), and setting up the BOBs (`ClipDraw`) is about 7%.
- [x] **Run ahead by one picture.** Done (Dec 2026): new pictures in 96-100% of PAL frames on every stage (78-100% before; stages 3, 5 and 7 gained most), 1000 game frames a stage in `timing.py`. When the half-way picture is left out, the CPU waits a whole frame for the game frame's picture to be shown. It could start the next game frame's logic as soon as that picture is drawn (it is in the other buffer; the logic only changes the pristine buffer, the draw lists and the game). The next half-way picture would then have a frame's head start. No memory; the main loop's wait for the flip has to become the scroller's.
1. [x] **Find what the remaining misses are.** Done (Dec 2026, `enhanced/tools/misses.py`, on the raster build; `timing.py --fixed` plays the same game whatever the timing, for comparing builds). The game frames still without an in-between picture are the heaviest: logic about 100K and pictures about 95K, so logic and two pictures came to about 300K, more than two PAL frames (284K). In them a picture was about 41K of BOB blits, 22K of restores and 34K of CPU set-up, and the logic had about 36K of the scroller's own work (the map scan 16K, recording the draws 20K).
2. [x] **Cheaper BOB set-up**, and the scroller's own work in the logic. Done (Dec 2026): the map scan two cells at a time (16K a game frame down to 5K), the draws recorded in place through a running pointer, and the BOB drawing inline in `RenderMid` (no call, `movem` or `AddRect` call a BOB; the offsets once a picture). `timing.py --fixed`, PAL frames with a new picture, stages 3/5/7: 90.2/94.0/97.0% -> 95.7/98.2/99.7%; the others 100%. To make room the scroller moved to `$7DE00` (8.7K, was 2.5K): loaded below the draw lists, copied up by `LoadDisplay`. What is left on stage 3 is mostly blitter time, much of it the enemy bullets (item 6).
3. [x] **Cheaper blits**: looked at (Dec 2026), little to gain. *No shift word when x is a multiple of 16*: not possible, as some objects' graphics use that last word (the screen comparison showed it). *`WaitBlit` only just before the registers are written*: nothing to gain while BLTPRI is on, as the cookie-cut and copy blits take every bus cycle and the CPU's code is in chip memory. *Merging overlapping restores*, and the bigger idea of *leaving out a BOB that hasn't moved* (in the corkscrew the buffers are in the level's coordinates, so it would land on the same pixels): in stage 3's and 7's heaviest game frames 35-39% of the BOB blit words are such objects, but only 6-16% have nothing else restored or drawn over them, and checking for that would cost about as much as it saves.
4. [x] **A third shown buffer**. Done (Dec 2026): on stages 2-8 (at `$73934`, under the draw lists; stage 1 has no room), the pictures queue up in the shown buffers, each with its step from the last flip (`Queue`, `DispFrame`, `WaitFree`). `timing.py --fixed`, 1000 game frames, PAL frames with a new picture, stages 3/5/7: 95.7/98.2/99.7% -> 97.0/99.75/100%. The free memory in play on stages 2-8 is 35K less (12.5K on stage 2 to 66.0K on stage 6). What is left on stage 3 is a stretch of about 60 frames where each picture has about 40 large BOBs and the blitter alone needs more than two PAL frames a game frame: only fewer or cheaper blits help there (items 5 and 6).
5. [ ] **Cheaper logic** (started Dec 2026: the collisions against the shots and lasers only test the ones in use, `FastHitByShots`/`FastHitByLasers`, about 10% of the time down to 5.5% on the busy stretches; then the enemy bullets, `FastBullets` in the scroller, 21K cycles of stage 3's heaviest game frames down to 8.7K, and an object's draw straight to `DispRecObj`, then the Force's and the ship's boxes worked out once in `FastForceOrShip`, and the objects' blank rows left out of their blits (`TrimBob`, 9-20% less blitting): stage 3's game frames without an in-between picture 22 -> 3 of 990, `tools/logic_check.py` checking the fast routines against the original's). Found on the way: the original's `HitByShots` loop goes wrong after a shot hits a power-up carrier that survives it (`ReleasePowerUp` leaves `a1` elsewhere; odd in the emulator on stage 3, an address error on a 68000) - `FastHitByShots` doesn't. Then (4 Dec) `TrimBob`'s look-up inline and the map scan comparing the map's words as they are (`cmpm`; `SHADOW` holds the cells' words): done. Left as not worth it: `DirectionTo`'s divide (0.7%), `HitByMissiles` and `HitByBits` (0.1-0.3%). What is left on stage 3 is mostly the blitter. The engine's own code, so each hook needs the level comparisons (`level_run.py`).
6. [x] **Hardware sprites for the enemy bullets**. Done (Dec 2026, `sprite bullets` on the options page, on by default; `enhanced/README.md`, *50 Hz*): fixed slots before and after the Force's, the ship's and the Bits' sprite data, only control words written each frame. A first version that merged the bullets into the engine's lists each frame lost time (the merge in the copper interrupt); this one gains where the bullets are thick (stage 3's early stretch 87.2 -> 88.8%, stage 5's busiest 95.7 -> 96.7% of PAL frames with a new picture), about the same elsewhere. Found on the way: level 5's boss loop (the whole boss a frame out of place, then a missed picture and on the machine a black frame at each loop) - fixed.
7. [ ] **A blitter queue** (future work, lowest priority: moved there 4 Dec 2026): the blits queued and started from the blitter interrupt, with BLTPRI off, so the CPU sets up the next blits and runs the logic while the blitter works. In other builds an interrupt-driven queue wasn't worth it: the interrupt's overhead to start each blit ate the gain. It may pay with larger blits (the restores, the bigger BOBs); to investigate later.

- [x] **Memory detection** (as in GnG and NZS): find the RAM configuration at boot. Done: the bootblock finds fast, slow or chip memory above 512K for the file cache.
  - Move code and data out of chip RAM where possible, so the extra buffers fit on a 512K machine.
  - Cache files in spare RAM on bigger machines.
