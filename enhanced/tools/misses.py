"""Which game frames still get no in-between picture, and why: timing.py's machine on the raster
build, where the scroller writes COLOR00 at every change of work (scroller.s, RASTER_*).  Those
writes give each game frame's timeline: its logic, the wait for the last picture's flip, the
in-between picture (or none), its own picture.  The CPU's time is profiled per game frame and
per phase, and the frames with and without an in-between picture are compared.

    python3 -I enhanced/tools/build.py --raster
    python3 -I enhanced/tools/misses.py 3 7 [--frames N] [--build DIR] [--fixed] [--flat]
    python3 -I enhanced/tools/build.py          (the normal build again)
"""
import os, sys, collections, statistics
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

LOGIC, SCAN, MID, NOW, WAIT = 0xC00, 0xCC0, 0x0C0, 0x00F, 0x000
FIXED = '--fixed' in sys.argv
FLAT = '--flat' in sys.argv                     # by the routine the CPU is in, not the GameFrame one
PHASE = {LOGIC: 'logic', SCAN: 'logic', MID: 'mid', NOW: 'own', WAIT: 'wait'}


def main():
    args = [a for a in sys.argv[1:] if a not in ('--fixed', '--flat')]
    frames, build = 600, None
    if '--frames' in args:
        i = args.index('--frames'); frames = int(args[i + 1]); del args[i:i + 2]
    if '--build' in args:
        i = args.index('--build'); build = args[i + 1]; del args[i:i + 2]
    import screen, timing
    if build:
        screen.BUILD = timing.BUILD = build
    for n in [int(a) for a in args] or [3, 7]:
        report(n, run(timing, n, frames))


def run(timing, n, frames, skip=150):
    class M(timing.Machine):
        def __init__(self, *a, **k):
            super().__init__(*a, **k)
            self.events = []                    # (t, colour)
            self.phase_samples = []             # (tick, phase, Counter)
            self.tick = -1
            self.last = None
            self.stalls = collections.Counter()  # (tick, phase) -> cycles the blitter had the bus

        def cw16(self, a, v):
            super().cw16(a, v)
            if (a & 0x1FE) == 0x180 and self.sample:
                if v == LOGIC and self.last == WAIT:
                    self.tick += 1              # DispFrameDone's end: the next game frame
                self.last = v
                self.events.append((self.t, v))
                self.samples = collections.Counter()
                self.phase_samples.append((self.tick, PHASE.get(v, '?'), self.samples))

    mc = M(n, fixed=FIXED)
    assert mc.mem.r16(mc.g['CopperList']) is not None
    mc.vbls(skip * 2)
    mc.sample = True
    mc.vbls(frames * 2)
    return mc


def ticks(mc):
    """each game frame's timeline from the colour writes"""
    ev = mc.events
    out = []
    i = 0
    while i < len(ev) and not (ev[i][1] == LOGIC and i and ev[i - 1][1] == WAIT):
        i += 1
    while i < len(ev):
        t0 = ev[i][0]
        j = i + 1
        while j < len(ev) and ev[j][1] != WAIT:       # logic (with the map scan) to FrameDone
            j += 1
        if j + 1 >= len(ev):
            break
        t_done = ev[j][0]
        k = j + 1
        nxt = ev[k][1]
        if nxt == LOGIC:                                # no game frame: the last picture again
            i = k
            continue
        rec = dict(start=t0, done=t_done, drawn=ev[k][0], mid=nxt == MID)
        while k < len(ev) and ev[k][1] != NOW:
            if ev[k][1] == MID:
                rec['mid_t'] = ev[k + 1][0] - ev[k][0]
            k += 1
        if k + 1 >= len(ev):
            break
        rec['own_t'] = ev[k + 1][0] - ev[k][0]
        rec['own_start'] = ev[k][0]
        m = k + 1
        while m < len(ev) and not (ev[m][1] == LOGIC and ev[m - 1][1] == WAIT):
            m += 1
        if m >= len(ev):
            break
        rec['end'] = ev[m][0]
        out.append(rec)
        i = m
    return out


def report(n, mc):
    import timing
    VBL, COPER_AT = timing.VBL, timing.COPER_AT
    ts = ticks(mc)
    hit = [r for r in ts if r['mid']]
    miss = [r for r in ts if not r['mid']]
    print('stage %d: %d game frames, %d without an in-between picture (%.1f%%)' % (
        n, len(ts), len(miss), 100.0 * len(miss) / max(1, len(ts))))

    def line(t):                                       # the beam's line, from the flip ($EC)
        return ((t - COPER_AT) % VBL) // 454

    def med(xs):
        return int(statistics.median(xs)) if xs else 0

    for name, rs in (('with', hit), ('without', miss)):
        if not rs:
            continue
        logic = [r['done'] - r['start'] for r in rs]
        wait = [r['drawn'] - r['done'] for r in rs]
        own = [r['own_t'] for r in rs]
        print('  %-7s: logic %dK median (%d-%dK), waited for the flip %dK, own picture %dK; '
              'logic ended %d lines after the flip (median)' % (
                  name, med(logic) // 1000, min(logic) // 1000, max(logic) // 1000,
                  med(wait) // 1000, med(own) // 1000, med([line(r['done']) for r in rs])))
        if name == 'with':
            print('           in-between picture %dK median' % (med([r['mid_t'] for r in rs]) // 1000))
    # why: the logic ran past the flip (late), or too few lines were left
    late = [r for r in miss if r['drawn'] - r['done'] < 2000]
    print('  without: %d ended their logic after the last picture\'s flip (no time left in that '
          'frame), %d while waiting for it' % (len(late), len(miss) - len(late)))
    # where the time went, per phase, frames without against with
    per = {}
    for tick, phase, c in mc.phase_samples:
        per.setdefault((tick, phase), collections.Counter()).update(c)
    tick_at = {}
    tk, last = -1, None
    for t, v in mc.events:
        if v == LOGIC and last == WAIT:
            tk += 1
            tick_at[t] = tk
        last = v
    for phase in ('logic', 'own', 'mid'):
        for name in ('without', 'with'):
            agg, cnt = collections.Counter(), 0
            for r in ts:
                k = tick_at.get(r['start'])
                if k is None or r['mid'] != (name == 'with'):
                    continue
                cnt += 1
                agg.update(per.get((k, phase), collections.Counter()))
            if not cnt or not agg:
                continue
            top = collections.Counter()
            for (t, who), c in agg.items():
                if FLAT:
                    top[who if not who.startswith('(') else t + ' ' + who] += c
                else:
                    top[t + ' ' + who if who.startswith('(') else t] += c
            tot = sum(top.values())
            print('  %s, frames %s: %dK a frame (CPU samples; the interrupts not in it)' % (
                phase, name, tot // cnt // 1000))
            for k, c in top.most_common(16 if FLAT else 7):
                print('      %5.1fK  %s' % (c / cnt / 1000, k))


if __name__ == '__main__':
    main()
