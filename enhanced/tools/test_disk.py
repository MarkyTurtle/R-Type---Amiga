#!/usr/bin/env python3
"""Run the enhanced disk code in a 68000 emulator (Unicorn) against the built disk
(enhanced/build/rtype.adf, tools/build.py), with tools/floppy.py as the drive:

  1. the bootblock (src/boot.s): first what Kickstart 1.3 checks before it
     runs one (DOS\\0 - it boots no other - and the checksum), then the call
     itself with exec stubbed (AvailMem, AllocMem, OpenDevice, DoIO as Python
     hooks): the boot file's blocks read and squeezed to end at $7A7A0, the
     jump to stage 2 with MemBase / MemLimit / the drive (booted from DF0 and
     from DF1);
  2. stage 2 (src/stage2.s): the title picture unpacked; its VBL handler
     leaving DSKBLK alone (the byteloader polls it); LoadFile for the
     music, the engine and the $6000 block, each unpacked in place with stage
     2 intact;
  3. the engine's LoadFile (src/disk.s): every file, with and without extra
     memory (the second load of a file then comes from the cache, no disk read);
  4. LoadHighScores / SaveHighScores: the default table read back; a changed
     table saved (the track written back is decoded and its checksums checked;
     the other sectors of the track are unchanged) and read back; a damaged
     block keeps the table as it is.

  python3 -I enhanced/tools/test_disk.py
"""
import os, re, struct, sys
from unicorn import UC_HOOK_MEM_READ, UC_HOOK_MEM_WRITE, Uc, UC_ARCH_M68K, UC_MODE_BIG_ENDIAN, UC_HOOK_CODE
from unicorn.m68k_const import (UC_M68K_REG_SR, UC_M68K_REG_D3, UC_CPU_M68K_M68000, UC_M68K_REG_A1, UC_M68K_REG_A6, UC_M68K_REG_A7,
                                UC_M68K_REG_D0, UC_M68K_REG_D1, UC_M68K_REG_D2, UC_M68K_REG_PC)
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import floppy
from screen import layout as files_layout

HERE = os.path.dirname(os.path.abspath(__file__))
ENH = os.path.dirname(HERE)
BUILD = os.path.join(ENH, 'build')
FILES = os.path.join(os.path.dirname(ENH), 'original', 'files')
SLOW = 0xC00000
RET = 0x400                     # a 'stop' the routines return to
fails = 0


def layout():
    v = {}
    for line in open(os.path.join(BUILD, 'layout.i')):
        k, _, x = line.split()
        v[k] = int(x[1:], 16) if x.startswith('$') else int(x)
    return v


def syms(lst):
    d = {}
    for line in open(os.path.join(BUILD, lst), errors='replace'):
        m = re.match(r'^([A-Za-z_]\w*)\s+[A-Z]:([0-9A-F]+)', line)
        if m:
            d[m.group(1)] = int(m.group(2), 16)
    return d


def check(ok, what):
    global fails
    print(('ok    ' if ok else 'FAIL  ') + what)
    fails += not ok


ODD = []
STACK_TOP = 0xF00000        # the tests' stack, outside chip memory: the files reach its top


class Machine:
    def __init__(self, adf, unit=0, slow=False):
        u = self.u = Uc(UC_ARCH_M68K, UC_MODE_BIG_ENDIAN)
        u.ctl_set_cpu_model(UC_CPU_M68K_M68000)
        u.mem_map(0, 0x80000); u.mem_map(0xBFD000, 0x2000); u.mem_map(0xDFF000, 0x1000)
        u.mem_map(STACK_TOP - 0x1000, 0x2000)     # (the tests' stack: no file loads there)
        if slow:
            u.mem_map(SLOW, 0x80000)
        self.w16(RET, 0x4E72); self.w16(RET + 2, 0x2700)       # stop #$2700
        self.adf = bytearray(adf)
        self.fd = WritingFloppy(self, self.adf, unit=unit)
        # a 68000 takes an address error on a word or long access at an odd address;
        # Unicorn doesn't, so every machine logs them (checked at the end)
        def odd(uc, acc, addr, size, value, ud):
            if size > 1 and addr & 1 and len(ODD) < 20:
                ODD.append((uc.reg_read(UC_M68K_REG_PC), addr))
        u.hook_add(UC_HOOK_MEM_READ | UC_HOOK_MEM_WRITE, odd)
    def r8(self, a): return self.u.mem_read(a, 1)[0]
    def r16(self, a): return struct.unpack('>H', bytes(self.u.mem_read(a, 2)))[0]
    def r32(self, a): return struct.unpack('>L', bytes(self.u.mem_read(a, 4)))[0]
    def w8(self, a, v): self.u.mem_write(a, bytes([v & 0xFF]))
    def w16(self, a, v): self.u.mem_write(a, struct.pack('>H', v & 0xFFFF))
    def w32(self, a, v): self.u.mem_write(a, struct.pack('>L', v & 0xFFFFFFFF))
    def mem(self, a, n): return bytes(self.u.mem_read(a, n))

    def call(self, pc, regs=(), sp=None, limit=400_000_000):
        sp = sp or STACK_TOP
        u = self.u
        sp -= 4
        self.w32(sp, RET)
        u.reg_write(UC_M68K_REG_A7, sp)
        for r, v in regs:
            u.reg_write(r, v)
        u.emu_start(pc, RET, count=limit)
        return u.reg_read(UC_M68K_REG_PC)


class WritingFloppy(floppy.Floppy):
    """floppy.Floppy, and a write DMA (DSKLEN bit 14) decoded into the disk:
    every sector found after a $4489 sync, its header and data checksums checked."""
    def __init__(self, *a, **k):
        super().__init__(*a, **k)
        self.writes = []

    def _dsklen(self, uc, acc, addr, size, value, ud):
        v = value & 0xFFFF
        if not v & 0x4000 or not v & 0x8000:
            return super()._dsklen(uc, acc, addr, size, value, ud)
        if not self.armed:
            self.armed = True; return
        self.armed = False
        if not (self.sel and self.motor):
            return
        n, ptr = v & 0x3FFF, self.m.r32(0xDFF020) & 0x1FFFFE
        words = struct.unpack('>%dH' % n, self.m.mem(ptr, n * 2))
        t = self.cyl * 2 + self.side
        got = self.decode(words, t)
        self.writes.append((t, sorted(got)))
        for s, data in got.items():
            off = (t * 11 + s) * 512
            self.adf[off:off + 512] = data
        self.cache.pop(t, None)
        self.m.w16(0xDFF01E, self.m.r16(0xDFF01E) | 0x0002)

    @staticmethod
    def decode(words, track):
        M = 0x55555555
        longs = lambda i, k: [(words[i + 2 * j] << 16 | words[i + 2 * j + 1]) for j in range(k)]
        mfm_ok = all(not (w & (w << 1) & 0xFFFF) for w in words)  # no two 1 bits in a row
        assert mfm_ok, 'the written MFM has adjacent 1 bits'
        out = {}
        i = 0
        while i < len(words) - 540:
            if words[i] == 0x4489 and words[i + 1] == 0x4489:
                b = i + 2
                info = longs(b, 2)
                inf = ((info[0] & M) << 1) | (info[1] & M)
                fmt, trk, sec, gap = inf >> 24, inf >> 16 & 0xFF, inf >> 8 & 0xFF, inf & 0xFF
                hdr = longs(b, 10)
                hck = 0
                for x in hdr:
                    hck ^= x & M
                hc = longs(b + 20, 2)
                assert ((hc[0] & M) << 1 | (hc[1] & M)) == hck, 'header checksum'
                dc = longs(b + 24, 2)
                odd, even = longs(b + 28, 128), longs(b + 28 + 256, 128)
                dck = 0
                for x in odd + even:
                    dck ^= x & M
                assert ((dc[0] & M) << 1 | (dc[1] & M)) == dck, 'data checksum'
                assert fmt == 0xFF and trk == track and gap == 11 - sec, 'sector info'
                out[sec] = b''.join(struct.pack('>L', ((o & M) << 1) | (e & M)) for o, e in zip(odd, even))
                i += 544
            else:
                i += 1
        return out


def expected():
    rd = lambda n: open(os.path.join(FILES, n), 'rb').read()
    tfmx_bin = open(os.path.join(BUILD, 'tfmx.bin'), 'rb').read()   # the enhanced replay (src/tfmx.s)
    exp = {1: (0x52300, tfmx_bin + rd('music_52300.bin')[len(tfmx_bin):]), 2: (0xA4, open(os.path.join(BUILD, 'game_low.bin'), 'rb').read()),
           3: (0x6000, rd('game_main_06000.bin')), 4: (0x4A300, rd('shared_4a300.bin'))}
    for n in range(8):                       # each level: parts A and B assembled together
        exp[6 + n] = (0x4A2E4, open(os.path.join(BUILD, 'level%d.bin' % (n + 1)), 'rb').read())
    exp[14] = (0x49D48, open(os.path.join(BUILD, 'resident.bin'), 'rb').read())  # FID_RESIDENT -> RES_ORG
    exp[15] = (0x7F600, open(os.path.join(BUILD, 'menu.bin'), 'rb').read())      # FID_MENU -> MENU_ORG
    exp[16] = (files_layout()['DISP_LOAD'], open(os.path.join(BUILD, 'display.bin'), 'rb').read())   # FID_DISPLAY -> DISP_LOAD
    return exp


def main():
    adf = open(os.path.join(BUILD, 'rtype.adf'), 'rb').read()
    boot = open(os.path.join(BUILD, 'boot.bin'), 'rb').read()
    g, s2 = syms('game_low.bin.lst'), syms('stage2.bin.lst')
    nfiles = int(re.search(r'^NFILES\s+equ\s+(\d+)', open(os.path.join(HERE, '..', 'src', 'files.i')).read(),
                           re.M).group(1))
    table = boot[s2['S2FileTable'] - layout()['PIC_PACKED']:][:nfiles * 12]
    exp = expected()

    # 1. the bootblock -------------------------------------------------------------
    lay = layout()
    base = lay['PIC_PACKED']                                   # the boot file's first byte
    bb = adf[:1024]
    ck = 0
    for (v,) in struct.iter_unpack('>L', bb):
        ck += v
        if ck > 0xFFFFFFFF:
            ck = (ck & 0xFFFFFFFF) + 1
    check(bb[:4] == b'DOS\0' and ck == 0xFFFFFFFF, 'bootblock: DOS\\0 and its checksum right (Kickstart 1.3 boots it)')
    # (drive, exec version, AttnFlags, memory: fast (address, size) or None, chip's largest block,
    #  expected MemBase, MemLimit)
    cases = ((0, 34, 0x0000, (0xC01230, 0x80000), None, 0xC00000, 0xC81230),   # A500 + 512K slow, 1.3
             (1, 40, 0x0003, None, (0x41230, 0x1BEDD0), 0x80000, 0x200000),   # basic A1200, 3.1
             (0, 34, 0x0000, None, (0x21230, 0x40000), 0, 0))                 # A500 512K, 1.3
    for unit, version, attn, fast, chip, want_base, want_limit in cases:
        m = Machine(adf, unit=unit)
        m.u.mem_write(0x20000, bb)
        EXEC, BOOTREQ, NAME, DEVICE = 0x1000, 0x1300, 0x1200, 0x1100
        UNITS = [0x1400 + 0x40 * k for k in range(4)]
        m.w32(4, EXEC)
        m.w16(EXEC + 0x14, version); m.w16(EXEC + 0x128, attn)
        stubs = {EXEC - 216: 'AvailMem', EXEC - 198: 'AllocMem', EXEC - 444: 'OpenDevice', EXEC - 456: 'DoIO',
                 EXEC - 648: 'CacheControl', EXEC - 204: 'AllocAbs'}
        caches, claims, calls = [], [], []
        for a in stubs:
            m.w16(a, 0x4E75)                                       # rts
        m.u.mem_write(NAME, b'trackdisk.device\0')
        m.w32(DEVICE + 0xA, NAME)
        m.w32(BOOTREQ + 0x14, DEVICE); m.w32(BOOTREQ + 0x18, UNITS[unit])
        reads = []
        def hook(uc, addr, size, ud):
            name = stubs.get(addr)
            if not name:
                return
            d0, d1, a1 = (uc.reg_read(r) for r in (UC_M68K_REG_D0, UC_M68K_REG_D1, UC_M68K_REG_A1))
            calls.append(name + ('/chip' if name == 'AllocMem' and d1 & 2 else ''))
            if name == 'CacheControl': caches.append((d0, d1))
            if name == 'AllocAbs':
                claims.append((a1, d0)); uc.reg_write(UC_M68K_REG_D0, a1)
            if name in ('AvailMem', 'AllocMem'):
                blk = fast if d1 & 4 else chip if d1 & 2 else None
                uc.reg_write(UC_M68K_REG_D0, 0 if not blk else blk[1] if name == 'AvailMem' else blk[0])
            if name == 'OpenDevice':
                ok = d0 in (0, 1)                                  # DF0 and DF1 connected
                if ok: m.w32(a1 + 0x18, UNITS[d0])
                uc.reg_write(UC_M68K_REG_D0, 0 if ok else 0xFF)
            if name == 'DoIO':
                cmd, ln, data, off = m.r16(a1 + 0x1C), m.r32(a1 + 0x24), m.r32(a1 + 0x28), m.r32(a1 + 0x2C)
                if cmd == 2:
                    reads.append((data, ln))
                    m.u.mem_write(data, adf[off:off + ln])
                uc.reg_write(UC_M68K_REG_D0, 0)
        m.u.hook_add(UC_HOOK_CODE, hook)
        org = lay['STAGE2_ORG']
        stop = bytes(m.mem(org, 4))
        m.u.reg_write(UC_M68K_REG_A1, BOOTREQ); m.u.reg_write(UC_M68K_REG_A6, EXEC)
        m.u.reg_write(UC_M68K_REG_A7, STACK_TOP)
        m.u.emu_start(0x2000C, org, count=5_000_000)
        r = [m.u.reg_read(x) for x in (UC_M68K_REG_PC, UC_M68K_REG_D0, UC_M68K_REG_D1, UC_M68K_REG_D2)]
        check(claims and all(a <= ra and ra + rn <= a + n for ra, rn in reads for a, n in claims[:1]),
              'bootblock: the memory it reads into claimed from exec first (AllocAbs $%X, $%X bytes)'
              % (claims[0] if claims else (0, 0)))
        if 'AllocMem/chip' in calls:
            k = calls.index('AllocMem/chip')
            check(not {'OpenDevice', 'DoIO'} & set(calls[k:]),
                  'bootblock: chip memory for the cache taken only after the drive is opened and '
                  'the boot file read (Kickstart 1.x trackdisk needs chip memory meanwhile)')
        check(caches == ([] if version < 37 else [(0, 0xFFFFFFFF)]) and m.u.reg_read(UC_M68K_REG_D3) == attn,
              'bootblock, exec %d: %s, d3 = AttnFlags $%04X for stage 2'
              % (version, 'the caches off (CacheControl 0, all)' if version >= 37 else 'no CacheControl (1.3)', attn))
        check(r[0] == org and r[1] == want_base and r[2] == (want_limit if want_base else r[2]) and r[3] == unit
              and m.mem(base, len(boot)) == boot and base + len(boot) == 0x7A7A0
              and reads and min(a for a, _ in reads) >= 0x6EFA0 and max(a + n for a, n in reads) <= 0x7A7A0,
              'bootblock from DF%d: boot file read within $6EFA0-$7A7A0 and squeezed to $%X-$7A7A0, '
              'stage 2 entered with MemBase $%X, MemLimit $%X, drive %d (%s)'
              % (unit, base, r[1], r[2], r[3], 'slow memory' if fast else 'chip above 512K' if want_base
                 else 'no memory for a cache'))

    # 2. stage 2 ------------------------------------------------------------------
    m = Machine(adf)
    m.u.mem_write(base, boot)
    m.w16(s2['BootDrive'], 0)
    m.u.reg_write(UC_M68K_REG_A1, 0x35FA0)
    m.u.reg_write(UC_M68K_REG_A6, 0)
    from unicorn.m68k_const import UC_M68K_REG_A0
    m.u.reg_write(UC_M68K_REG_A0, base)
    m.call(s2['zx0_decompress'], [(UC_M68K_REG_A0, base), (UC_M68K_REG_A1, 0x35FA0)], sp=0x40B60)
    picture = open(os.path.join(FILES, 'boot_6efa0.bin'), 'rb').read()[:0xA3C0]
    check(m.mem(0x35FA0, 0xA3C0) == picture, 'stage 2: the title picture + font unpacked to $35FA0')
    m.fd.ranges = [(s2['ByteLoader'], s2['zx0_decompress'])]
    # its VBL handler must leave DSKBLK alone: the byteloader polls it (the
    # original's cleared every bit it saw, and the loads never finished)
    m.w16(0xDFF01E, 0x0022)                                    # VERTB and DSKBLK pending
    rte = s2['Level3Int']
    while m.r16(rte) != 0x4E73:                                # run it up to its rte
        rte += 2
    m.u.reg_write(UC_M68K_REG_A7, 0x40B60)
    m.u.emu_start(s2['Level3Int'], rte, count=1_000_000)
    check(m.r16(0xDFF01E) & 0x0002, "stage 2's VBL handler leaves DSKBLK for the byteloader")
    m.w16(0xDFF01E, 0)
    s2start = lay['STAGE2_ORG'] - base
    snapshot = m.mem(lay['STAGE2_ORG'], len(boot) - s2start)    # (its frame counter moved)
    for fid in (1, 2, 3, 14):
        dest, data = exp[fid]
        m.call(s2['LoadFile'], [(UC_M68K_REG_D0, fid), (UC_M68K_REG_D2, dest)], sp=0x40B60)
        now = m.mem(lay['STAGE2_ORG'], len(boot) - s2start)
        state = s2['zx0_decompress'] - 2 - lay['STAGE2_ORG']   # the byteloader's own state word
        changed = [k for k in range(len(now)) if now[k] != snapshot[k] and k not in (state, state + 1)]
        check(m.mem(dest, len(data)) == data, 'stage 2 LoadFile %d -> $%X: unpacked in place' % (fid, dest))
        check(not changed, '... stage 2 intact%s' % ('' if not changed else ' (changed at +$%X)' % changed[0]))

    # 2b. the title music's player (src/tfmx.s) against the original's ------------------
    def tfmx(music, frames=1500, like_68000=False):
        """init, song 0 and frames calls of play -> (writes to the sound chip, bytes of code it
        ran after writing them).  like_68000: Unicorn reuses translated code, so after the
        original patches its own jmp it would run the old one (as a 68020 does); this
        re-translates the code after every patch, as a 68000 behaves"""
        from capstone import Cs, CS_ARCH_M68K, CS_MODE_BIG_ENDIAN, CS_MODE_M68K_000
        md, size = Cs(CS_ARCH_M68K, CS_MODE_BIG_ENDIAN | CS_MODE_M68K_000), {}
        u = Uc(UC_ARCH_M68K, UC_MODE_BIG_ENDIAN)
        u.ctl_set_cpu_model(UC_CPU_M68K_M68000)
        u.mem_map(0, 0x80000); u.mem_map(0xDFF000, 0x1000); u.mem_map(0xBFD000, 0x2000)
        u.mem_map(STACK_TOP - 0x1000, 0x2000)
        u.mem_write(0x52300, music); u.mem_write(0x400, bytes.fromhex('4E722700'))
        chip, wrote, ran = [], set(), set()
        code = (0x52320, 0x53768)
        u.hook_add(UC_HOOK_MEM_WRITE, lambda uc, acc, a, n, v, ud: chip.append((a, n, v & ((1 << 8 * n) - 1))),
                   begin=0xDFF000, end=0xDFFFFF)
        def wr(uc, acc, a, n, v, ud):
            wrote.update(range(a, a + n))
            if like_68000:
                uc.ctl_remove_cache(a & ~0xFFF, (a & ~0xFFF) + 0x1000)
        u.hook_add(UC_HOOK_MEM_WRITE, wr, begin=code[0], end=code[1])
        def ex(uc, a, n, ud):                    # (Unicorn gives only the opcode word's size)
            if a not in size:
                size[a] = next(md.disasm(bytes(uc.mem_read(a, 10)), a)).size
            ran.update(range(a, a + size[a]))
            if like_68000 and wrote & set(range(a, a + size[a])) and stop.get(a) != 'go':
                stop[a] = 'go'; uc.emu_stop()   # patched: translate it again from here
            elif stop.get(a) == 'go':
                stop[a] = None
        stop = {}
        u.hook_add(UC_HOOK_CODE, ex, begin=code[0], end=code[1])
        def call(entry, d0=0, d1=0):
            u.reg_write(UC_M68K_REG_SR, 0x2700); u.reg_write(UC_M68K_REG_A7, STACK_TOP)
            u.mem_write(STACK_TOP, struct.pack('>L', 0x400))
            u.reg_write(UC_M68K_REG_D0, d0); u.reg_write(UC_M68K_REG_D1, d1)
            pc = entry
            while pc != 0x400:
                u.emu_start(pc, 0x400, count=5_000_000)
                pc = u.reg_read(UC_M68K_REG_PC)
                if pc != 0x400:
                    u.ctl_remove_cache(pc & ~0xFFF, (pc & ~0xFFF) + 0x1000)
        call(0x52334, 0x6FD28, 0x53768)                            # init: mdat, smpl
        call(0x5232C, 0)                                           # song 0, the title tune
        for _ in range(frames):
            call(0x52324)                                          # play, once a frame
        return chip, wrote & ran
    o_chip, o_self = tfmx(open(os.path.join(FILES, 'music_52300.bin'), 'rb').read(), like_68000=True)
    e_chip, e_self = tfmx(exp[1][1])
    check(o_self and not e_self, "the title music's player no longer runs code it wrote (the original "
          "patches %d bytes of its jmps, which a 68020 has already fetched)" % len(o_self))
    check(o_chip == e_chip and len(o_chip) > 1000,
          '... and plays the same as the original on a 68000: %d writes to the sound chip over '
          '1500 frames, identical' % len(e_chip))

    # 3. the engine's LoadFile ----------------------------------------------------------
    for slow in (False, True):
        m = Machine(adf, slow=slow)
        m.u.mem_write(0xA4, exp[2][1])
        m.u.mem_write(g['FileTable'], table)
        m.fd.ranges = [(g['ByteLoader'], g['Decrunch'])]
        if slow:
            m.w32(g['CacheBase'], SLOW); m.w32(g['CacheNext'], SLOW); m.w32(g['CacheLimit'], SLOW + 0x80000)
        for rnd in (1, 2):
            for fid in sorted(exp):
                if fid in (1, 2, 3, 14):
                    continue
                dest, data = exp[fid]
                m.u.mem_write(dest, b'\x55' * len(data))
                before = m.fd.reads
                m.call(g['LoadFile'], [(UC_M68K_REG_D0, fid), (UC_M68K_REG_D2, dest)])
                ok = m.mem(dest, len(data)) == data
                cached = slow and rnd == 2
                if cached:
                    ok = ok and m.fd.reads == before
                if not ok or fid in (4, 6, 13, 15):
                    check(ok, 'engine LoadFile %d -> $%X%s%s' % (fid, dest, ' (extra memory)' if slow else '',
                                                                ', from the cache' if cached else ''))
        if slow:
            blocks = lambda k: (struct.unpack_from('>L', table, k * 12 + 4)[0] + 487) // 488 * 512
            check(m.r32(g['CacheNext']) - SLOW == sum(blocks(k) for k in exp if k not in (1, 2, 3, 14)),
                  'the cache holds every packed file once (its blocks)')

    # 3b. LoadLevel's loads, from LevelTable, for every level -----------------------
    m = Machine(adf)
    m.u.mem_write(0xA4, exp[2][1])
    m.u.mem_write(exp[14][0], exp[14][1])          # (the resident file: LoadLevel calls it)
    m.u.mem_write(g['FileTable'], table)
    m.fd.ranges = [(g['ByteLoader'], g['Decrunch'])]
    lst = open(os.path.join(BUILD, 'game_low.bin.lst'), errors='replace').read()
    after = int(re.search(r'00:([0-9A-F]{8}) [0-9A-F]+\s+\d+:\s+bsr\.w\s+Decrunch', lst).group(1), 16) + 4
    loads = []
    m.u.hook_add(UC_HOOK_CODE, lambda uc, a, sz, ud: loads.append(uc.reg_read(UC_M68K_REG_D0) & 0xFFFF),
                 begin=g['LoadFile'], end=g['LoadFile'])
    for n in range(8):
        loads.clear()
        m.w32(g['LevelTablePtr'], g['LevelTable'] + 10 * n)
        m.u.mem_write(0x4A2E4, b'\x55' * 0x30000)
        m.u.reg_write(UC_M68K_REG_A7, STACK_TOP)
        m.u.emu_start(g['LoadLevel'], after, count=400_000_000)
        a = exp[6 + n][1]
        row = struct.unpack_from('>H', exp[2][1], g['LevelTable'] + 10 * n + 8 - 0xA4)[0]
        d = exp[16][1]
        check(m.mem(0x4A2E4, len(a)) == a and m.r16(g['MapWidth']) == row
              and m.r32(g['LevelTablePtr']) == g['LevelTable'] + 10 * (n + 1) and loads == [6 + n, 16]
              and m.mem(exp[16][0], len(d)) == d,
              'LoadLevel, level %d: one file, A and B, at $4A2E4 ($%X bytes), MapWidth $%X; then the '
              'scroller' % (n + 1, len(a), row))

    # 3c. the stage-skip key (CheatKeys, from Level2Int) ---------------------------
    m = Machine(adf)
    m.u.mem_write(0xA4, exp[2][1])
    lc, lst = g['LevelComplete'], open(os.path.join(BUILD, 'game_low.bin.lst'), errors='replace').read()
    site = int(re.search(r'00:([0-9A-F]{8}) [0-9A-F]+\s+\d+:\s+bsr\.w\s+CheatKeys', lst).group(1), 16)
    def key(code, state, level, flags=1):
        """Level2Int from its CheatKeys call to the end of its key tests:
        -> (LevelComplete, Paused)"""
        m.w8(lc, 0); m.w8(g['Paused'], 0); m.w8(g['Level'], level); m.w8(g['CheatFlags'], flags)
        m.w32(g['GameState'], state)
        m.u.reg_write(UC_M68K_REG_D0, code); m.u.reg_write(UC_M68K_REG_A7, STACK_TOP)
        m.u.emu_start(site, site + 22, count=1000)
        return m.r8(lc), m.r8(g['Paused'])
    check(key(0x36, g['St_Playing'], 0) == (0xFF, 0), 'N in play sets LevelComplete (stage skip)')
    check(all(key(0x36, *c)[0] == 0 for c in ((g['St_Playing'], 7), (g['St_LevelFadeIn'], 0),
                                              (g['St_StageClear'], 2), (g['St_Playing'], 0, 0))),
          'N does nothing on stage 8, outside play, or with the skip off')
    check(key(0x19, g['St_Playing'], 0) == (0, 0xFF) and key(0xB6, g['St_Playing'], 0) == (0, 0)
          and key(0x99, g['St_Playing'], 0) == (0, 0), 'P still pauses; key releases do nothing')
    check(g['LevelTable'] == 0x41B4, 'the engine data after the cheat code has not moved (LevelTable at $41B4)')

    # 4. high scores ----------------------------------------------------------------
    m = Machine(adf)
    m.u.mem_write(0xA4, exp[2][1])
    m.u.mem_write(g['FileTable'], table)
    m.fd.ranges = [(g['ByteLoader'], g['Decrunch'])]
    hs = g['HighScores']
    default = m.mem(hs, 400)
    m.u.mem_write(hs, bytes(400))
    m.call(g['LoadHighScores'])
    check(m.mem(hs, 360) == default[:360], 'LoadHighScores: the default table from the disk')
    new = bytes((i * 7 + 3) & 0xFF for i in range(400))
    m.u.mem_write(hs, new)
    hs_off = struct.unpack_from('>L', table, 5 * 12)[0]       # its (one) OFS block
    trk = hs_off // 5632
    before = bytes(m.adf[trk * 5632:(trk + 1) * 5632])
    m.call(g['SaveHighScores'])
    after = bytes(m.adf[trk * 5632:(trk + 1) * 5632])
    blk = hs_off - trk * 5632
    block = after[blk:blk + 512]
    ofs_ok = sum(struct.unpack('>128L', block)) & 0xFFFFFFFF == 0 and block[:24] [:20] == before[blk:blk + 20]
    check(m.fd.writes == [(trk, list(range(11)))] and block[24:24 + 400] == new
          and after[:blk] == before[:blk] and after[blk + 512:] == before[blk + 512:] and ofs_ok,
          'SaveHighScores: track %d written (11 sectors, checksums right), only the block changed, '
          'its OFS header and checksum valid' % trk)
    m.u.mem_write(hs, bytes(400))
    m.call(g['LoadHighScores'])
    check(m.mem(hs, 360) == new[:360], 'LoadHighScores: the saved table read back')
    m.adf[hs_off + 24 + 10] ^= 0xFF                              # a damaged block
    m.fd.cache.clear()
    m.u.mem_write(hs, default)
    m.call(g['LoadHighScores'])
    check(m.mem(hs, 400) == default, 'LoadHighScores: a damaged block leaves the table alone')
    check(not ODD, 'no word or long access at an odd address anywhere (a 68000 address error)%s'
          % ''.join(' pc $%X addr $%X' % x for x in ODD[:3]))
    print('%d failed' % fails if fails else 'all passed')
    sys.exit(1 if fails else 0)


if __name__ == '__main__':
    main()
