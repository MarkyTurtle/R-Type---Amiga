#!/usr/bin/env python3
"""Check that a level's parts A and B can be assembled together anywhere (relocated).

usage: python3 -I tools/check_levelab.py [-v] [N ...]  (VASM = vasmm68k_mot; default: every
                                                       level that has a levelN_b.s)
  -v lists the longs in A that fall in B's range but are not pointers, for review

For each level:
  1. A on its own, against B's labels moved by $1000000: every long that changes must change
     by exactly that (a pointer into B), and nothing else may change. Prints how many.
  2. A and B together (LEVEL_AB), B straight after A's TEXT and DATA: A's bytes are the
     original's except for those pointers, now pointing into the moved B; B's bytes are the
     original level B file's, unchanged (B holds no pointers of its own).
  3. The same without the tiles marked LEVEL_TRIM (as the enhanced build assembles it).
  4. Every instruction in A (capstone): each absolute operand into B is a label (moves).
  5. The level's music player(s), run in the original and the moved layout (Unicorn): the
     same writes to the sound chip, so B's own addresses are all PC-relative.
"""
import os, re, struct, subprocess, sys, tempfile
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
VASM = os.environ.get('VASM', 'vasmm68k_mot')
DELTA = 0x1000000                       # (outside the 24-bit address space: no overlap)


def asm(src_text, tmp, name, incs=()):
    p = os.path.join(tmp, name + '.s')
    open(p, 'w').write(src_text)
    out, lst = os.path.join(tmp, name + '.bin'), os.path.join(tmp, name + '.lst')
    r = subprocess.run([VASM, '-Fbin', '-m68000', '-no-opt', '-quiet', '-I', os.path.join(ROOT, 'src'),
                        '-I', os.path.join(ROOT, 'src', 'levels'), '-I', os.path.join(ROOT, 'files'),
                        '-I', tmp, *sum((['-I', i] for i in incs), []), '-L', lst, '-o', out, p],
                       capture_output=True, text=True)
    if r.returncode:
        sys.exit(r.stdout + r.stderr)
    syms = {}
    for line in open(lst, errors='replace'):
        m = re.match(r'^([A-Za-z_]\w*)\s+A:([0-9A-F]+)', line)
        if m:
            syms[m.group(1)] = int(m.group(2), 16)
    return open(out, 'rb').read(), syms


def check(n):
    ok = True
    tmp = tempfile.mkdtemp()
    orig_a = open(os.path.join(ROOT, 'files', 'level%d_a_4a2e4.bin' % n), 'rb').read()
    orig_b = open(os.path.join(ROOT, 'files', 'level%d_b_4d300.bin' % n), 'rb').read()
    _, bsyms = asm('                include "level%d_b.s"\n' % n, tmp, 'b')
    # 1. A against B's labels moved
    with open(os.path.join(tmp, 'level%d_b.i' % n), 'w') as f:
        for k, v in bsyms.items():
            f.write('%s equ $%X\n' % (k, v + DELTA))
    a2, asyms = asm('                include "level%d.s"\n' % n, tmp, 'a')
    diff = [i for i in range(len(orig_a)) if a2[i] != orig_a[i]]
    longs, k = [], 0
    while k < len(orig_a) - 3:
        if (struct.unpack_from('>L', a2, k)[0] - struct.unpack_from('>L', orig_a, k)[0]) & 0xFFFFFFFF == DELTA:
            longs.append(k); k += 4
        else:
            k += 2
    covered = {k + d for k in longs for d in range(4)}
    stray = [i for i in diff if i not in covered]
    print('level %d: %d pointers into B in A' % (n, len(longs)))
    if '-v' in sys.argv:                     # what's left that looks like an address in B
        import bisect
        labs = sorted((v, k) for k, v in asyms.items()); lv = [v for v, _ in labs]
        end = 0x4D300 + len(orig_b)
        left = []
        for k in range(0x1C, asyms['LevelAEnd'] - 0x4A2E4 - 3, 2):
            v = struct.unpack_from('>L', orig_a, k)[0]
            if 0x4D300 <= v < end and a2[k:k + 4] == orig_a[k:k + 4] and v & 0xFFFF >= 0x40:
                i = bisect.bisect_right(lv, 0x4A2E4 + k) - 1
                left.append('%s+%X:$%05X' % (labs[i][1], 0x4A2E4 + k - labs[i][0], v))
        print('  left as they are (code words, hit boxes, step and wave tables): ' + ' '.join(left))
    if stray:
        print('  FAIL: A changes that are not pointers into B at', ', '.join('$%05X' % (0x4A2E4 + i) for i in stray[:8]))
        ok = False
    # 2. together
    both, syms = asm('LEVEL_AB        equ     1\n                include "level%d.s"\n'
                     '                include "level%d_b.s"\n' % (n, n), tmp, 'ab')
    aend, bstart = syms['LevelAEnd'], syms['LvTiles']
    b_off = bstart - 0x4A2E4
    same_b = both[b_off:b_off + len(orig_b)] == orig_b
    print('  together: A $4A2E4-$%05X, B $%05X-$%05X (%d bytes nearer than $4D300)%s'
          % (aend - 1, bstart, bstart + len(orig_b) - 1, 0x4D300 - bstart, '' if same_b else '  FAIL: B differs'))
    a_part = both[:aend - 0x4A2E4]
    moved = bstart - 0x4D300
    bad = []
    for k in longs:
        v0 = struct.unpack_from('>L', orig_a, k)[0]
        if struct.unpack_from('>L', a_part, k)[0] != v0 + moved:
            bad.append(k)
    other = [i for i in range(len(a_part)) if a_part[i] != orig_a[i] and i not in covered]
    if bad or other:
        print('  FAIL: A differs outside its pointers into B' if other else '  FAIL: a pointer not moved')
        ok = False
    # 3. together, without the blocks marked LEVEL_TRIM (tiles nothing shows): B is the
    #    original without them, and A's pointers follow
    trim = [tuple(int(x, 16) for x in m.groups()) for m in re.finditer(
        r'ifnd\s+LEVEL_TRIM[^\n]*\n\s+incbin\s+"[^"]+",\$([0-9A-F]+),\$([0-9A-F]+)',
        open(os.path.join(ROOT, 'src', 'levels', 'level%d_b.s' % n)).read())]
    if trim:
        t, tsyms = asm('LEVEL_AB        equ     1\nLEVEL_TRIM      equ     1\n                include "level%d.s"\n'
                       '                include "level%d_b.s"\n' % (n, n), tmp, 'abt')
        want = bytearray(orig_b)
        for off, ln in sorted(trim, reverse=True):
            del want[off:off + ln]
        b0 = tsyms['LvTiles'] - 0x4A2E4
        same_t = t[b0:] == bytes(want) and t[:aend - 0x4A2E4] != b'' and tsyms['LevelAEnd'] == aend
        print('  trimmed: %d bytes of tiles left out%s' % (sum(l for _, l in trim), '' if same_t else '  FAIL'))
        ok &= same_t
    # 4. every instruction in A: each absolute operand into B moved with it
    from capstone import Cs, CS_ARCH_M68K, CS_MODE_BIG_ENDIAN, CS_MODE_M68K_000
    md = Cs(CS_ARCH_M68K, CS_MODE_BIG_ENDIAN | CS_MODE_M68K_000)
    end = 0x4D300 + len(orig_b)
    nops, stuck = 0, []
    for line in open(os.path.join(tmp, 'a.lst'), errors='replace'):
        m = re.match(r'^00:([0-9A-F]{8}) ([0-9A-F]+)\s+\d+:\s+(\S+)', line)
        if not m or m.group(3).startswith(('dc.', 'incbin', 'ds.', 'dcb')) or m.group(3).endswith(':'):
            continue
        adr, by = int(m.group(1), 16), bytes.fromhex(m.group(2))
        ins = list(md.disasm(by, adr))
        if not ins or re.match(r'^(b[a-z]*|db[a-z]*)$', ins[0].mnemonic):
            continue
        for mm in re.finditer(r'\$([0-9a-f]+)(\(pc\))?', ins[0].op_str):
            v = int(mm.group(1), 16)          # (the listing is of A against the moved labels)
            if not mm.group(2) and 0x4D300 <= v <= end:
                nops += 1
                stuck.append('$%05X %s %s' % (adr, ins[0].mnemonic, ins[0].op_str))   # a number
            elif not mm.group(2) and 0x4D300 <= v - DELTA <= end:
                nops += 1                     # a label into B: moved
    print('  code: %d absolute operands into B, %s' % (nops, 'all labels' if not stuck else 'FAIL: ' + '; '.join(stuck)))
    ok &= not stuck
    # 5. the music player(s), run in both layouts: the same writes to the sound chip
    #    (B's own addresses must be PC-relative)
    lay = both if not trim else t
    lsyms = syms if not trim else tsyms
    for off in (0x44, 0x48) if n == 8 else (0x44,):
        om, nm = struct.unpack_from('>L', orig_a, off)[0], struct.unpack_from('>L', lay, off)[0]
        logs = [music(mem, mus, mus, hi) for mem, mus, hi in
                (([(0x4A2E4, orig_a), (0x4D300, orig_b)], om, end),
                 ([(0x4A2E4, lay)], nm, lsyms['LvEnd']))]
        print('  music player $%05X: %d writes to the sound chip over 3 songs, %s'
              % (om, len(logs[0]), 'the same moved' if logs[0] == logs[1] else 'FAIL: different moved'))
        ok &= logs[0] == logs[1]
    return ok and same_b


def music(mem, entry, lo, hi, frames=300):
    """songs 0-2 of a level's player, each started and run for frames calls as UpdateMusic
    does -> its writes to the custom chips, sample addresses relative to the player"""
    from unicorn import Uc, UC_ARCH_M68K, UC_MODE_BIG_ENDIAN, UC_HOOK_MEM_WRITE
    from unicorn.m68k_const import (UC_CPU_M68K_M68000, UC_M68K_REG_SR, UC_M68K_REG_A7,
                                    UC_M68K_REG_D0, UC_M68K_REG_D1, UC_M68K_REG_D3, UC_M68K_REG_D4)
    out = []
    for song in range(3):
        u = Uc(UC_ARCH_M68K, UC_MODE_BIG_ENDIAN)
        u.ctl_set_cpu_model(UC_CPU_M68K_M68000)
        u.mem_map(0, 0x80000); u.mem_map(0xDFF000, 0x1000); u.mem_map(0xBFD000, 0x2000)
        for a, d in mem:
            u.mem_write(a, d)
        u.mem_write(0x400, bytes.fromhex('4E722700'))       # stop #$2700
        def w(uc, acc, a, size, v, ud):
            v &= (1 << 8 * size) - 1
            out.append((a, size, ('B', v - lo) if size == 4 and lo <= v < hi else v))
        u.hook_add(UC_HOOK_MEM_WRITE, w, begin=0xDFF000, end=0xDFFFFF)
        for k in range(frames + 1):
            u.reg_write(UC_M68K_REG_SR, 0x2700); u.reg_write(UC_M68K_REG_A7, 0x7FF00)
            u.mem_write(0x7FF00, struct.pack('>L', 0x400))
            for r, v in zip((UC_M68K_REG_D0, UC_M68K_REG_D1, UC_M68K_REG_D3, UC_M68K_REG_D4),
                            (0, song, 0xFFFFFFFF, 0) if k == 0 else (0, 2, 2, 0)):
                u.reg_write(r, v)
            u.emu_start(entry, 0x400, count=2_000_000)
    return out


def main():
    ns = [int(a) for a in sys.argv[1:] if a != '-v'] or [n for n in range(1, 9) if os.path.exists(
        os.path.join(ROOT, 'src', 'levels', 'level%d_b.s' % n))]
    ok = all([check(n) for n in ns])
    print('all passed' if ok else 'FAILED')
    sys.exit(0 if ok else 1)


if __name__ == '__main__':
    main()
