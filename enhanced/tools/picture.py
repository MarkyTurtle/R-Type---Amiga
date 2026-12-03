"""Pictures from timing.py's machine (with its interrupts, so the Force, the Bits and their
lasers work): the blits done for real (screen.py's blitter) and the screen read through the
copper list after every flip.

    from picture import DrawingMachine
    mc = DrawingMachine(level); mc.vbls(n); mc.pictures -> [(t, PIL image)]
"""
import os, sys, struct
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import timing
from screen import Title, CUSTOM


class _Mem:
    def __init__(self, mem):
        self.m = mem
    def mem_read(self, a, n):
        return bytes(self.m.r_block(a & 0x7FFFF, n))
    def mem_write(self, a, data):
        self.m.w_block(a & 0x7FFFF, bytes(data))


class DrawingMachine(timing.Machine):
    def __init__(self, n, keep=None, **kw):
        super().__init__(n, **kw)
        self.u = _Mem(self.mem)
        self.pictures = []
        self.keep = keep            # (a test of the time: keep this picture?)
        self.d_ok = None

    def cw16(self, a, v):
        super().cw16(a, v)
        if (a & 0x1FE) == 0x58:
            self.blit(v)

    # screen.py's blitter, on this machine's registers
    def r16(self, a):
        if a & 0xFFF000 == 0xDFF000:
            return self.regs[a & 0x1FE]
        return self.mem.r16(a & 0x7FFFF)
    def r32(self, a):
        return self.r16(a) << 16 | self.r16(a + 2)
    def w16(self, a, v):
        self.mem.w16(a & 0x7FFFF, v & 0xFFFF)
    blit = Title.blit
    _blit_rows = Title._blit_rows
    _blit_end = Title._blit_end
    def _setreg(self, r, v):
        self.regs[r] = v & 0xFFFF

    def interrupt(self, req):
        db = self.mem.r32(self.g['DrawBuffer'])
        super().interrupt(req)
        if self.mem.r32(self.g['DrawBuffer']) != db and (self.keep is None or self.keep(self)):
            self.pictures.append((self.t, self.picture()))

    def picture(self, lines=192, sprites=False, only=None):
        """the playfield as shown, through the copper list (moves, waits, COP2 jump); with
        sprites, the hardware sprites over it as well (sprite_list)"""
        from PIL import Image
        sprptr = [0] * 8
        ptr, mod, cop2 = [0, 0, 0, 0], 0, self.regs[0x84] << 16 | self.regs[0x86]
        events, eff, pc = [], 0, self.g['CopperList']
        for _ in range(1000):
            w1, w2 = self.mem.r16(pc), self.mem.r16(pc + 2)
            pc += 4
            if not w1 & 1:
                reg = w1 & 0x1FE
                if 0xE0 <= reg <= 0xEE:
                    p = (reg - 0xE0) // 4
                    ptr[p] = (ptr[p] & 0xFFFF0000) | w2 if reg & 2 else (ptr[p] & 0xFFFF) | (w2 << 16)
                    events.append((eff, list(ptr), mod))
                elif reg == 0x108:
                    mod = w2; events.append((eff, list(ptr), mod))
                elif 0x120 <= reg <= 0x13E and eff < 0x2C:
                    c = (reg - 0x120) // 4
                    sprptr[c] = (sprptr[c] & 0xFFFF0000) | w2 if reg & 2 else (sprptr[c] & 0xFFFF) | (w2 << 16)
                elif reg == 0x84:
                    cop2 = (cop2 & 0xFFFF) | (w2 << 16)
                elif reg == 0x86:
                    cop2 = (cop2 & 0xFFFF0000) | w2
                elif reg == 0x8A:
                    pc = cop2
            else:
                if w1 == 0xFFFF and w2 == 0xFFFE:
                    break
                v, h = w1 >> 8, w1 & 0xFE
                eff = v + 1 if h >= 0xD0 else v
                if v >= 0x2C + lines:
                    break
        cols = [0] + [self.mem.r16(self.g['CopColours'] + 4 * i) for i in range(15)]
        rgb = [((c >> 8 & 15) * 17, (c >> 4 & 15) * 17, (c & 15) * 17) for c in cols]
        img = Image.new('RGB', (320, lines))
        px = img.load()
        for k in range(lines):
            line = 0x2C + k
            e = [ev for ev in events if ev[0] <= line][-1]
            start = max(e[0], 0x2C)
            rows = [self.mem.r_block((q + (line - start) * (40 + e[2])) & 0x7FFFF, 40) for q in e[1]]
            for x in range(320):
                byte, bit = x >> 3, 7 - (x & 7)
                c = 0
                for p in range(4):
                    c |= (rows[p][byte] >> bit & 1) << p
                px[x, k] = rgb[c]
        if sprites:
            self.draw_sprites(px, sprptr, lines, only)
        return img

    def sprite_list(self, a):
        """a sprite channel's list from a: [(vstart, vstop, hstart, attach, [(A, B) a line])]"""
        out = []
        for _ in range(64):
            pos, ctl = self.mem.r16(a), self.mem.r16(a + 2)
            if pos == 0 and ctl == 0:
                break
            vs = pos >> 8 | (ctl & 4) << 6
            ve = ctl >> 8 | (ctl & 2) << 7
            hs = (pos & 0xFF) << 1 | ctl & 1
            h = ve - vs
            if h <= 0 or h > 256:
                break
            data = [(self.mem.r16(a + 4 + 4 * y), self.mem.r16(a + 6 + 4 * y)) for y in range(h)]
            out.append((vs, ve, hs, bool(ctl & 0x80), data))
            a += 4 + 4 * h
        return out

    def draw_sprites(self, px, sprptr, lines, only=None):
        """the eight channels over the playfield: SPRn at x = HSTART - $80 - the BPLCON1
        delay (the playfield as picture() draws it, from its fetch), line VSTART - $2C;
        attached pairs in 16 colours, channel 0 in front; COLOR16-31 = SpriteColours"""
        cols = [self.mem.r16(self.g['SpriteColours'] + 2 * i) for i in range(16)]
        rgb = [((c >> 8 & 15) * 17, (c >> 4 & 15) * 17, (c & 15) * 17) for c in cols]
        delay = self.mem.r16(self.g['CopBplcon1']) & 15
        self.sprites_shown = []
        def plot(vs, hs, rows, colour):
            for y, row in enumerate(rows):
                k = vs + y - 0x2C
                if not 0 <= k < lines:
                    continue
                for x in range(16):
                    v = colour(row, 15 - x)
                    if v:
                        sx = hs + x - 0x80 - delay
                        if 0 <= sx < 320:
                            px[sx, k] = rgb[v]
        for pair in (3, 2, 1, 0):
            ev = self.sprite_list(sprptr[2 * pair]) if sprptr[2 * pair] else []
            od = self.sprite_list(sprptr[2 * pair + 1]) if sprptr[2 * pair + 1] else []
            if only:                                    # (some segments only)
                ev = [s for s in ev if only(s)]
                od = [s for s in od if only(s)]
            self.sprites_shown.append((pair, ev, od))
            att = {s[0]: s for s in od if s[3]}
            for s in od:
                if not s[3]:
                    plot(s[0], s[2], s[4], lambda r, b: (r[0] >> b & 1 | (r[1] >> b & 1) << 1) and
                         4 * pair + (r[0] >> b & 1 | (r[1] >> b & 1) << 1))
            for s in ev:
                o = att.get(s[0])
                if o:
                    rows = [(a[0], a[1], b[0], b[1]) for a, b in zip(s[4], o[4])]
                    plot(s[0], s[2], rows, lambda r, b: r[0] >> b & 1 | (r[1] >> b & 1) << 1 |
                         (r[2] >> b & 1) << 2 | (r[3] >> b & 1) << 3)
                else:
                    plot(s[0], s[2], s[4], lambda r, b: (r[0] >> b & 1 | (r[1] >> b & 1) << 1) and
                         4 * pair + (r[0] >> b & 1 | (r[1] >> b & 1) << 1))
