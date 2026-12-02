"""The scroller through a game's changes of screen, on timing.py's machine (a cycle-counted
68000 with the game's interrupts, the files 'loaded' as LoadTracksCached would): the ship dies
(the level restarts from StartLevel), the game ends (the continue screen, then a new game), a
stage is cleared (its text screen in the original's layout, then the next level loads).

At every vertical blank it checks that the copper's bitplane modulo is the one for the layout
in use ($80 while DispMode is set, $A8 otherwise), that the copper list jumps to the
scroller's detour only then, that the shown bitplanes are in the buffers
of that layout (in the original's, the screen not being drawn into), and that the frames
keep coming; it prints the screens it went through.

    python3 enhanced/tools/playthrough.py [level [clear-at-VBL]] [--vbls N] [-v]
"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import machine68k as m68
from timing import Machine
from screen import syms


def run(n, vbls, complete_at=None):
    mc = Machine(n, cheat=0)                    # mortal
    rs = syms('resident.bin.lst')
    g = mc.g
    cop = g['CopperList']
    k = cop
    while mc.mem.r16(k) != 0x0108:
        k += 4
    modaddr = k + 2
    k = cop
    while mc.mem.r32(k) != 0xEC01FFFE:
        k += 4
    waitaddr = k                                # (the scroller's jump to its copper detour)
    seen, problems = [], []
    odd_bpl = 0
    odd_copper = 0
    last_flip, last_state = 0, None
    for v in range(vbls):
        if complete_at is not None and v == complete_at:
            mc.mem.w8(g['LevelComplete'], 0xFF)
        try:
            mc.vbls(1)
        except Exception as ex:
            problems.append('VBL %d: %s at pc $%X' % (v, ex, mc.cpu.r_pc()))
            break
        mode = mc.mem.r8(rs['DispMode'])
        if 'shown_ok' not in locals():
            ds = syms('display.bin.lst')
            stride = 846 * 42
            def shown_ok(a, level):
                # one of the shown buffers (not the pristine one): the two in the original's
                # screens, and the third under the draw lists on the stages with room for it
                if 0x2D1BA <= a < 0x2D1BA + 2 * stride:
                    return True
                return bool(mc.mem.r8(ds['ThreeBufs'] + level)) and ds['THIRD'] <= a < ds['THIRD'] + stride
        mod = mc.mem.r16(modaddr)
        bpl = mc.mem.r16(g['CopBplPtrs']) << 16 | mc.mem.r16(g['CopBplPtrs'] + 4)
        state = mc.name(mc.mem.r32(g['GameState']))
        key = (state, 'scroller' if mode else 'original layout', mc.mem.r8(g['Level']) + 1)
        if key != last_state:
            seen.append((v,) + key)
            last_state = key
        if (mod == 0x80) != bool(mode):
            problems.append('VBL %d: modulo $%X with DispMode %d' % (v, mod, mode))
        if (mc.mem.r32(waitaddr) == 0x008A0000) != bool(mode):
            odd_copper += 1             # (for a VBL or two while DispEnter runs, it's fine)
            if odd_copper > 2:
                problems.append('VBL %d: the copper list with DispMode %d: $%08X'
                                % (v, mode, mc.mem.r32(waitaddr)))
        else:
            odd_copper = 0
        if mode and mc.flips and not shown_ok(bpl, mc.mem.r8(g['Level'])):
            problems.append('VBL %d: the scroller shows $%X' % (v, bpl))
        if not mode and mc.flips:
            # the original's layout: one of its two screens, not the one being drawn into
            # (DispLeave sets the copper as SetBitplanes would: the text screens type at once)
            scr = 0x2D1BA if bpl < 0x3AEBA else 0x3AEBA
            if not (0x2D1BA <= bpl < 0x3AEBA + 0xDD00) or scr == mc.mem.r32(g['DrawBuffer']):
                odd_bpl += 1
                if odd_bpl > 1:
                    problems.append('VBL %d: in the original layout the copper shows $%X (drawing into $%X)'
                                    % (v, bpl, mc.mem.r32(g['DrawBuffer'])))
            else:
                odd_bpl = 0
        if mc.flips and mc.flips[-1] > last_flip:
            last_flip = mc.flips[-1]
        elif mode and mc.t - last_flip > 400 * 142102:     # (the death waits ~100)
            problems.append('VBL %d: no frame for 400 VBLs (pc $%X %s)' % (v, mc.cpu.r_pc(), mc.name(mc.cpu.r_pc())))
            break
        if len(problems) > 10:
            break
    return seen, problems, mc


if __name__ == '__main__':
    args = [a for a in sys.argv[1:] if not a.startswith('--')]
    if not args:
        # the default: stage 1 played on (deaths, game overs, continues, new games), then
        # stages 1-7 each cleared at VBL 300 and the next one played (stage 8's end is the
        # game's ending, which the stage skip doesn't reach either)
        runs = [(1, 20000, None)] + [(n, 3500, 300) for n in range(1, 8)]
    else:
        vbls = int(sys.argv[sys.argv.index('--vbls') + 1]) if '--vbls' in sys.argv else 12000
        if '--vbls' in sys.argv:
            args.remove(str(vbls))
        runs = [(int(args[0]), vbls, int(args[1]) if len(args) > 1 else None)]
    bad = 0
    for n, vbls, complete in runs:
        seen, problems, mc = run(n, vbls, complete)
        screens = sorted(set((s, m) for v, s, m, l in seen))
        levels = sorted(set(l for v, s, m, l in seen))
        print('stage %d, %d VBLs%s: stages %s; %d changes of screen; files loaded %s'
              % (n, vbls, ', cleared at %d' % complete if complete is not None else '',
                 levels, len(seen), sorted(set(f for f, d in mc.loads))))
        if '-v' in sys.argv:
            for v, state, mode, lvl in seen:
                print('   VBL %6d  level %d  %-28s %s' % (v, lvl, state, mode))
        for p in problems:
            print('   PROBLEM', p)
        bad += bool(problems)
    sys.exit(1 if bad else 0)
