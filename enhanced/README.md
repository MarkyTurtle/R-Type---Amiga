# R-Type (Amiga) – enhanced

The game on an ordinary **AmigaDOS disk**, in the old file system (OFS, `DOS\0`): the only kind Kickstart 1.3 boots and reads. The original's custom long tracks are replaced
by files that Workbench can list, copy and check. They are read with the
[4489_byteloader](https://github.com/MarkyTurtle/4489_byteloader) and packed with ZX0. The game
itself is the original's, with:

- a **title menu** and **cheats** (below); a press on the credits or the high scores goes
  straight back to the menu;
- a file cache in any spare memory;
- fixes so that it runs on a 68020 or later (the A1200);
- a faster display: the **corkscrew scroller** draws only what changes (a game frame takes about
  half as long), BOBs are clipped at the screen's edges, and the display runs at **50 Hz**. An
  in-between picture goes between the game's 25 Hz frames, and with **run-ahead** there's a new
  picture in 98-100% of PAL frames on every stage (a third shown buffer on stages 2-8); the
  enemy bullets can be **hardware sprites**; cheaper game logic (the collisions, the enemy
  bullets, the object draws), checked against the original's routines, and the objects' blank
  rows left out of their blits (below, *More 50 Hz*);
- **arcade-style options** (on by default, each can be turned off): the Bits stop the enemy
  bullets, and **balanced collisions** with the scenery for the ship, the red laser and the
  Force (below, *Arcade-style options*);
- fixes: the object pool's hang with all 41 objects in use, and level 5's boss loop (the boss
  jumping for a frame, a missed picture and a black frame at each loop).

Status (4 Dec 2026): all of this is on `main`, played through on an A500 and an A1200; the
sprite bullets, level 5's loop and the arcade-style options checked on the machine, and the
cheaper enemy bullets run through on both disks. Stage 3, the busiest, now misses the
in-between picture in 3 game frames of 990 (22 at the start of the day). Next, in
`../original/docs/TODO.md` section 7: the raster disk on the machines (how much the display's
DMA takes); the logic savings are done (the last, `TrimBob`'s look-up and the map scan, on 4
Dec). Future work: the memory optimisations, CD32 pad support and a blitter queue.

```sh
python3 -I enhanced/tools/build.py       # -> enhanced/build/rtype.adf
python3 -I enhanced/tools/build.py --raster  # -> rtype_raster.adf: the raster time in colours
python3 -I enhanced/tools/test_disk.py   # the disk code in a 68000 emulator against that disk
python3 -I enhanced/tools/test_menu.py   # the title menu and the cheats in the emulator
python3 -I enhanced/tools/level_run.py   # every level against the original, frame by frame
python3 -I enhanced/tools/screen_compare.py  # the screen against the original drawing code's
python3 -I enhanced/tools/playthrough.py    # deaths, game overs, stage clears: the layouts
python3 -I enhanced/tools/timing.py      # each level's frame time, in 68000 cycles
                                         #  (--fixed: the same game whatever the timing)
python3 -I enhanced/tools/misses.py 3 7  # after build.py --raster: the game frames without
                                         #  an in-between picture, and where their time goes
                                         #  (picture.py: its pictures, as shown, for checking by eye)
```

You need vasm (`VASM`), [salvador](https://github.com/emmanuel-marty/salvador) (`SALVADOR`), and
Python with `unicorn`, `capstone` and `numpy` (for the tests) and `amitools` (the build then reads
every file back through the file system with `xdftool`; its `machine68k` is the cycle-counted
68000 that `timing.py` uses). The GitHub Action builds the disk, runs the tests and attaches
`rtype.adf` to the run as **R-Type-enhanced-adf**, and the raster-time disk as well.

## The disk

An 880K OFS disk (`DOS\0`), volume `R-Type`. Every file is stored in **one run of blocks**,
so a file is just an offset and a length on the disk, and the game needs no file-system code.
An OFS data block is a 24-byte header plus 488 bytes of the file. The loaders read a file's
whole run (512 bytes a block) so that it ends where the file's bytes must end, then squeeze the
headers out by moving each block's data up, from the last block back (`OFSCompact`). The file
headers sit together after the root block, out of the way. (The first version was FFS, which
Kickstart 1.3 won't boot.)

| Id | File | Loaded to | Packed | Read by |
|---:|---|---|---|---|
| 0 | `boot` | ending at `$7A7A0` | (picture: ZX0) | the bootblock, through `trackdisk.device`: the title picture and font packed, then stage 2 |
| 1 | `music` | `$52300` | ZX0 | stage 2: the TFMX replay, smpl, mdat |
| 2 | `game` | `$A4` | ZX0 | stage 2: the engine (`src/game.s`) |
| 3 | `graphics` | `$6000` | ZX0 | stage 2: the `$6000` block |
| 4 | `title` | `$4A300` | ZX0 | the engine (`LoadShared`): the title data and jingle player |
| 5 | `highscores` | – | no | the engine: one block, the table's 100 longs and a checksum |
| 6–13 | `level1`–`level8` | `$4A2E4` | ZX0 | `LoadLevel`: the level, parts A and B in one file (below) |
| 14 | `cheats` | `$49D48` | ZX0 | stage 2, once: the cheats' hooks and settings (`src/resident.s`) |
| 15 | `menu` | `$7F600` | ZX0 | the engine (`LoadShared`), with the title file each time: the title menu (`src/menu.s`) |

`build.py` prints the sizes and offsets. The files take about 580K, leaving roughly 260K free.
ZX0 packs the level data about 35% smaller than the original's ByteKiller.

**The level files.** Each level is one file, assembled from the original tree's sources: part A
(`original/src/levels/levelN.s`, the level's code) and part B (`levelN_b.s`, its tiles, map,
music and graphics) together, with `LEVEL_AB` set, so B starts straight after A's code and
data (`LevelAEnd`) instead of at `$4D300`. Level A refers to B by label, so its pointers follow
(`original/tools/check_levelab.py` checks that). B now starts 3.9–9.1K lower, and the space
the original kept for its packed level B is gone. The build also sets `LEVEL_TRIM`, which
leaves out the tiles no level shows: 55 on stage 6 (7K), and 2–6 on stages 2, 5, 7 and 8 (the
level B sources mark them; see `original/docs/DATA_FORMATS.md`). `LoadLevel` loads the one file; its
`LevelTable` entries keep their size (the second file id is 0).

**Unpacking in place.** ZX0 unpacks forwards, so a packed file is loaded to end just past where
its unpacked data will end, then unpacked to its destination. The gap is the file's *margin*
(2 or 3 bytes here). `build.py` works it out by running the format in Python exactly as
`unzx0_68000.s` reads it (`unzx0`), and checks each load against what must survive it. For
example, the title file's packed data must end before the music at `$52300` (8 bytes are free).

**The file table.** It has 12 bytes per file: the offset of its first block, the file's length
(without the block headers), and either 0 (stored as it is) or the unpacked length plus the
margin. `build.py` writes it into stage 2
inside the boot file once the disk is laid out. Stage 2 copies it into the engine's `FileTable`
after loading the engine.

## Booting and loading

1. **Bootblock** (`src/boot.s`), with the OS still running, as the original's:
   - Takes the largest block of fast/slow memory for the file cache. With none, it takes the
     largest block of chip memory and uses the part above `$80000` (the game itself uses the
     first 512K): a basic A1200's 1.5MB, or the second 512K of a 1MB-chip A500 or A600. On a
     512K-only machine there is no cache, as before.
   - Finds the drive it was booted from, by opening `trackdisk.device`'s units until one is the
     boot request's (as in the GnG enhanced bootblock). Kickstart 2.0 and later can boot from
     any drive.
   - Reads the boot file's blocks (from block 2) with `CMD_READ`, into memory it first claims
     from exec (`AllocAbs`, so no part of the OS is there: Kickstart 3.1 on 2MB lays its
     memory out differently from 1.3 on 512K), so that they end at `$7A7A0`,
     where the original's boot read ended, and squeezes their headers out. The boot file is the
     ZX0-packed title picture and font, then stage 2, so it is half the original's size and the
     read stays inside the memory the original game read into while the OS was still running.
   - Turns the CPU caches off on Kickstart 2.0 and later (`CacheControl`), as code that
     modifies itself needs (and the original's TFMX player did: see below).
     Then it jumps to stage 2 with d0 = MemBase, d1 = MemLimit, d2 = the drive, d3 = exec's
     `AttnFlags`. Stage 2, taking the machine over, sets the VBR to 0 on a 68010 or later (the
     game writes its interrupt handlers to `$64`-`$80`) and, on a 68020/68030, the cache control
     register to 0 as well.
2. **Stage 2** (`src/stage2.s`, the original's apart from loading; the build places it to end
   at `$7A7A0`):
   - Takes the machine over, and only then unpacks the title picture and font to `$35FA0` (the
     original copied them there while the OS still ran).
   - Its VBL handler acknowledges only its own interrupt bits. The original's cleared every
     pending bit, DSKBLK included, and the byte loader waits for DSKBLK, so the loads never
     finished. It still runs during the engine's first loads (high scores, title file).
   - Reads the music, the engine and the `$6000` block with the byte loader. Its MFM buffer is
     the original's at `$32000`.
   - Starts the engine with d3 = the drive (the original passed the head's track).
3. **The engine** (`src/game.s` with `src/disk.s`): the original's `$3C3A`–`$41B3`, which held
   the track loader, track cache, decruncher and high-score track, now holds:
   - `LoadFile` (still answering to `LoadTracksCached`): d0 = file id, d2 = destination.
   - The byte loader (MFM buffer at `TRACK_BUFFER`, `$7C400`) and the ZX0 unpacker.
   - `LoadHighScores` / `SaveHighScores`.
   - The cheat code (`cheats.s`, see below).

   It fits with 20 bytes to spare. The rest is padded, so nothing after it moves: the level
   files use the engine's addresses and are unchanged. `LevelTable` holds file ids instead of
   tracks.
   - **File cache:** with extra memory, each packed file is kept there after its first read, and
     later loads unpack straight from it (the original cached tracks).
   - **Failed reads:** a read that fails is tried again; after 8 failures COLOR00 turns red while
     it keeps trying.
   - **High scores:** the table is checked and read at start-up (90 longs back, as from the
     original's track 68). It is saved after a name is entered (not in cheat mode, not on a
     write-protected disk), like this:
     1. The track holding the block is read. The byte loader leaves it decoded in its buffer.
     2. The block's data is replaced and its OFS checksum made right again.
     3. All 11 sectors are MFM-encoded again into `$74000` (free at the title), with a 700-word
        gap before sector 0 to absorb the wrap-round.
     4. The track is written back.

     The block never moves, so the file system's bitmap and directories are never touched.

## The title music on a 68020 or later

The original's TFMX replay dispatched its track, pattern and macro commands by writing the
handler's address into the `jmp ($0).l` straight after the write. A 68020 or later has already
fetched that `jmp`, cache or no cache, so the A1200 jumped to `$0` as the title music started
(alert `8000 0004`, an illegal instruction). `src/tfmx.s` is the original's source with the
three dispatches changed to push the address and `rts` to it: the same length and the same
registers afterwards, and no code written. The music file is that replay followed by the
original's samples and song. A scan of every other piece of code (the engine, stage 2, the
title file's jingle player, all 16 level files) found nothing else that writes into its own
code. `test_disk.py` runs both replays for 1500 frames and checks the enhanced one writes the
same to the sound chip as the original does on a 68000, and never runs code it has written.

## Level 8's boss on a 68020 or later

Level 8's core animation is a list of map blocks, one long each; bit 30 of a long marks the
step that releases a Win. The level code tested the bit and then used the long as the
block's address, bit 30 and all. A 68000 has 24 address lines and ignores the top byte; a
68020 (the A1200's) has 32, so the address was `$4004AED6` and the Bydo core's opening went
wrong as soon as it started. The enhanced build clears the bit as it tests it (`bclr` in
place of `btst`, the same size): `level8.s` under `ENHANCED`, which `tools/build.py` defines.

## The corkscrew scroller

The original redraws the whole background, 20 x 13 tiles, into the back buffer every frame:
about 128K cycles of each 25 Hz frame (90% of a PAL frame) on every stage. `src/scroller.s`
draws only what changes. It's a file of its own (about 6K, with 50 Hz, the sprite bullets and the
faster logic that only play needs, whose sprite data takes the rest of its 9.25K), loaded
with every level. It runs at `$7DA00`, past its draw lists, in the byte loader's MFM buffer and
the title's places, all free in play. As the MFM buffer is in use while the file loads, it is
loaded to `$79A00` (under the draw lists, above every level's data) and `LoadDisplay` copies it
up; nothing more loads until the next stage. It's used from `StartLevel` until the
next stage-clear, game-over or ending text, or the title. Those screens keep the original's
layout (the hook in `ClearPlayfield` switches between the two).

- **Three buffers** in the original's screen memory: two shown in turn and a pristine one with
  only the tiles. Each is 208 lines (13 tile rows) of 4 interleaved planes x 21 words: the 20
  the display fetches and one more that's never shown. That's 34,944 bytes plus the run-on below,
  where the original's two buffers took 56,576 bytes each.
- **A corkscrew.** The bitplane pointers move on 2 bytes for every 16 pixels scrolled. In an
  interleaved buffer each plane's line is a row of the corkscrew: the word that scrolls off the
  left of one becomes the hidden 21st word of the one before. Map column c, plane-row R, is
  always at buffer + 2c + 42R, the same place in all three buffers. The buffers grow 2 bytes a
  column (stage 1, the longest, needs 536).
- **Each frame**, into the buffer being drawn:
  1. Copy back, from the pristine buffer, what its list says: the BOBs it had two frames ago,
     and the tiles that changed while the other buffer was being drawn (or the whole buffer if
     the list overflowed).
  2. Compare the visible map, 21 x 13 cells, with a shadow of what the pristine buffer holds.
     A tile that differs (a new column, a tile animation, a destroyed block, a map patch) is
     drawn into the pristine buffer and this one, and goes on the other buffer's list. Level
     1's tile animations (the Blasters) run for the 20 visible columns, as `DrawMap` ran them.
     When the scroll moves on a column the shadow moves with it; any bigger jump (a restart)
     redraws everything.
- **Vertical scroll** (stage 3) with a **copper split**: map row m is always in the buffer's
  tile row m mod 13, so crossing a tile row draws just the new row. The screen starts at the
  buffer's line ScrollY mod 208. When that's more than 16 lines down the screen reaches the
  buffer's bottom, and the copper puts the bitplane pointers back to its top line. The engine's
  copper list jumps (through COP2LC) to a small list of the scroller's in place of its wait for
  line `$EC`, which does the split, then that wait, then jumps back (`SwapScreens` sets COP2LC
  again every frame). An object across the wrap is drawn as two blits.
  3. The game's BOBs, clipped to what is shown, each one onto this buffer's list.
- **Measured** (`tools/timing.py`, the same runs as the table in the TODO):

  | Stage | 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 |
  |---|---|---|---|---|---|---|---|---|
  | average frame before | 176K | 188K | 175K | 177K | 191K | 180K | 186K | 155K |
  | average frame now | 88K | 91K | 87K | 89K | 102K | 94K | 92K | 59K |
  | longest before | 258K | 240K | 286K | 305K | 242K | 228K | 345K | 180K |
  | longest now | 192K | 185K | 254K | 283K | 185K | 176K | 221K | 106K |
  | frames that fit 50 Hz, before | 6% | 4% | 2% | 4% | 1% | 2% | 1% | 4% |
  | frames that fit 50 Hz, now | 87% | 87% | 89% | 92% | 91% | 95% | 90% | 100% |

  A PAL frame is 142K cycles; the game draws a frame in two of them (25 Hz). No frame now needs
  more than two (stage 7 had 56, stage 4 6, stage 3 1).

Memory in play: the buffers end at `$4721E`, then the shadow and the three lists (2.8K) and
`TrimBob`'s table (2K); `$48540`–`$48BB9` (1.6K) is free. The top block is free up to `$7C000`, where the scroller's draw lists and variables
start (`$7C000`–`$7D9FF`, mostly in the byte loader's MFM buffer, which is only used while loading);
`build.py` prints it per stage (below, *Memory during play*).

`tools/screen_compare.py` checks what the display shows (through the copper list's bitplane
pointers) after every frame against the original's drawing code: all 8 stages the same for 2500
frames, stage 3's vertical and backward scrolling included. `tools/playthrough.py` runs the game
with its interrupts on the cycle-counted machine through deaths, continues, game overs, new
games and each stage clear into the next stage, checking at every vertical blank that the
copper's layout is the one in use.

## 50 Hz

The game still runs at 25 Hz: its logic, speeds and timings are the original's. In play the
display now gets a new picture every frame, as in NZS:

- During a game frame the BOBs aren't blitted. `DispClipBlit` puts each one on a draw list, with
  its place in the level (screen x + ScrollX) and a key: for an object, the object; for a shot,
  bullet, beam or laser, its caller with a0 and a3 (each caller has its slot in one of them),
  and a count for the parts one caller draws in a row (a beam's segments).
- At `FrameDone` (`DispFrameDone`) two pictures follow. First, the in-between one: each BOB half
  way, in the level, from where its key was drawn last game frame (a new one where it is). Then
  the game frame's own. The display flips every frame (`Flip50Hz`), so the game frame still
  takes two. The scroll moves one pixel a game frame and has no half step, so both pictures use
  the game frame's scroll. A BOB that stands still in the level stays with the background.
- Tiles are drawn only by the game frame, into the pristine buffer, so the tile animations (level
  1's Blasters) still run once a game frame. Both shown buffers copy the changes in.
- A picture's cost is timed by the beam. If the game frame ends with too little of the frame left
  for the in-between picture, there's only the game frame's own, held for two frames, as the
  original shows every picture. If an in-between picture is late after all, the game frame's own
  is drawn over it. The game stays at 25 game frames a second either way.
- **Cheaper drawing** (Dec 2026). The map scan compares the shown cells two at a time, a long
  compare in a `dbne` loop, and steps its row pointers on (16K a game frame down to about 5K).
  Draws are recorded where they are made, through a running pointer (`DispRecObj`,
  `DispRecBob`), instead of through a shared key and a `mulu`. `RenderMid` clips and blits each
  BOB itself, with no call or `movem` per BOB, and writes the restore rectangle in place. Every
  picture is the same as before, frame for frame. In `timing.py --fixed` (the same game whatever
  the timing) the busy stages went from 90.2/94.0/97.0% of PAL frames with a new picture
  (stages 3/5/7) to 95.7/98.2/99.7%, and the others stay at 100%. What is left on stage 3 is
  mostly blitter time (`tools/misses.py`): a busy picture is about 41K of BOB blits and 22K of
  restores, much of it the enemy bullets.
- **Run-ahead.** Once a game frame's own picture is drawn, the next game frame's logic starts at
  once, while that picture waits for its flip (`LoopWaitHook` lets the main loop go on in play;
  `DispFrameDone` waits for the flip before it draws). The picture is in the other buffer, and
  the logic only changes the pristine buffer, the draw lists and the game. Each buffer keeps the
  fine scroll it was drawn for (`B_CON`), as the logic changes `ScrollBplcon1` before the flip.
  A busy game frame now has most of a frame's head start, so its in-between picture still fits:
  new pictures in 96-100% of PAL frames on every stage (78-100% without), measured with
  `tools/timing.py` over 1000 game frames a stage. The logic is never more than one picture
  ahead, and the ship is a sprite moved in the VBL, so the controls are as quick as before.
- **A third shown buffer** (stages 2-8, at `$73534–$7BFFF` under the draw lists; stage 1 has no
  room). The pictures queue up in the shown buffers, round in turn: each is drawn as soon as a
  buffer is free (`WaitFree`) and shown when its step has passed since the last flip, 1 frame
  after an in-between picture or 2 after a game frame's own picture with none before it
  (`Queue`; `DispFrame` sets FrameReady for SwapScreens only then). An in-between picture is
  drawn only if it can be ready for its frame, the one after the last picture's (shown, or
  due). With three buffers a picture can be drawn a frame early, so a game frame too busy for
  its two PAL frames borrows time from lighter ones. `ThreeBufs` says which stages have it, and
  `build.py` checks that those levels end below it. `timing.py --fixed`, 1000 game frames, PAL
  frames with a new picture, stages 3/5/7: 95.7/98.2/99.7% -> 97.0/99.75/100%, the rest 100%.
  What stage 3 still misses is a stretch of about 60 frames where each picture has about 40
  large BOBs: the blitter alone needs more than two PAL frames a game frame there, so the game
  slows to about 17 game frames a second, as it did before.
- **Cheaper collisions** (Dec 2026). Each object was tested against all 14 shot slots and all 8
  laser segments, used or not, through `BoxTest`. `FastHitByShots` and `FastHitByLasers` (in
  the engine's spare bytes at its end, jumped to from `HitByShots` and `HitByLasers`) list the
  ones in use once a game frame (`LoopWaitHook` clears `HBS_OK`/`HBL_OK`) and test only those,
  `BoxTest` inline, in the same order; a hit goes on as before. The collisions went from about
  10% of the time on stages 1 and 5's busiest stretches to about 5.5%; PAL frames with a new
  picture there: stage 1's boss 87.2 -> 88.2%, stage 3's early stretch 88.8 -> 89.4%, stage
  5's 96.7 -> 97.0%. `level_run.py`: every level the same as the original for 2500 frames.
  Not quite the original's word for word: the original's loop goes wrong after a shot hits a
  power-up carrier that survives it (`ObjDamage` releases the power-up, a new object, which
  leaves the loop's `a1` elsewhere; in the emulator on stage 3, odd: a 68000 takes an address
  error); `FastHitByShots` takes each shot from its list, so it carries on as it should.
- **Cheaper enemy bullets and object draws** (Dec 2026). In stage 3's thickest stretches the
  16 enemy bullets took about 21K cycles of a game frame, about 1.3K each, most of it in calls:
  `GetMapCell`, `BoxTest` for the ship, the Force and the Bits, and `BlitBob`'s way through
  `BlitBobClip` to `DispRecBob`. In play `UpdateEnemyBullets` jumps to the scroller's
  `FastBullets` (`DJ_BULLETS`): the boxes worked out once a game frame (each test one unsigned
  compare an axis), the map cell looked up inline, each bullet put on the draw list directly.
  (The ship and the Bits move in the VBL: a VBL during the loop now reaches its bullets after
  the loop, as if it had come a little later.) And an object's draw (`DrawObjClip`) goes
  straight to `DispRecObj` in play, which does its tests too. Stage 3: game frames without an
  in-between picture 22 -> 11 of 990 (`misses.py`), PAL frames with a new picture 97.0 ->
  97.7%; the others 100%. `logic_check.py` checks `FastBullets` against the original's
  routine, and both builds were compared frame by frame (the draw lists and the game) over
  2000 frames of every stage.
- **Cheaper Force and ship collisions** (Dec 2026). `HitByForceOrShip` worked out the Force's
  box and the ship's for every object, then two `BoxTest` calls. In play it jumps to the
  scroller's `FastForceOrShip` (`DJ_FORCESHIP`): the boxes worked out once (`FC_*`), and again
  at each game frame and whenever an interrupt has run since (the VBL moves the ship, the copper
  interrupt the Force: `VblCountLo`, `CoperCount`), so each object meets them as the original
  would; `BoxTest`'s tests inline, the same. A touch goes on as before (`ObjDamage`, or on at
  `ForceShipHit` in the engine). Stage 3: 11 -> 9 game frames without an in-between picture,
  97.8% of PAL frames with a new picture. `logic_check.py` checks it against the original on
  20000 random boxes too (in the level runs nothing touches the ship, which stands still).
- **Blank rows left out of the blits** (Dec 2026). The objects are drawn as one cookie-cut blit
  each (the mask, the graphics and the background, interleaved: all four planes at once), so
  the blitter does all it can for a BOB; but the objects' frames have blank rows at the top
  and bottom (stage 3's most drawn, 23 rows, has 10), which the blit covers for nothing. The
  render's `TrimBob` leaves them out, and so the rectangle `Bring` puts back shrinks too: each
  frame's mask looked at once and kept in `TRIM_TAB` (128 entries at `$47D40`, free in play,
  emptied for each level; a blit of the shift word only, as some objects make, left as it is).
  On every stage (the objects' blits over 2000 game frames): stage 1 10.4% less, 2 5.9%, 3
  20.5%, 4 12.8%, 5 12.7%, 6 3.8%, 7 9.1%, 8 8.5%. The blits 9-20% less over stages 1, 3, 5 and 7, twice a game frame
  (no blank columns: the frames are as narrow as they can be). The same pictures
  (`screen_compare.py`). Stage 3: 9 -> 3 game frames without an in-between picture, 98.4% of
  PAL frames with a new picture.
- **The last of them** (4 Dec 2026). `TrimBob`'s look-up went inline into the render (the table
  first; `TrimBob` itself only for a frame not seen yet): its cost 2.7% -> 2.0% of stage 7's
  time. The map scan compares the map's words as they are (`cmpm`, 30 cycles a pair against
  44): `SHADOW` holds each cell's word as it was drawn, and `Cell` sorts out a cell whose flags
  only changed (a hit: into `SHADOW`, not drawn) from one whose tile changed; an animated cell
  keeps the tile it showed (bit 14 clear), so it still never matches. The scan 3.1% -> 2.5%; the
  same pictures on all eight stages (`screen_compare.py`, 1200 frames each). Not done, as not
  worth it: `DirectionTo` (0.7%; its one `divu` would become up to five multiplies, and its
  overflow case is used), `HitByMissiles` and `HitByBits` (0.1-0.3% each).
- Room for these: the draw lists and the scroller moved 1K down (`DRAW_LISTS` `$7C000`,
  `DISP_ORG` `$7DA00`); the scroller reaches its own variables PC-relative and the engine's
  with short addresses, and its branches are short where they can be.
- The ship, Bits and Force are sprites, moved every VBL as before. In play the ship gets its
  update every VBL even when there's no flip.
- **The enemy bullets as hardware sprites** (Dec 2026; `sprite bullets` on the options page, on
  by default). All eight channels are the Force's (SPR0-3), the ship's and the Bits' (SPR4-7),
  so a bullet goes in a pair above or below them, as an attached pair in sprite colours 25-27.
  Each sprite's data is laid out once: 4 bullet slots (the bullet's 6 lines already in them),
  the engine's own, 4 slots more and an end. The copper interrupt's ship and Bits part moved to
  `resident.s` (`SpriteHook`), which puts them in the middle of those slots in play (the
  original's buffers otherwise); the Force's frame is copied in when it changes. Drawing a
  picture, a bullet takes a pair whose lines are free of the engine's and the other bullets'
  (`SprBullet`, 8-pixel margin) and isn't blitted; each frame only the control words of the
  shown picture's bullets are written, the copper pointed at the first slot used and the first
  unused one after made the end (`SprBuild`). A Bit not owned is put next to the ship, out of
  the way; with no sprite bullets the work is skipped. A bullet level with the ship, the Force
  or the Bits is still a BOB. The lists and line maps are in the engine's sprite buffers
  (`$490A2`), unused while ours are. `timing.py --fixed`, PAL frames with a new picture, off ->
  on: stage 3's early stretch 87.2 -> 88.8%, stage 5's busiest 95.7 -> 96.7%; up to 5 more
  pictures in 100 frames where the bullets are thick, about the same elsewhere. On the
  machine, where the display's DMA slows the blitter, it should gain more.
- **A level's loop** (level 5's boss: ScrollX from `$BC0` back to `$B40`, the map's columns
  repeating) is carried on in the buffers: their column goes on to the right (ScrollX +
  `LoopShift`) and only the new column is drawn, not the whole screen again, for 10 loops (the
  run-on stage 1 needs); then the screen is drawn whole once, the last picture held a frame.
  The draws are placed with the scroll they were made at (`DrawSX`), as the loop happens after
  them. A whole buffer's copy (after a full redraw) is 9 blits of 94 rows: in one, with
  BLTPRI on, the copper interrupt waited past the next frame's start and the frame was black.
- A BOB that is new since the last game frame (a shot just fired, a laser's newest segment) isn't
  in the in-between picture. It didn't exist half a game frame ago. A match must be within 32
  pixels (`MID_NEAR`), else the search goes on (the enemy bullets and `ObjAnimDraw`'s objects
  share keys); one with only far matches is drawn where it is. The keys must name the thing
  itself: each `BlitBob` caller has its slot in a0, except the enemy bullets (a3). The
  reflecting laser's a3 is the bounce of the segment before, so with a3 in the key a segment
  lost its match at every bounce and was drawn a step ahead of its neighbours, a double image.
- The red crystal's helix (`UpdateAntiAirLaser`) is held in the in-between picture: where it was,
  with the last game frame's graphics. Its six frames are its phase, which has no half way, and
  moved half way with the new frame the twist shows at two places in a row: two helices.
- A new column is the hidden 21st one, and it isn't shown for 16 game frames. So its 13 tiles are
  drawn 2 a game frame (`HIDDEN_TILES`), instead of all at once every 16 game frames. If the scroll
  gets there first (a jump), what's left is drawn as any shown tile is.

**The raster-time disk.** `tools/build.py --raster` builds `build/rtype_raster.adf`, where in play
the background colour shows what the CPU is doing: red the game's logic, yellow the map scan and
its new tiles, green the in-between picture, blue the game frame's own picture, black waiting.
The copper's COLOR00 write is turned off meanwhile, so a colour carries on past the top of the
frame. CI attaches it as **R-Type-enhanced-raster-adf**.

Measured (`tools/timing.py --fixed`, Dec 2026): a new picture in 98-100% of the PAL frames over
each stage (stage 3 98.4%, the others 100%); in the busiest stretches, before the cheaper enemy
bullets, stage 1's boss 88.2%, stage 3's early stretch 89.4% and stage 5's 97.0% (the
stage-clear screens, which count the bonus at their own pace, left out).
The game stays at 25 game frames a second, slowing only where the original does (stage 3).

`tools/screen_compare.py` compares each game frame's own picture with the original's, as before;
the in-between ones exist only here (`on_mid` in `screen.py` shows them).

## Clipped BOBs

The original draws every moving thing (objects, shots, bullets, the beam, the lasers) with no
clipping: its screen buffers have a 48-pixel margin either side and 32 lines above and below.
`src/display.s` (in the resident file) replaces the two drawing routines, `ObjAnimDraw`'s blit
and `BlitBob`, with ones that clip each blit to what is on the screen, plus the one word either
side that the blitter's shift needs. On the title and text screens it clips to the
original's buffers; in play the scroller (above) clips to its own.

Clipping also fixes an original bug. An object partly above the top of the buffer, or below its
bottom, took its line from past the end of the line table, so it was drawn somewhere else in
memory: through the `$6000` graphics block on a 512K machine (the address wraps at `$80000`),
and over whatever is above 512K on a bigger one, which in the enhanced version can be the file
cache. Stage 1 does it 16 times in its first 2500 frames, stage 4 4 times, stage 7 16 times. Such an
object now shows the part of it that's on the screen.

`tools/screen_compare.py` runs each level twice, with the original drawing code put back and
with the new, and compares what is on the screen after every frame. In the run with the original
code the line comes from y itself and the writes outside the buffer are left out, as if the
buffer had no edges. All 8 levels are the same for 2500 frames. CI runs 1000 frames of stage 1.

## The levels against the original

`tools/level_run.py` runs each level in the emulator twice on the same engine: once from the
original files (part A at `$4A2E4`, part B at `$4D300`), once from the enhanced level file.
The ship is invincible and the level scrolls to its boss. After every frame it compares all of
memory: the engine's variables, the 41 objects, the level's own variables, the map as the
level changes it, the tiles, the wave list. A long that differs passes only when it is a
pointer into the level that points at the same thing in both layouts. It also stops on any
read past the end of the original's part A, into the zeros that the enhanced file leaves out
(level 7's Sonar did that: its muzzle table now has the zeros it read). All 8 levels are the
same for 5690 frames, each scrolled to its boss. CI runs 2500 frames of each. The emulator's
addresses are 32 bits, like a 68020's, which is how the level 8 pointer above was found.

## The title menu and the cheats

The title now types **`start game`** and **`options`** where "press fire to start" was. Up and
down choose, fire selects. A press keeps the title up for another 200 frames. Any press on the
credits, the high-score table or the title on its way puts the finished title and its menu up
at once (fire no longer starts a game from there). `TitleNow` (`menu.s`) runs the R-TYPE
letters' 170 or so steps without drawing them, draws them once, copies that screen to the shown
one, prints the text without the typing delay and does the wipe, all in one frame (about a
seventh of a second on an A500). Fire while the credits or the table are still being typed out
does the same (`MenuTypeFire`, through `MJ_TYPEFIRE` from the typing's fire test, leaving the
typing as the original left it for a game). Fire while the title's own text is typed finishes
the typing at once.

**Options** (no time-out; up / down choose, left / right or fire change):

| Item | Values | |
|---|---|---|
| `infinite lives` | off / on | no life lost when the ship dies |
| `invincibility` | off / on | nothing kills the ship: enemies, bullets and walls pass through it |
| `start stage` | 1–8 | the stage a new game starts at |
| `full weapons` | off / blue / red / yellow | every new ship (stage start, after a death) gets the Force at full strength with that crystal's laser, both Bits and the homing missiles |
| `stage skip key n` | off / on | N in play ends the stage, as killing the boss does (not on stage 8) |
| `sprite bullets` | on / off | the enemy bullets as hardware sprites (not a cheat) |
| `bits stop bullets` | on / off | the Bits stop the enemy bullets, as in the arcade (the Amiga original's let them through); not a cheat |
| `balanced collisions` | on / off | the ship hits the scenery at two points on its nose, 4 lines in either way (the original's one point: 6 lines into a floor, 5 into a ceiling); the red laser's front end hits the map at its top and bottom too (lines 4 and 25 of its 30), and when just fired the cells between the ship and its front end; the Force at its box's four corners too (the original: one point and the cell next in its way - docked, the one below). The extra points only hit or clear cells: the laser and the Force stop and move as before. Not a cheat |
| `sound effect` | 00–13 | fire plays it |
| `exit` | | back to the title (fire) |

The title says `cheats on` (instead of `freeplay`) when any cheat is on, and a game played with any of
them on, a later start stage included, doesn't go into the high-score table. The settings last
until the machine is reset. The original's hidden trainer (`sumita.` as a high-score name)
still works and still shows `trainer`.

**Where the code is.** The engine is full (its spare disk-code space went on the cheats, and its
padding before `$5DE4` on `FastHitByShots`/`FastHitByLasers`; 8 bytes are left) and nothing in
it may move, because the level files call it at fixed addresses. So the menu, the cheats and
the hooks are files of their own, split so that the top of memory is free during play:

- `src/resident.s` (1.4K, full to 20 bytes) is what a game needs: the hooks and the settings.
  Stage 2 loads it once to `RES_ORG` (`$49D48`), the gap between the object table and the level
  file at `$4A2E4` (`RES_LIMIT`), which nothing else uses. Engine symbols below `$8000` are
  reached with short addresses, its own variables PC-relative where the 68000 allows.
- `src/scroller.s` (6.6K, to 332 bytes below the sprite data at `SPRBUF`; 228 in the raster build) is the display in play, and the
  code only play needs (the sprite bullets, `LaserMap`, `ForceMap`, `FastBullets`, `FastForceOrShip`): loaded with each level.
- `src/menu.s` (about 2K) is the title menu, only needed on the title. The engine's
  `LoadShared` (now `LoadTitle` in `resident.s`) loads it with the title file every time the
  title starts, to `MENU_ORG` (`$7F600`), at the top of memory (`MENU_LIMIT`).

Both are assembled after the engine, against its symbols (`build/game_syms.i`, written by
`build.py` from the listings: the engine's for `resident.s`, both for `menu.s`). The engine
reaches them through jump tables at `RES_ORG` and `MENU_ORG` (`MJ_*` in `files.i`). Each hook in
`game.s` replaces instructions of the same size, marked `(enhanced: ...)`:

| Hook | In place of | What it does |
|---|---|---|
| `MJ_FRAME` | `TitleLoop`'s fire test | the menu, every title frame; Z set starts the game |
| `MJ_TITLETEXT` | `St_TitleText`'s `lea TitleTextList,a4` | the title's text with the menu |
| `MJ_PRINTFIRE` | `PrintString`'s fire test | fire speeds the typing up instead of leaving the title |
| `MJ_NEWGAME` | `NewGame`'s `move.l #LevelTable,LevelTablePtr` | the start stage; notes whether the game has cheats |
| `MJ_LOSELIFE` | `ShipRespawn`'s `subq.w #1,Lives` | infinite lives |
| `MJ_SHIPHIT` | the three `st.b ShipHit` (an enemy or bullet, a solid map cell, the ship touching a non-power-up) | invincibility |
| `MJ_POOLPOP`, `MJ_INSERT` | `ObjPoolPop`, `ObjInsert` | a fix: with all 41 objects in use the original put one on the active list twice and hung (invincibility, enemies left alive); now a spare object that is never on a list |
| `MJ_WEAPONS` | the end of `ResetShipWeapons` | full weapons, when called from `SpawnShip` (`SpawnShipArmed`) |
| `MJ_SCORE` | `St_HighScore`'s `move.l Score,d0` | 0 after a game with cheats, so it gets no place |
| `MJ_LOADTITLE` | `LoadShared` | the title file, then the title menu |
| `MJ_LOOPWAIT` | `MainLoop`'s `tst.b FrameReady` | run-ahead in play; a new game frame for the collision lists (`HBS_OK`, `HBL_OK`) |
| `MJ_SPRITES` | the end of `CopperInt` (the ship and Bits sprites, its `movem`/`rte`) | `SpriteHook`: the same at the addresses it is given; in play then `DJ_SPRITES` (the Force's corners, the sprite bullets) |
| `MJ_SHIELD` | `UpdateEnemyBullets`' Force `bsr BoxTest` and `movem` | `BulletShield`: the Force's test, then the Bits' (bits stop bullets); in play `FastBullets` does these itself |
| `MJ_SHIPMAP` | `ShipHitsMap`'s `addq.w #6,d1`, `bsr GetMapCell` | `ShipMapHook`: the nose's one point, or two (balanced collisions) |
| `MJ_LASERMAP` | `UpdateAntiAirLaser`'s `add.w #$E,d1`, `move.w d6,d0` | `LaserMapHook`: in play the scroller's `LaserMap` (balanced collisions) |
| `DJ_REFLECT` | `UpdateLasers`' `btst #6,(a1)`, `beq` (the blue laser's next solid cell) | the scroller's `ReflectHit`: a Blaster's right half is hit too (balanced collisions) |

Two more, within the engine itself: `HitByShots` and `HitByLasers` jump to `FastHitByShots`
and `FastHitByLasers`, in the engine's spare bytes before `$5DE4` (*Cheaper collisions*, above).
And `UpdateEnemyBullets` and `HitByForceOrShip` jump straight to the scroller's `DJ_BULLETS`
(`FastBullets`) and `DJ_FORCESHIP` (`FastForceOrShip`), which run the original if `DispMode`
is clear: the scroller is loaded with each level, before any game frame.
The scroller's hooks (the draw lists, the map scan, the bitplanes, the frame) go through
`DJ_*` (`files.i`), the scroller's jump table, while `DispMode` is set.

`CheatFlags` (one bit per cheat, `CHEATB_*` in `files.i`) and the N key's code (`CheatKeys`,
called from Level2Int in place of its `cmp.b #$19,d0` for P) stay in the engine's spare disk
space (`src/cheats.s`).

## Arcade-style options

Three options on the options page change how the game plays, towards the arcade's. They are
on by default; turned off, the game is the Amiga original's (`level_run.py` and the screen
comparisons run with them off). They aren't cheats: a game with them goes into the high scores.

- **`bits stop bullets`** (`BitsShield`). The original tests an enemy bullet against the map, the
  ship and the Force only, so bullets go through the Bits; in the arcade the Bits stop them.
  `UpdateEnemyBullets`' Force test goes through `MJ_SHIELD` (`BulletShield`): the Force's
  `BoxTest` as before, then each owned Bit's (its hit position, 7 pixels either side, as
  `HitByBits` uses against objects). A hit breaks the bullet up, as on the Force.
- **`balanced collisions`** (`Balanced`), the scenery:
  - *The ship* tests one point against the map, the nose's line 6 of its 14 (its pixels are on
    lines 1-12; the map lines up with the drawn scenery exactly): it went 6 lines into a floor,
    its wide underside showing, and 5 into a ceiling, where only the cockpit is. Now two points
    on the nose, lines 5 and 8: 4 lines either way (`ShipMapHook`, `MJ_SHIPMAP`).
  - *The red laser* (the helix, 30 lines) tests its front end's middle only: it went over the
    cells its top and bottom crossed (a stage 4 trail row, a ceiling turret above the ship's
    reach), and it starts 62 pixels past the ship, so the cells right in front of the ship were
    never tested. Now its front end's lines 4 and 25 too, and in the frame it is fired the three
    columns behind its front end, to the ship (`LaserMap`, through `MJ_LASERMAP`).
  - *The Force* touches the cell at one point of it and the next in its way (docked, that cell
    and the one below): it went further into the cells below its point than above, and left
    those its edges crossed. Now each frame the four corners of its box (`ForceHitbox`) too
    (`ForceMap`, in the copper interrupt after `UpdateForce`).
  - *The blue reflect laser* (5 Dec 2026): it is stopped and does damage at an animated cell
    (bit 14) and bounces off any other solid one. But a Blaster (level 1's guns in the ceiling
    and floor) is two cells, only the left one animated, and its routine takes a hit on either:
    a blue laser into its right half bounced off doing nothing, so one hit in the middle killed
    it or not by a pixel or two. Now a solid cell with an animated one to its left is hit too
    (`ReflectHit`, `DJ_REFLECT`, in place of `UpdateLasers`' test).
  - The extra points only hit a cell (the map's hit bit, which the blaster turrets take) or clear
    a destructible one (`TouchCell`): the laser still ends, and the Force still stops and moves,
    only as the original's did.

## Memory during play (512K chip)

| Address | Contents |
|---|---|
| `$00000–$000A3` | 68000 vectors |
| `$000A4–$05DE3` | the engine (code, variables, stack, disk code, file table; `FastHitByShots`/`FastHitByLasers` in its padding at `$5CD8`) |
| `$05DE4–$05FFF` | the collision lists (`FastHitByShots`, `FastHitByLasers`: the shots and laser segments in use, made once a game frame); the rest free |
| `$06000–$2D1B9` | the `$6000` graphics block (its last 950 bytes lie under screen A) |
| `$2D1BA–$48BB9` | the original's screens A and B; in play the scroller's three buffers (`$2D1BA–$4721D`), `SHADOW`, the three rectangle lists (to `$47D3F`) and `TrimBob`'s table (`TRIM_TAB`, to `$4853F`), the rest unused |
| `$48BBA–$490A1` | line-offset tables |
| `$490A2–$49359` | sprite buffers, Bit trail buffers (in play with the sprite bullets, their lists and line maps to `$492D9`) |
| `$4935A–$49D47` | the object table: 41 objects (see `InitObjects`) |
| `$49D48–` | `resident.s` (cheats), up to `$4A2E3` |
| `$4A2E4–` | the level: part A, then part B (level 4 also copies its map just past its end, 4.4K) |
| up to `$7C3FF` | **free**: one block (on stages 2-8 up to `$73933`) |
| `$73534–$7BFFF` | in play on stages 2-8: the third shown buffer (`THIRD`, `ThreeBufs` in `scroller.s`) |
| `$7C000–$7D9FF` | in play: the two draw lists, the in-between picture's list, the copper's detour and the scroller's variables (from `$7C400` the MFM buffer's place, used only while loading) |
| `$7DA00–$7FFFF` | in play: the scroller (`scroller.s`, to `$7F3FB`) and the sprite bullets' sprite data (`SPRBUF`, `$7F548`); loaded to `$79A00` with each level and copied up. On the title: the MFM buffer's end, the high scores' buffer (`$7F400`), the title menu (`$7F600`) |

Free above each level in play, up to the draw lists on stage 1 and up to the third buffer on
the others (`build.py` prints it):

| Stage | 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 |
|---|---|---|---|---|---|---|---|---|
| from | `$78639` | `$7070A` | `$6ED70` | `$6E772` | `$66B1E` | `$63140` | `$6FC3B` | `$65E20` |
| free | 14.4K | 11.5K | 17.9K | 19.4K | 50.5K | 65.0K | 14.2K | 53.8K |

On the title the top block holds the title music, the high-score save buffers, the byte
loader's MFM buffer (`$7C400–$7F3FF`, while loading) and the title menu (`$7F600`). In play the
scroller (loaded with each level) takes `$7DA00` and its draw lists the MFM buffer's place; they
are only needed in play, and the MFM buffer is used again when the next stage loads, so the
scroller sets them all up again at each level's start (`DispEnter`). The rest is free.

## The test

`tools/test_disk.py` runs the real 68000 code in Unicorn, against the disk that was built. The
drive is `tools/floppy.py` (from the GnG enhanced project), extended so that a write DMA is
decoded back into the disk image with its MFM and checksums checked. It runs:
- what Kickstart checks before it runs the bootblock (`DOS\0`, the checksum)
- the bootblock, with exec's calls stubbed, booting from DF0 and from DF1: its read stays within
  `$6EFA0`–`$7A7A0`
- stage 2 unpacking the title picture, and its VBL handler leaving DSKBLK pending
- stage 2's three loads, each unpacked in place with stage 2 intact
- every file through the engine's `LoadFile`, without and with extra memory (the second loads
  must come from the cache, with no disk reads)
- `LoadLevel` for all 8 levels: one load each, parts A and B together
- the N key through Level2Int: the stage skip, the cases where it must do nothing, and P still
  pausing
- reading the high scores, saving a changed table (only its block may change on the track),
  reading it back (the OFS block stays valid), and checking that a damaged block is ignored

It doesn't run stage 2's display or the game itself: that is for WinUAE.

`tools/test_menu.py` runs the title sequence itself (the engine, the graphics and the title file
in memory, the menu and the cheats at `MENU_ORG` and `RES_ORG`) with `tools/screen.py`: a small emulated Amiga with the
blitter (the title letters are BOBs), the frame swap done in Python, and the joystick. It
checks the title's menu, the time-out, presses on the credits, typing cut short by fire, every
item on the options page, each cheat's hook, and that nothing on the title writes over
`resident.s`. A press on the credits, the high scores or the arriving title, and fire while
the credits or the table are typed, must give both screens byte for byte as the title reached
the usual way. (That check found the 41st object at `$49D0A`.) `--png DIR` saves the title and options screens.

`tools/level_run.py` (above, *The levels against the original*) runs every level from the
original files and from the enhanced ones side by side; CI runs 2500 frames of each. It turns
the sprite bullets and the arcade-style options off, as they change the game or the playfield.

`tools/logic_check.py` checks the faster logic against the original's: each level twice from the
same files, one with the engine's original instructions put back where it jumps to a faster
routine (`FastBullets`, `FastHitByLasers`, `FastForceOrShip`), comparing all of the game's
memory and the draw lists every frame; with the options off, then with the Bits stopping
bullets and full weapons. CI runs 2500 frames of each level. As nothing touches the ship
there, `HitByForceOrShip` is also run both ways on 20000 random boxes for the Force, the ship
and an object (two machines: the emulator keeps code it has translated, so one can't have its
bytes swapped).

`tools/screen_compare.py` runs a level with the scroller and with the original's drawing code
side by side and compares the picture shown, through the copper list (CI: stage 1 for 1000
frames, stage 3 with its vertical scroll for 600, stage 5 to 3050 frames, through its boss's
first loop). `tools/playthrough.py` plays through deaths,
game overs and stage clears and checks that each screen gets the right layout (the scroller on in
play, the original's on the text screens) and that the copper list is patched and restored.

`tools/timing.py` runs the levels on a cycle-counted 68000 (Musashi) inside a PAL frame: the
game's interrupts at the vertical blank and the copper line, each blit's time with BLTPRI holding
the CPU off the bus. It prints how long the game frames take, how many PAL frames get a new
picture, and each routine's share. The figures are in `../original/docs/TODO.md` (*Display and
drawing speed-ups*, *More 50 Hz*): the original's full background redraw was 90% of a PAL frame
on its own; now 97-100% of PAL frames get a new picture. `tools/picture.py` runs the same
machine with real blits and renders each picture as it is shown, to check by eye (the red
helix's fix was found this way).

## Checked in WinUAE and on the machines

- Played through on an A500 and an A1200 (Dec 2026) with the scroller and 50 Hz; the red helix
  fix and the title's fire button checked on the machine.
- Dec 2026, on the machine: the sprite bullets; level 5's boss loop (no jump, no missed picture,
  no black frame at the buffers' reset); the cheaper collisions; the Bits stopping bullets; the
  balanced collisions (the ship, the red laser on stage 4's trails and stage 1's ceiling
  turrets, the Force).
- Dec 2026: the cheaper enemy bullets and object draws (`FastBullets`, the scroller 512 bytes
  lower), both the normal and the raster disk, run through in WinUAE with no problems.
- 5 Dec 2026, in WinUAE on an A500, an A500 with 512K more and an A1200 with 2MB chip, both
  disks: the last optimisations (`FastForceOrShip`, `TrimBob`, the map scan's raw compares,
  the scroller 1K lower) with no problems, and the blue laser's fix (a Blaster's right half).

- Boots from DF0 on Kickstart 1.3; all 8 stages load (using the stage skip); the high scores
  save and load back.
- The title menu, every option and cheat; the whole game played through with invincibility.
- The file cache: A500 with 512K + 512K slow RAM, A500 with 1MB chip and with 512K only
  (Kickstart 1.2 and 1.3), and the A1200 (in chip memory above 512K).
- The A1200 (68020): played through to the end, level 8's boss included.

## Still to check

- The raster disk on the busy stages (3, 5 and 7), with the sprite bullets on and off, to see how
  much 50 Hz there is with the display's own DMA, which `timing.py` leaves out.
- Booting from DF1 with Kickstart 2.0+ (WinUAE).
