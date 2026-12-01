"""The enhanced drawing against the original's, on the screen: each level runs twice in the
emulator (tools/screen.py's Amiga, its blitter on) from the same enhanced level file:
  - 'ref':  the engine with the original drawing code put back (the hooks' bytes from
            original/files/game_low_000a4.bin), so the BOBs are drawn as the original did;
  - 'enh':  the engine as built (the scroller, scroller.s, and the clipped BOBs).
After every frame what the display shows (read through the copper list's bitplane pointers and
modulo: 192 lines of the 20 words fetched of each plane) must be the same.  The ship is
invincible and fires in bursts.

The original writes outside its screen buffers now and then: an object whose y is off the
buffer gets its line from past either end of the line table, so it is drawn somewhere else in
memory (on a 512K machine the address wraps at $80000), and the part of it that should show
doesn't.  The 'ref' run draws the original's way but with the line from y itself, and leaves
out the writes outside the buffer (counted), as if the buffer had no edges.

    python3 enhanced/tools/screen_compare.py [levels] [--frames N] [--png]
                                             [--mortal] [--complete F]
  --mortal: no invincibility, so the ship dies (the level restarts, then game over);
  --complete F: the stage ends at frame F (the stage-clear screen, the original's layout).
"""
import os, sys, struct
from unicorn import UC_HOOK_CODE
from unicorn.m68k_const import UC_M68K_REG_D3
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from screen import FILES, BUILD, LINE
from level_run import Level

ORIG_LOW = os.path.join(FILES, 'game_low_000a4.bin')
VIEW_TOP, VIEW_LINES, VIEW_BYTE, VIEW_BYTES = 32, 192, 6, 40
BUF_BYTES = 0xDD00
RES_ORG = 0x49D48
HOOKS = ((RES_ORG + 42, 10), (RES_ORG + 48, 6),  # MJ_DRAWOBJ, MJ_BLITBOB, MJ_DRAWMAP,
         (RES_ORG + 54, 6), (RES_ORG + 60, 10),   #  MJ_SETBPL, MJ_CLEARPF: each jmp's
         (RES_ORG + 66, 6))                       #  length in the engine, with what it
                                                  #  replaced


class Run(Level):
    def __init__(self, n, kind):
        super().__init__(n, 'enh')
        self.kind = kind
        self.drawing = True
        self.outside = []
        if kind == 'ref':
            # The original draws an object whose y is off the buffer anyway, through the line
            # table past its end, somewhere in memory (on a 512K machine the address wraps at
            # $80000). Here those writes are left out, so that the two runs stay the same.
            def inside(addr, nb):
                buf = self.r32(self.g['DrawBuffer'])
                if buf <= addr and addr + nb <= buf + BUF_BYTES:
                    return True
                if len(self.outside) < 1000:
                    self.outside.append((self.frame, addr))
                return False
            self.d_ok = inside
            orig = open(ORIG_LOW, 'rb').read()
            # ... and so that an object partly above or below the buffer is drawn where it
            # should be (its rows inside the buffer kept), the line comes from y itself:
            # an endless line table for the original's two BOB routines
            for k in self.line_lookups(orig):
                self.u.hook_add(UC_HOOK_CODE, self._line_in, begin=k, end=k)
                self.u.hook_add(UC_HOOK_CODE, self._line_out, begin=k + 4, end=k + 4)
            low = bytes(self.u.mem_read(0xA4, len(orig)))
            for target, length in HOOKS:
                jmp = bytes.fromhex('4EF9%08X' % target)
                k = low.index(jmp)
                assert low.find(jmp, k + 1) < 0
                self.u.mem_write(0xA4 + k, orig[k:k + length])

    def line_lookups(self, orig):
        """the original's move.l (a5,d3.w),d3 in ObjAnimDraw and in BlitBob"""
        out = []
        for name in ('ObjAnimDraw', 'BlitBob'):
            a = self.g[name] - 0xA4
            k = orig.index(bytes.fromhex('26353000'), a)
            assert k - a < 0x80, name
            out.append(0xA4 + k)
        return out

    def _line_in(self, uc, addr, size, ud):
        self._index = uc.reg_read(UC_M68K_REG_D3) & 0xFFFF

    def _line_out(self, uc, addr, size, ud):
        y = struct.unpack('>h', struct.pack('>H', self._index))[0] >> 2
        uc.reg_write(UC_M68K_REG_D3, (y * LINE) & 0xFFFFFFFF)

    def view(self):
        return self.playfield()


def compare(n, frames, mortal=False, complete=None):
    r, e = Run(n, 'ref'), Run(n, 'enh')
    for x in (r, e):
        if mortal:
            x.w8(x.g['CheatFlags'], 0)
            x.w16(x.g['Lives'], 2)
    for f in range(frames):
        fire = f % 4 < 2
        if complete is not None and f == complete:
            for x in (r, e):
                x.w8(x.g['LevelComplete'], 0xFF)
        r.frames(1, fire=fire); e.frames(1, fire=fire)
        if r.view() != e.view():
            vr, ve = r.view(), e.view()
            i = next(k for k in range(len(vr)) if vr[k] != ve[k])
            line, rest = divmod(i, 4 * VIEW_BYTES)
            return r, e, (r.frame, line, rest // VIEW_BYTES, rest % VIEW_BYTES)
    return r, e, None


if __name__ == '__main__':
    args = [a for a in sys.argv[1:] if not a.startswith('--')]
    frames = 300
    if '--frames' in sys.argv:
        frames = int(sys.argv[sys.argv.index('--frames') + 1]); args.remove(str(frames))
    mortal = '--mortal' in sys.argv
    complete = None
    if '--complete' in sys.argv:
        complete = int(sys.argv[sys.argv.index('--complete') + 1]); args.remove(str(complete))
    bad = 0
    for n in [int(a) for a in args] or range(1, 9):
        r, e, d = compare(n, frames, mortal, complete)
        if d:
            bad += 1
            print('level %d: DIFFERENT at frame %d, screen line %d, plane %d, byte %d' % ((n,) + d))
        else:
            print('level %d: the screen is the same for %d frames (scroll x %d)' % (n, frames, r.var('ScrollX', 2)))
        if '--png' in sys.argv:
            r.png_view(os.path.join(BUILD, 'cmp%d_ref.png' % n)); e.png_view(os.path.join(BUILD, 'cmp%d_enh.png' % n))
        if r.outside:
            fr = sorted(set(f for f, a in r.outside))
            print('   the original drew outside its buffer in %d frames (first %d), left out here'
                  % (len(fr), fr[0]))
        if r.odd or e.odd:
            print('   odd accesses:', r.odd[:3], e.odd[:3])
    sys.exit(1 if bad else 0)
