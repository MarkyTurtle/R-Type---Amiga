"""How long the game takes to make a frame, level by level: the levels run on a cycle-counted
68000 (Musashi, the machine68k package) with a timeline of the PAL display around it.

  - The CPU runs in slices of SLICE cycles; the time is the sum of the 68000's cycles.
  - Every 142,102 cycles (one PAL frame, 313 lines x 227 colour clocks x 2) the vertical
    blank interrupt runs, and at line $EC the copper interrupt: the game's own Level3Int,
    called as the hardware would (it flips the buffers when a frame is ready).
  - The blitter: a blit takes its words x the memory cycles each word needs for the channels
    it uses (2 for one or two channels, 3 for three, 4 for all four; x2 for CPU cycles), from
    when it is started or the last one ends.  The game runs with BLTPRI on, and all its code
    is in chip memory, so the CPU is held off the bus until a blit ends.  Not counted:
    bitplane, sprite, copper and audio DMA taking memory cycles from the blitter, so the
    times are a little short of the real ones.
  - The game starts from NewGame (the title skipped; the menu's start stage), the ship
    invincible and firing in bursts; the CIA time-of-day counters run, PalCheck is skipped.
  - The blitter's work itself is not done (nothing in a level reads the screen back).

For each level it reports, over the frames measured, how long a game frame takes (from the
flip that frees the buffer to FrameDone), split into the CPU working and the CPU waiting for
the blitter, with the interrupts' time separate; the frame rate the display gets; and the
top-level routines of GameFrame with their share.

    python3 enhanced/tools/timing.py [levels] [--frames N] [--skip N]
"""
import os, sys, struct, bisect, collections
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import machine68k as m68
from screen import syms, layout, BUILD, FILES

LEVEL_A, RES_ORG, CUSTOM = 0x4A2E4, 0x49D48, 0xDFF000
VBL = 313 * 227 * 2                     # CPU cycles in a PAL frame
COPER_AT = 0xEC * 227 * 2               # the copper interrupt's line
SLICE = 64
CHAN_CYCLES = {0: 2, 1: 2, 2: 2, 3: 3, 4: 4}


class Machine:
    def __init__(self, n, cheat=4, fixed=False):
        self.n = n
        self.fixed = fixed
        mc = self.mc = m68.Machine(m68.CPUType.M68000, 512)
        self.cpu, self.mem = mc.cpu, mc.mem
        self.g = syms('game_low.bin.lst')
        self.l = syms('level%d.bin.lst' % n)
        mem = self.mem
        mem.w_block(0xA4, open(os.path.join(BUILD, 'game_low.bin'), 'rb').read())
        mem.w_block(0x6000, open(os.path.join(FILES, 'game_main_06000.bin'), 'rb').read())
        mem.w_block(RES_ORG, open(os.path.join(BUILD, 'resident.bin'), 'rb').read())
        mem.w_block(layout()['DISP_ORG'], open(os.path.join(BUILD, 'display.bin'), 'rb').read())
        mem.w_block(LEVEL_A, open(os.path.join(BUILD, 'level%d.bin' % n), 'rb').read())
        for k in range(16):
            mem.w32(0x48BBA + 4 * k, k * 0xD0)
        for k in range(272):
            mem.w32(0x48C62 + 4 * k, k * 0xD0)
        g = self.g
        # the disk: LoadTracksCached (d0 = file, d2 = where) copies the built file in
        self.loads = []
        def load(op, pc):
            fid = self.cpu.r_reg(m68.Register.D0) & 0xFFFF
            dest = self.cpu.r_reg(m68.Register.D2)
            data = self.file(fid)
            if data is not None:
                self.mem.w_block(dest, data)
            self.loads.append((fid, dest))
            self.cpu.w_reg(m68.Register.D0, 0)
            return None
        lt = g['LoadTracksCached']
        mem.w16(lt, 0xA000 | mc.traps.alloc(load)); mem.w16(lt + 2, 0x4E75)
        mem.w8(g['CheatFlags'], cheat)
        # as Init leaves things, then NewGame (the title skipped) with the menu's start stage
        mem.w32(g['DrawBuffer'], 0x2D1BA)
        mem.w32(g['ForceFrame'], 0x6A40)
        mem.w32(g['ForceState'], g['Force_Idle'])
        mem.w16(g['TitleSequence'], 0x4E75)
        mem.w16(g['PalCheck'], 0x4E75)                  # (it times a frame with CIA timer B)
        rs = syms('resident.bin.lst')
        mem.w8(rs['StartStage'], n - 1)
        # the custom chips
        self.regs = collections.defaultdict(int)
        self.t = 0                      # cycles since the start
        self.blit_free = 0              # when the blitter is next idle
        self.blit_cycles = 0
        self.stall = 0                  # cycles the CPU is held off the bus, still to come
        self.stall_cycles = 0
        self.nasty = True
        self.autofire = True
        self.intreq = 0
        mem.set_special_range_read_funcs(0xDF0000, 1, self.cr8, self.cr16, self.cr32)
        mem.set_special_range_write_funcs(0xDF0000, 1, self.cw8, self.cw16, self.cw32)
        mem.set_special_range_read_funcs(0xBF0000, 1, self.cia_r8, None, None)
        mem.set_special_range_write_funcs(0xBF0000, 1, lambda a, v: None, None, None)
        # traps: FrameDone (a game frame finished) and the end of an interrupt
        self.traps = mc.traps
        self.end_obj = mc.create_execute_end('end')
        self.frame_done = []
        rs = syms('resident.bin.lst')
        hook = rs['FrameDoneHook']
        def done(op, pc):                               # (the jump table's jmp it replaces)
            self.frame_done.append(self.t)
            self.cpu.w_pc(hook)
            return None
        def int_end(op, pc):
            return self.end_obj
        fd = RES_ORG + 84                               # MJ_FRAMEDONE: jmp (FrameDoneHook).l
        assert mem.r16(fd) == 0x4EF9 and mem.r32(fd + 2) == hook
        mem.w16(fd, 0xA000 | self.traps.alloc(done))
        self.INT_END = 0x400
        mem.w16(self.INT_END, 0xA000 | self.traps.alloc(int_end))
        if fixed:   # the same game whatever the timing: Random's VHPOSR reads made constant
            r = g['Random']
            for a in range(r, r + 24, 2):
                if mem.r16(a) == 0x3439 and mem.r32(a + 2) == 0xDFF006:
                    mem.w16(a, 0x7400); mem.w16(a + 2, 0x4E71); mem.w16(a + 4, 0x4E71)
        self.cpu.w_sr(0x2700)
        self.cpu.w_reg(m68.Register.A7, 0x466E)
        self.cpu.w_reg(m68.Register.A6, CUSTOM)
        self.cpu.w_pc(g['NewGame'])
        self.int_cycles = 0
        self.flips = []
        self.samples = collections.Counter()
        self.sample = False
        # the routines, for the profile
        names = {}
        disp = syms('display.bin.lst')
        for k, a in list(disp.items()) + list(g.items()) + list(self.l.items()):
            if not k.startswith('.') and a < 0x80000 and not k.startswith(('MJ_', 'DJ_', 'DISP_', 'MENU_')):
                names.setdefault(a, k)
        self.sym_addr = sorted(names)
        self.sym_name = [names[a] for a in self.sym_addr]

    def file(self, fid):
        """a file as LoadTracksCached leaves it in memory (the ones a game loads)"""
        if 6 <= fid <= 13:
            return open(os.path.join(BUILD, 'level%d.bin' % (fid - 5)), 'rb').read()
        return {4: lambda: open(os.path.join(FILES, 'shared_4a300.bin'), 'rb').read(),
                15: lambda: open(os.path.join(BUILD, 'menu.bin'), 'rb').read(),
                16: lambda: open(os.path.join(BUILD, 'display.bin'), 'rb').read()}.get(fid, lambda: None)()

    def name(self, a):
        i = bisect.bisect_right(self.sym_addr, a) - 1
        return self.sym_name[i] if i >= 0 else '?'

    def cia_r8(self, a):
        line = (self.t + self.stall) // 454         # time-of-day: CIA-B counts lines,
        if a == 0xBFD800: return line & 0xFF        #  CIA-A frames
        if a == 0xBFD900: return line >> 8 & 0xFF
        if a == 0xBFDA00: return line >> 16 & 0xFF
        if a == 0xBFE801: return (line // 313) & 0xFF
        if a == 0xBFE901: return (line // 313) >> 8 & 0xFF
        if a == 0xBFD700: return 0
        if a == 0xBFE001:                           # fire (port 2), pressed in bursts
            k = len(self.frame_done) if self.fixed else self.t // VBL
            return 0x7F if self.autofire and k % 4 < 2 else 0xFF
        return 0xFF

    # custom chips
    def cr16(self, a):
        r = a & 0x1FE
        if r == 0x002:          # DMACONR
            return 0x4000 if self.t < self.blit_free else 0
        if r == 0x01E:          # INTREQR
            return self.intreq
        if r in (0x004, 0x006):  # VPOSR, VHPOSR
            p = self.t % VBL // 2
            line, h = p // 227, p % 227
            return (line >> 8) if r == 4 else ((line & 0xFF) << 8 | h)
        return self.regs[r]
    def cr8(self, a):
        v = self.cr16(a & ~1)
        return v & 0xFF if a & 1 else v >> 8
    def cr32(self, a):
        return self.cr16(a) << 16 | self.cr16(a + 2)
    def cw16(self, a, v):
        r = a & 0x1FE
        self.regs[r] = v
        if r == 0x058:          # BLTSIZE
            h, w = v >> 6 or 1024, v & 63 or 64
            use = self.regs[0x040] >> 8 & 15
            per = CHAN_CYCLES[bin(use).count('1')] * 2
            start = max(self.t + self.stall, self.blit_free)
            self.blit_free = start + w * h * per
            self.blit_cycles += w * h * per
            if self.nasty:      # BLTPRI: the CPU (in chip memory) gets no bus until it ends
                self.stall = self.blit_free - self.t
    def cw8(self, a, v):
        pass
    def cw32(self, a, v):
        self.cw16(a, v >> 16); self.cw16(a + 2, v & 0xFFFF)

    def run_until(self, t_end):
        """the main program up to cycle t_end"""
        main_sp = 0x466E
        while self.t < t_end:
            r = self.mc.execute(min(SLICE, t_end - self.t))
            self.t += r.cycles
            if self.stall:
                self.t += self.stall; self.stall_cycles += self.stall
                if self.sample:
                    self.samples[(self.top_routine(), '(the blitter has the bus)')] += self.stall
                self.stall = 0
            if self.sample:
                pc = self.cpu.r_pc()
                if self.g['WaitBlit'] <= pc < self.g['WaitBlit'] + 6 or (
                        self.mem.r16(pc) == 0x082E and self.mem.r16(pc + 4) == 0x0002):
                    who = '(waiting for the blitter)'
                else:
                    who = None
                top = self.top_routine()
                self.samples[(top, who or self.name(pc))] += r.cycles

    def top_routine(self):
        """the GameFrame routine that is running (the return address just under the main
        loop's stack)"""
        sp = self.cpu.r_reg(m68.Register.A7)
        if sp >= 0x466E - 4:
            return self.name(self.cpu.r_pc())
        ret = self.mem.r32(0x466E - 4)
        if self.g['MainLoop'] <= ret < self.g['CheckEndOfGame']:
            # the bsr.w before ret
            op = self.mem.r16(ret - 4)
            if op == 0x6100:
                return self.name(ret - 2 + struct.unpack('>h', struct.pack('>H', self.mem.r16(ret - 2)))[0])
            if self.mem.r16(ret - 2) == 0x4E90:
                return 'LV_Frame (level)'
        return self.name(self.cpu.r_pc())

    def interrupt(self, req):
        """Level3Int, as the hardware calls it"""
        cpu, mem = self.cpu, self.mem
        ctx = cpu.get_cpu_context()
        sp = cpu.r_reg(m68.Register.A7) - 6
        mem.w16(sp, cpu.r_sr()); mem.w32(sp + 2, self.INT_END)
        cpu.w_reg(m68.Register.A7, sp)
        cpu.w_sr(0x2700)
        cpu.w_pc(self.g['Level3Int'])
        self.intreq = req
        db = mem.r32(self.g['DrawBuffer'])
        r = self.mc.execute(200000)
        assert r.result is self.end_obj, 'Level3Int did not return'
        self.t += r.cycles
        self.int_cycles += r.cycles
        self.intreq = 0
        cpu.set_cpu_context(ctx)
        if mem.r32(self.g['DrawBuffer']) != db:
            self.flips.append(self.t)

    def vbls(self, k):
        for _ in range(k):
            base = self.t - self.t % VBL + VBL if self.t % VBL else self.t
            self.run_until(base)
            self.interrupt(0x20)
            self.run_until(base + COPER_AT)
            self.interrupt(0x10)


def measure(n, frames=250, skip=150, fixed=False):
    mc = Machine(n, fixed=fixed)
    mc.vbls(skip * 2)
    t0, f0, i0, b0 = mc.t, len(mc.flips), mc.int_cycles, mc.blit_cycles
    d0 = len(mc.frame_done)
    mc.sample = True
    mc.vbls(frames * 2)
    vb = frames * 2
    flips = mc.flips[f0:]
    # a frame's work: from the flip that frees its buffer to its FrameDone
    works = []
    for fd in mc.frame_done[d0:]:
        i = bisect.bisect_left(mc.flips, fd) - 1
        if i >= 0:
            works.append(fd - mc.flips[i])
    total = mc.t - t0
    games = len(mc.frame_done) - d0
    return dict(level=n, vbls=vb, flips=len(flips), works=works, games=games,
                ints=(mc.int_cycles - i0) / vb, blit=(mc.blit_cycles - b0) / vb, samples=mc.samples,
                total=sum(mc.samples.values()))


def report(r):
    w = sorted(r['works'])
    fps = 50.0 * r['flips'] / r['vbls']
    print('level %d: %.1f frames a second; a game frame takes %d-%d cycles, %d on average '
          '(%.0f%%-%.0f%% of one PAL frame, %d cycles); interrupts %d cycles a PAL frame; '
          'the blitter is busy %d cycles a PAL frame' % (
              r['level'], fps, w[0], w[-1], sum(w) // len(w), 100 * w[0] / VBL, 100 * w[-1] / VBL,
              VBL, r['ints'], r['blit']))
    print('    %d game frames in %d PAL frames (%.1f a second); %d pictures shown (%.0f%% of the '
          'PAL frames)' % (r['games'], r['vbls'], 50.0 * r['games'] / r['vbls'], r['flips'],
                           100.0 * r['flips'] / r['vbls']))
    over1 = sum(1 for x in w if x > VBL)
    over2 = sum(1 for x in w if x > 2 * VBL)
    print('    of %d frames, %d (%.0f%%) take more than one PAL frame (too long for 50 Hz), '
          '%d more than two (too long for 25 Hz)' % (len(w), over1, 100 * over1 / len(w), over2))
    top = collections.Counter()
    for (t, who), c in r['samples'].items():
        top[t + ' ' + who if who.startswith('(') else t] += c
    tot = r['total']
    for k, c in top.most_common(14):
        print('    %5.1f%%  %s' % (100 * c / tot, k))


if __name__ == '__main__':
    args = [a for a in sys.argv[1:] if not a.startswith('--')]
    frames, skip = 250, 150
    if '--frames' in sys.argv:
        frames = int(sys.argv[sys.argv.index('--frames') + 1]); args.remove(str(frames))
    if '--skip' in sys.argv:
        skip = int(sys.argv[sys.argv.index('--skip') + 1]); args.remove(str(skip))
    for n in [int(a) for a in args] or range(1, 9):
        report(measure(n, frames, skip, '--fixed' in sys.argv))
