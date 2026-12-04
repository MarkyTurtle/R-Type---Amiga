"""Run a level in the emulator (screen.py's small Amiga) from LoadLevel, two ways side by side,
on the same (enhanced) engine:
  - 'orig': the original files, part A at $4A2E4 and part B unpacked at $4D300;
  - 'enh':  the enhanced level file (build/levelN.bin: A and B assembled together, B straight
            after A, without the tiles nothing shows);
and compare, every frame, all of memory: the engine's variables, the object table, the
level's own variables, the map, the tiles, the waves.  A long that differs passes only if it
is a pointer into the level that points at the same thing in both layouts (orig -> enh through
level B's labels).  So any difference in the enemies, their paths, the wave triggers, the map
or the tiles shows up, with where and when.

The ship is invincible (the cheat) so that it lives through the level; the scroll runs to the
boss.  Not emulated: interrupts (the ship stays where it starts), sprites, sound.

    python3 enhanced/tools/level_run.py [levels] [--frames N] [--png]

(The emulator's addresses are 32 bits, as a 68020's are: a pointer with flags in its top
byte, which a 68000 ignores, faults here.  That is how level 8's was found.)
"""
import os, re, sys, struct, subprocess, bisect
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from unicorn import UC_HOOK_MEM_WRITE, UC_HOOK_MEM_READ
from unicorn.m68k_const import UC_M68K_REG_A7, UC_M68K_REG_PC
from screen import Title, syms, BUILD, FILES, HERE

ROOT = os.path.dirname(os.path.dirname(HERE))
LEVELS = os.path.join(ROOT, 'original', 'src', 'levels')
LEVEL_A, LEVEL_B = 0x4A2E4, 0x4D300
RES_ORG = 0x49D48
from screen import layout
DISP_ORG = layout()['DISP_ORG']
CHEAT_INVINCIBLE = 4


def b_labels(n):
    """level B's labels at their original addresses (levelN_b.s assembled on its own)"""
    vasm = os.environ.get('VASM', 'vasmm68k_mot')
    lst = os.path.join(BUILD, 'level%d_b_orig.lst' % n)
    subprocess.run([vasm, '-Fbin', '-m68000', '-no-opt', '-quiet', '-I', LEVELS, '-I',
                    os.path.join(ROOT, 'original', 'files'), '-L', lst, '-o', os.devnull,
                    os.path.join(LEVELS, 'level%d_b.s' % n)], check=True)
    return syms(lst)


class Level(Title):
    def __init__(self, n, kind):
        super().__init__()
        self.n, self.kind = n, kind
        u, g = self.u, self.g
        u.mem_write(RES_ORG, open(os.path.join(BUILD, 'resident.bin'), 'rb').read())
        # the enemy bullets blitted, as the original's (as sprites they are not in the
        # playfield the runs compare)
        u.mem_write(syms('resident.bin.lst')['SpriteBullets'], b'\x00')
        # and the Bits don't stop them (the original's way)
        u.mem_write(syms('resident.bin.lst')['BitsShield'], b'\x00')
        # and the ship hits the scenery at the original's one point
        u.mem_write(syms('resident.bin.lst')['ShipBox'], b'\x00')
        # and the red laser hits the map at its middle only
        u.mem_write(syms('resident.bin.lst')['LaserFull'], b'\x00')
        disp = open(os.path.join(BUILD, 'display.bin'), 'rb').read()
        u.mem_write(DISP_ORG, disp)
        u.mem_write(layout()['DISP_LOAD'], disp)    # (LoadDisplay copies it up from there)
        d = syms('display.bin.lst')
        self.swap_point(d['WaitFree'])          # (the scroller's waits for a flip)
        self.swap_point(d['DispDrain'])
        if kind == 'enh':
            data = open(os.path.join(BUILD, 'level%d.bin' % n), 'rb').read()
            u.mem_write(LEVEL_A, data)
            self.end = LEVEL_A + len(data)
        else:
            a = open(os.path.join(FILES, 'level%d_a_4a2e4.bin' % n), 'rb').read()
            b = open(os.path.join(FILES, 'level%d_b_4d300.bin' % n), 'rb').read()
            u.mem_write(LEVEL_A, a[:LEVEL_B - LEVEL_A])
            u.mem_write(LEVEL_B, b)
            self.end = LEVEL_B + len(b)
            if n == 8:      # the enhanced fix (level8.s, ENHANCED), here too: this emulator's
                k = a.index(bytes.fromhex('2E1C0807001E'))          # addresses are 32 bits
                self.w16(LEVEL_A + k + 2, 0x0887)                   # btst -> bclr #30,d7
        lt = g['LoadTracksCached']                              # the files are in memory already
        self.w16(lt, 0x7000); self.w16(lt + 2, 0x4E75)          # moveq #0,d0; rts
        self.w32(g['LevelTablePtr'], g['LevelTable'] + 10 * (n - 1))
        self.w8(g['Level'], n - 1)
        self.w16(g['Lives'], 3)
        self.w8(g['CheatFlags'], CHEAT_INVINCIBLE)
        self.waits = {g['MainLoop']}
        self.tiles, self.map = self.r32(0x4A310), self.r32(0x4A30C)
        self.rowbytes = self.r16(g['LevelTable'] + 10 * (n - 1) + 8)
        self.tilewrites = []
        def wr(uc, acc, addr, size, value, ud):
            if len(self.tilewrites) < 50:
                self.tilewrites.append((self.frame, uc.reg_read(UC_M68K_REG_PC), addr, size, value))
        u.hook_add(UC_HOOK_MEM_WRITE, wr, begin=self.tiles, end=self.map - 1)
        self.pc = g['LoadLevel']
        u.reg_write(UC_M68K_REG_A7, 0x466E)

    def step(self):
        """one frame -> False if it didn't get back to the main loop"""
        f = self.frame
        self.left = 1
        for _ in range(5):
            self.u.emu_start(self.pc, 0xFFFFFF, count=20_000_000)
            if self.frame != f:
                return True
            self.pc = self.u.reg_read(UC_M68K_REG_PC)
        return False

    def blit(self, size):           # (only the screen: nothing the game reads back)
        if self.drawing:
            super().blit(size)
    drawing = False


class Pair:
    def __init__(self, n):
        self.n = n
        self.o, self.e = Level(n, 'orig'), Level(n, 'enh')
        es = syms('level%d.bin.lst' % n)
        bo = b_labels(n)
        # level B: (orig address, enh address, length) for each labelled block
        names = sorted((a, k) for k, a in bo.items() if k in es and a >= LEVEL_B)
        self.blocks = []
        for i, (a, k) in enumerate(names):
            nxt = names[i + 1][0] if i + 1 < len(names) else self.o.end
            enxt = es[names[i + 1][1]] if i + 1 < len(names) else self.e.end
            self.blocks.append((a, es[k], min(nxt - a, enxt - es[k])))
        self.starts = [b[0] for b in self.blocks]
        self.aend = es['LevelAEnd']
        # the original's part A ends in padding (zeros) that the enhanced file leaves out:
        # level code that reads past its own data there reads level B's data instead
        self.padreads = {}
        def pad(uc, acc, addr, size, value, ud):
            pc = uc.reg_read(UC_M68K_REG_PC)
            self.padreads.setdefault(pc, (self.o.frame, addr))
        self.o.u.hook_add(UC_HOOK_MEM_READ, pad, begin=self.aend, end=LEVEL_B - 1)

    def o2e(self, v):
        """an original address -> the enhanced one (None: not in the level, or left out)"""
        if LEVEL_A <= v < self.aend:
            return v
        if self.o.end <= v < self.o.end + 0x4000:        # (level 4 copies its map here; and row pointers past it)
            return self.e.end + (v - self.o.end)
        if LEVEL_B <= v <= self.o.end:
            i = bisect.bisect_right(self.starts, v) - 1
            if i >= 0:
                a, e, ln = self.blocks[i]
                if v <= a + ln:
                    return e + (v - a)
        return None

    def regions(self):
        """(orig address, enh address, length) of everything to compare"""
        # (not the stack, $427E-$466D: what is left there below the stack pointer is stale,
        #  registers saved by earlier calls, and some hold half a pointer)
        r = [(0, 0, 0x427E), (0x466E, 0x466E, 0x2D1BA - 0x466E), (0x2D1BA + 2 * 0xDD00, 0x2D1BA + 2 * 0xDD00, LEVEL_A - 0x2D1BA - 2 * 0xDD00),
             (LEVEL_A, LEVEL_A, self.aend - LEVEL_A)]
        if self.n == 4:                                   # its map's copy after the file
            r.append((self.o.end, self.e.end, 4472))
        return r + self.blocks

    def diffs(self, limit=10):
        out = []
        for oa, ea, ln in self.regions():
            mo = np.frombuffer(bytes(self.o.u.mem_read(oa, ln)), np.uint8)
            me = np.frombuffer(bytes(self.e.u.mem_read(ea, ln)), np.uint8)
            idx = np.nonzero(mo != me)[0]
            covered = set()
            for i in idx:
                i = int(i)
                if i in covered:
                    continue
                ok = False
                for s in range(i - 3, i + 1):
                    if s < 0 or s + 4 > ln or (oa + s) & 1:
                        continue
                    vo = struct.unpack_from('>L', mo, s)[0]
                    ve = struct.unpack_from('>L', me, s)[0]
                    if vo != ve and self.o2e(vo) == ve:
                        covered.update(range(s, s + 4)); ok = True; break
                if not ok:
                    out.append((oa + i, ea + i, int(mo[i]), int(me[i])))
                    if len(out) >= limit:
                        return out
        return out


def name_of(g, addr):
    best = None
    for k, a in g.items():
        if a <= addr and (best is None or a > best[1]):
            best = (k, a)
    return '%s+$%X' % (best[0], addr - best[1]) if best else '$%X' % addr


def run(n, frames, png=False):
    p = Pair(n)
    o, e = p.o, p.e
    first = None
    for f in range(frames):
        so, se = o.step(), e.step()
        if not (so and se):
            if so != se:
                first = (o.frame, 'only %s stopped coming back to the main loop' % ('orig' if se else 'enh'))
            else:           # (both: something waits for an interrupt, which isn't emulated)
                print('level %d: frame %d: both wait in the frame (pc $%X), stopping there' % (n, o.frame, o.pc))
            break
        d = p.diffs()
        if d and first is None:
            first = (o.frame, d)
            break
    sx = o.var('ScrollX', 2)
    if png:
        for x in (o, e):
            x.drawing = True
            x.frames(2)
            x.png(os.path.join(BUILD, 'level%d_%s.png' % (n, x.kind)))
    return p, first, sx


if __name__ == '__main__':
    args = [a for a in sys.argv[1:] if not a.startswith('--')]
    frames = 3000
    if '--frames' in sys.argv:
        frames = int(sys.argv[sys.argv.index('--frames') + 1]); args.remove(str(frames))
    levels = [int(a) for a in args] or list(range(1, 9))
    bad = 0
    for n in levels:
        p, first, sx = run(n, frames, '--png' in sys.argv)
        if first:
            bad += 1
            f, d = first
            if isinstance(d, str):
                print('level %d: frame %d: %s' % (n, f, d)); continue
            print('level %d: DIFFERENT at frame %d (scroll x %d):' % (n, f, sx))
            for oa, ea, vo, ve in d:
                print('   orig $%06X %-28s %02X   enh $%06X %02X' % (oa, name_of(p.o.g, oa) if oa < LEVEL_A else '', vo, ea, ve))
        else:
            print('level %d: the same for %d frames (scroll x %d, waves at $%X/$%X)' % (
                n, p.o.frame, sx, p.o.var('WavePtr', 4), p.e.var('WavePtr', 4)))
        for pc, (f, addr) in sorted(p.padreads.items()):
            bad += 1
            print('   level code at $%06X reads past part A, at $%06X (LevelAEnd+$%X), frame %d'
                  % (pc, addr, addr - p.aend, f))
        for x in (p.o, p.e):
            for w in x.tilewrites[:5]:
                print('   %s: a write to the tiles, frame %d pc $%06X addr $%06X' % (x.kind, w[0], w[1], w[2]))
        if p.o.odd or p.e.odd:
            print('   odd accesses:', p.o.odd[:3], p.e.odd[:3])
    sys.exit(1 if bad else 0)
