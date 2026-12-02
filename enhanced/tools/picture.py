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

    def interrupt(self, req):
        db = self.mem.r32(self.g['DrawBuffer'])
        super().interrupt(req)
        if self.mem.r32(self.g['DrawBuffer']) != db and (self.keep is None or self.keep(self)):
            self.pictures.append((self.t, self.picture()))

    def picture(self, lines=192):
        """the playfield as shown, through the copper list (moves, waits, COP2 jump)"""
        from PIL import Image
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
        return img
