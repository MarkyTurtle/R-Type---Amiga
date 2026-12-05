"""The faster game logic against the original's: each level run twice from the same (enhanced)
files, side by side, as level_run.py runs them:
  - 'slow': the engine's original instructions put back where the enhanced engine jumps to a
    faster version (FAST_HOOKS: the bytes from the original engine, game_low_000a4.bin), so
    the original routines run;
  - 'fast': as built.
Every frame all of memory is compared (as level_run.py compares it: the engine, the objects,
the level, not the stack or the screens), and the scroller's draw lists and variables, which
the pictures and the sprite bullets are made from.  So the faster routines must play the same
game and put the same things on the draw lists, frame for frame.

Two settings: the options off (as level_run.py), then the Bits stopping bullets with full
weapons (the Force and both Bits from the start, so the bullets meet them).

    python3 enhanced/tools/logic_check.py [levels] [--frames N]
"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from screen import syms, BUILD, FILES, layout
import level_run
from level_run import Level, name_of, LEVEL_A

# where the enhanced engine jumps to a faster routine: the original's bytes go back there.
# Not HitByShots (FastHitByShots): it is not the original's word for word where the original
# goes wrong.  A shot hitting a power-up carrier that survives it: ObjDamage releases the
# power-up (ReleasePowerUp, a new object), which leaves a1 elsewhere, and the original's loop
# goes on from there (stage 3, frame 1341 here: a1 odd - a 68000 takes an address error -
# and a word of the engine's data cleared).  FastHitByShots takes each shot from its list.
FAST_HOOKS = [('UpdateEnemyBullets', 6), ('HitByLasers', 6), ('HitByForceOrShip', 8)]


def hooks(g):
    return [(g[k], n) for k, n in FAST_HOOKS]


class Run(Level):
    def __init__(self, n, slow, setting):
        super().__init__(n, 'enh')
        rs = syms('resident.bin.lst')
        if setting:
            self.w8(rs['BitsShield'], 0xFF)
            self.w8(rs['Weapons'], 1)
        if slow:
            orig = open(os.path.join(FILES, 'game_low_000a4.bin'), 'rb').read()
            for a, ln in hooks(self.g):
                self.u.mem_write(a, orig[a - 0xA4:a - 0xA4 + ln])


def regions(n, end, d):
    r = [(0, 0x427E), (0x466E, 0x2D1BA - 0x466E),
         (0x2D1BA + 2 * 0xDD00, LEVEL_A - 0x2D1BA - 2 * 0xDD00), (LEVEL_A, end - LEVEL_A)]
    if n == 4:
        r.append((end, 4472))
    # the draw lists and the scroller's variables, but FastBullets' own
    lo = layout()['DRAW_LISTS']
    r.append((lo, d['FB_VARS'] - lo))
    return r


def run(n, frames, setting):
    s, f = Run(n, True, setting), Run(n, False, setting)
    d = syms('display.bin.lst')
    skip = set()
    for a, ln in hooks(f.g):
        skip.update(range(a, a + ln))
    skip.update(range(0x5DE4, 0x6000))          # (the fast collisions' lists, theirs only)
    for fr in range(frames):
        a, b = s.step(), f.step()
        if not (a and b):
            if a != b:
                return fr, 'only one stopped coming back to the main loop'
            return None
        for addr, ln in regions(n, f.end, d):
            ms = np.frombuffer(bytes(s.u.mem_read(addr, ln)), np.uint8)
            mf = np.frombuffer(bytes(f.u.mem_read(addr, ln)), np.uint8)
            idx = [i for i in np.nonzero(ms != mf)[0] if addr + int(i) not in skip]
            if len(idx):
                return fr, [(addr + int(i), int(ms[i]), int(mf[i])) for i in idx[:8]]
    return None


def unit_force_ship(cases=20000):
    """HitByForceOrShip, the original's and FastForceOrShip, on random boxes (in the runs above
    the ship stands still and nothing touches it): which is touched, the Force (ObjDamage
    called) and the ship (on at ForceShipHit), and d0.  Two machines, one each (the emulator
    keeps code it has translated: the bytes can't be swapped in one).  -> the cases that
    differ"""
    import random
    from unicorn.m68k_const import (UC_M68K_REG_D0, UC_M68K_REG_D3, UC_M68K_REG_D4,
                                    UC_M68K_REG_A0, UC_M68K_REG_A3, UC_M68K_REG_A4)
    from unicorn import UC_HOOK_CODE
    rs = syms('resident.bin.lst')
    ms = []
    for slow in (True, False):
        L = Run(1, slow, False)
        g = L.g
        L.w8(rs['DispMode'], 0xFF)
        L.w16(g['ObjDamage'], 0x4E75)                    # (only counted)
        L.w32(g['ForceShipHit'], 0x70024E75)             # moveq #2,d0; rts: the ship touched
        L.damage = 0
        def counter(L):
            def count(uc, a, sz, ud):
                L.damage += 1
            return count
        L.u.hook_add(UC_HOOK_CODE, counter(L), begin=g['ObjDamage'], end=g['ObjDamage'])
        ms.append(L)
    g = ms[0].g
    rnd = random.Random(1)
    obj = 0x4935A
    bad = []
    for k in range(cases):
        fx, fy, sx, sy = (rnd.randrange(0, 420) for _ in range(4))
        vals = [(g['ForcePos'], fx), (g['ForcePos'] + 2, fy),
                (g['ForceHitbox'], rnd.randrange(0, 13)), (g['ForceHitboxY'], rnd.randrange(0, 2)),
                (g['ForceHitboxSize'], rnd.randrange(0, 24)), (g['ForceHitboxSize'] + 2, rnd.randrange(0, 21)),
                (g['ShipPos'], sx), (g['ShipPos'] + 2, sy),
                (g['ShipHitboxY'], rnd.randrange(4, 7)), (g['ShipHitboxH'], rnd.randrange(4, 7)),
                (g['VblCountLo'], k)]               # (an interrupt: FastForceOrShip's boxes again)
        # the object near one or the other, or anywhere
        near = rnd.choice(((fx - 0x5F, fy - 12), (sx, sy), (rnd.randrange(0, 420), rnd.randrange(0, 260))))
        d3 = (near[0] + rnd.randrange(-40, 41)) & 0xFFFF
        d4 = (near[1] + rnd.randrange(-40, 41)) & 0xFFFF
        a3, a4 = rnd.randrange(0, 40), rnd.randrange(0, 40)
        out = []
        for L in ms:
            for a, v in vals:
                L.w16(a, v)
            L.damage = 0
            r = L.call(g['HitByForceOrShip'], [(UC_M68K_REG_D3, d3), (UC_M68K_REG_D4, d4),
                                               (UC_M68K_REG_A0, obj), (UC_M68K_REG_A3, a3),
                                               (UC_M68K_REG_A4, a4)])
            out.append((L.damage, r[UC_M68K_REG_D0] & 0xFF))
        if out[0] != out[1]:
            bad.append((k, out))
    return bad


def unit_reflect():
    """ReflectHit (UpdateLasers' test for the blue laser's next solid cell) on level 1's map: a
    Blaster's animated left cell, its plain right cell, a plain wall; balanced collisions on and
    off.  -> {setting: [hit or bounce for each]}"""
    from unicorn.m68k_const import UC_M68K_REG_A1, UC_M68K_REG_D0
    rs, d = syms('resident.bin.lst'), syms('display.bin.lst')
    L = Run(1, False, False)
    g = L.g
    for f in range(5):
        L.step()
    L.w32(g['ReflectBounce'], 0x70024E75)               # (here: a bounce returns d0 = 2)
    stub = 0x7FF00                                      # jsr (DJ_REFLECT).l; moveq #1,d0; rts
    L.u.mem_write(stub, bytes.fromhex('4EB9') + (layout()['DISP_ORG'] + 78).to_bytes(4, 'big') +
                  bytes.fromhex('70014E75'))
    L.w8(rs['DispMode'], 0xFF)
    row = L.r32(0x48BFA + 2 * 4)                        # the map's row 2: a Blaster at column $70
    left = row + 0x70 * 2
    L.w16(left + 2, 0x8057)                             # its right half, as its routine sets it
    wall = next(row + c * 2 for c in range(1, 0x60)
                if L.r16(row + c * 2) & 0x8000 and not L.r16(row + c * 2) & 0x4000
                and not L.r16(row + c * 2 - 2) & 0x4000)
    out = {}
    for bal in (0xFF, 0):
        L.w8(rs['Balanced'], bal)
        out[bal] = [('hit', 'bounce')[(L.call(stub, [(UC_M68K_REG_A1, a)])[UC_M68K_REG_D0] & 0xFF) - 1]
                    for a in (left, left + 2, wall)]
    return out


if __name__ == '__main__':
    args = [a for a in sys.argv[1:] if not a.startswith('--')]
    frames = 2500
    if '--frames' in sys.argv:
        frames = int(sys.argv[sys.argv.index('--frames') + 1]); args.remove(str(frames))
    g = syms('game_low.bin.lst')
    bad = 0
    u = unit_force_ship()
    print('HitByForceOrShip, 20000 random boxes: %s' % ('the same' if not u else 'DIFFERENT in %d, e.g. %s' % (len(u), u[:3])))
    bad += len(u) > 0
    r = unit_reflect()
    want = {0xFF: ['hit', 'hit', 'bounce'], 0: ['hit', 'bounce', 'bounce']}
    print('ReflectHit (a Blaster left, right, a wall): balanced on %s, off %s: %s'
          % (r[0xFF], r[0], 'as it should' if r == want else 'WRONG'))
    bad += r != want
    for n in [int(a) for a in args] or range(1, 9):
        for setting, what in ((False, 'options off'), (True, 'bits stop bullets, full weapons')):
            r = run(n, frames, setting)
            if r is None:
                print('level %d (%s): the same for %d frames' % (n, what, frames))
                continue
            bad += 1
            fr, diff = r
            if isinstance(diff, str):
                print('level %d (%s): frame %d: %s' % (n, what, fr, diff))
                continue
            print('level %d (%s): DIFFERENT at frame %d:' % (n, what, fr))
            for addr, vs, vf in diff:
                print('   $%06X %-30s slow %02X  fast %02X' % (addr, name_of(g, addr) if addr < LEVEL_A else '', vs, vf))
    sys.exit(1 if bad else 0)
