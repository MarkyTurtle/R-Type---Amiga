#!/usr/bin/env python3
"""Writes the level music players as source: each level B file's LvMusic block (and level 8's
LvMusicEnd) from its incbin into code and data, with the shared player's names and comments
(src/shared.s, JinglePlayer) where an instruction lines up with one of its.

    python3 original/tools/gen_music.py            # rewrites src/levels/levelN_b.s in place

How:
  - the player's code is found by following it from its entry (branches, bsr, the command
    handler's jumps); the rest of the block is data (variables, songs, patterns);
  - its instructions are lined up with the shared player's (difflib, on the instruction with its
    PC-relative targets left out); where one matches, the shared line's comment comes with it,
    and its targets take the shared label's name (Jingle* -> Mus*, or End* for level 8's ending);
  - the songs and the pattern tables are named from the command handler's lea's (as MUSIC.md
    lists them); patterns are written a row (4 bytes) a line, each pattern labelled.
The result assembles byte for byte to the incbin it replaces (tools/check_levelab.py and
tools/verify.py check it); from then on the level sources are the source of truth.
"""
import os, re, sys, difflib, subprocess
import capstone

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, 'src')
FILES = os.path.join(ROOT, 'files')
md = capstone.Cs(capstone.CS_ARCH_M68K, capstone.CS_MODE_M68K_000)
md.detail = False

# (level, block label, prefix, the songs from MUSIC.md: name -> address)
PLAYERS = [
    (1, 'LvMusic', 'Mus', dict(LevelTune=0x5CD34, BossTune=0x5CDC6, BossLoop=0x5CDDE, StageClear=0x5CEBA, GameOver=0x5CEFC, GameStart=0x5CE20)),
    (2, 'LvMusic', 'Mus', dict(LevelTune=0x5EC38, BossTune=0x5ECEA, BossLoop=0x5ED02, StageClear=0x5ED44, GameOver=0x5ED86)),
    (3, 'LvMusic', 'Mus', dict(LevelTune=0x637C0, BossTune=0x63882, BossLoop=0x6389A, StageClear=0x638DC, GameOver=0x6391E)),
    (4, 'LvMusic', 'Mus', dict(LevelTune=0x52368, BossTune=0x523CA, BossLoop=0x523E2, StageClear=0x52424, GameOver=0x52466)),
    (5, 'LvMusic', 'Mus', dict(TunePatterns=0x534DC, Patterns=0x51EA8, LevelTune=0x51D88, BossTune=0x51DEA, BossLoop=0x51E02, StageClear=0x51E44, GameOver=0x51E86)),
    (6, 'LvMusic', 'Mus', dict(TunePatterns=0x5E4D0, Patterns=0x5CE9C, LevelTune=0x5CCDC, BossTune=0x5CDDE, BossLoop=0x5CDF6, StageClear=0x5CE38, GameOver=0x5CE7A)),
    (7, 'LvMusic', 'Mus', dict(TunePatterns=0x59DBC, Patterns=0x58788, LevelTune=0x585D8, BossTune=0x586CA, BossLoop=0x586E2, StageClear=0x58724, GameOver=0x58766)),
    (8, 'LvMusic', 'Mus', dict(TunePatterns=0x5DC36, Patterns=0x5C602, LevelTune=0x5C532, BossTune=0x5C544, BossLoop=0x5C55C, StageClear=0x5C59E, GameOver=0x5C5E0)),
    (8, 'LvMusicEnd', 'End', dict(EndTune=0x5F570)),
]


# pattern sizes: the 24-row tables, levels 5-8's 16-row level tune, level 8's 32-row ending
PATSIZE = {('Mus', 'Patterns', n): 0x62 for n in range(1, 9)}
PATSIZE.update({('Mus', 'TunePatterns', n): 0x42 for n in range(5, 9)})
PATSIZE[('End', 'Patterns', 8)] = 0x82
# a song row's bytes: the tunes on 2 channels, the jingles and the ending on 4
SONG_ROW = dict(LevelTune=4, BossTune=4, BossLoop=4, StageClear=8, GameOver=8, GameStart=8, EndTune=8)


def key(ins):
    """an instruction without its PC-relative or branch targets"""
    op = re.sub(r'\$[0-9a-f]+\(pc\)', 'PC', ins.op_str)
    if ins.mnemonic[0] == 'b' or ins.mnemonic.startswith('db'):
        op = re.sub(r'\$[0-9a-f]+$', 'T', op)
    return ins.mnemonic + ' ' + op


def target(ins):
    m = re.search(r'\$([0-9a-f]+)\(pc\)', ins.op_str)
    if m:
        return int(m.group(1), 16)
    if ins.mnemonic[0] == 'b' or ins.mnemonic.startswith('db'):
        m = re.search(r'\$([0-9a-f]+)$', ins.op_str)
        if m:
            return int(m.group(1), 16)
    return None


def follow(data, base, entries):
    """the code: followed from the entries; -> {address: instruction}"""
    code, todo = {}, list(entries)
    while todo:
        a = todo.pop()
        while base <= a < base + len(data) and a not in code:
            ins = next(md.disasm(data[a - base:a - base + 10], a), None)
            if ins is None:
                break
            code[a] = ins
            t = target(ins)
            mn = ins.mnemonic
            if t is not None and (mn[0] == 'b' or mn.startswith('db')):
                todo.append(t)
            if mn in ('rts', 'rte') or mn.startswith('bra') or mn.startswith('jmp'):
                break
            a += ins.size
    return code


def shared_template():
    """the shared player: its code (capstone) and, per address, its source line"""
    lst = subprocess.run(['vasmm68k_mot', '-Fbin', '-m68000', '-no-opt', '-quiet', '-o', '/dev/null',
                          '-L', '/dev/stdout', os.path.join(SRC, 'shared.s')],
                         capture_output=True, text=True).stdout
    lines = {}
    names = {}
    for m in re.finditer(r'^00:([0-9A-F]{8}) [0-9A-F]+\s+\d+: (.*)$', lst, re.M):
        a = int(m.group(1), 16)
        if a not in lines:
            lines[a] = m.group(2)
    for m in re.finditer(r'^([A-Za-z_][A-Za-z0-9_]*)\s+A:([0-9A-F]{8})$', lst, re.M):
        names.setdefault(int(m.group(2), 16), m.group(1))
    data = open(os.path.join(FILES, 'shared_4a300.bin'), 'rb').read()[:0x4A78E - 0x4A300]
    code = follow(data, 0x4A300, [0x4A300])
    return code, lines, names


def rename(name, prefix):
    if name.startswith('Jingle'):
        return prefix + name[len('Jingle'):].lstrip('_') if name != 'JinglePlayer' else prefix + 'Player'
    if name == 'NoteTable':
        return prefix + 'Patterns'
    return prefix + name


def comment_of(line):
    i = line.find(';')
    c = line[i:] if i >= 0 else ''
    if re.search(r'one song|same song|the same here|the same either way|picks the song', c):
        return ''                                   # (true of the shared player only)
    return c


def own_comment(line, P):
    """the comments the level players need of their own (first match)"""
    rules = [
        (r'lea\.l\s+%sLevelTune\(pc\)' % P, 'the level tune'),
        (r'lea\.l\s+%sBossTune\(pc\)' % P, 'the boss tune (its first rows play once)'),
        (r'lea\.l\s+%sBossLoop\(pc\)' % P, "the boss tune's loop point"),
        (r'lea\.l\s+%sStageClear\(pc\)' % P, 'the stage-clear jingle'),
        (r'lea\.l\s+%sGameOver\(pc\)' % P, 'the game-over jingle (also any other number)'),
        (r'lea\.l\s+%sGameStart\(pc\)' % P, 'the game-start jingle'),
        (r'lea\.l\s+%sEndTune\(pc\)' % P, 'the ending tune'),
        (r'cmpi\.b\s+#\$2,d4', 'jingle 2 (d4 = 2):'),
        (r'cmpi\.b\s+#\$1,d4', 'jingle 1 (d4 = 1):'),
        (r'tst\.w\s+d1$', 'd1: 0 = the level tune, 1 = the boss tune'),
        (r'lea\.l\s+%sPatternSize\(pc\)' % P, 'the size of a pattern in this song:'),
        (r'move\.w\s+#\$62,\(a0\)', '24 rows: $62 bytes'),
        (r'move\.w\s+#\$42,\(a0\)', '16 rows: $42 bytes'),
        (r'lea\.l\s+%sPatterns\(pc\),a0' % P, 'the 24-row patterns (the boss tune, the jingles)'),
        (r'lea\.l\s+%sTunePatterns\(pc\)' % P, "the level tune's 16-row patterns"),
        (r'lea\.l\s+%sPatternBase\(pc\)' % P, "the song's pattern table"),
        (r'movea\.l\s+%sPatternBase\(pc\),a2' % P, "pattern row 0 of the song's pattern table"),
        (r'mulu\.w\s+\(a0\),d0', "the pattern's offset: its number x the size"),
        (r'mulu\.w\s+#\$82,d0', '130 bytes a pattern (32 rows of 4 + 2)'),
    ]
    for r, c in rules:
        if re.search(r, line):
            return '; ' + c
    return ''


def vasm(ins, labels):
    """capstone -> vasm, targets by label"""
    op = ins.op_str
    def pcrel(m):
        a = int(m.group(1), 16)
        return labels[a] + '(pc)'
    op = re.sub(r'\$([0-9a-f]+)\(pc\)', pcrel, op)
    if ins.mnemonic[0] == 'b' or ins.mnemonic.startswith('db'):
        op = re.sub(r'\$([0-9a-f]+)$', lambda m: labels[int(m.group(1), 16)], op)
    op = re.sub(r'\$([0-9a-f]+)\.([wl])', r'($\1).\2', op)      # absolute: ($x).l
    op = op.replace(', ', ',')
    mn = ins.mnemonic
    if mn == 'moveq':                                         # (vasm: a negative one signed)
        op = re.sub(r'#\$([89a-f][0-9a-f]),', lambda m: '#%d,' % (int(m.group(1), 16) - 256), op)
    if re.match(r'b(tst|clr|set|chg)\.b$', mn) and re.search(r',d[0-7]$', op):
        mn = mn[:-2] + '.l'                                       # (on a data register: long)
    return '                %-8s%s' % (mn, op)


def generate(level, block, prefix, songs, tmpl):
    t_code, t_lines, t_names = tmpl
    path = os.path.join(SRC, 'levels', 'level%d_b.s' % level)
    src = open(path).read()
    m = re.search(r'^%s:\n\s+incbin\s+"(level%d_b_4d300\.bin)",\$([0-9A-F]+),\$([0-9A-F]+)\n' % (block, level), src, re.M)
    assert m, (level, block)
    fname, off, ln = m.group(1), int(m.group(2), 16), int(m.group(3), 16)
    data = open(os.path.join(FILES, fname), 'rb').read()[off:off + ln]
    base = 0x4D300 + off
    code = follow(data, base, [base])
    # line the code up with the shared player's
    la = sorted(code); sa = sorted(t_code)
    lk = [key(code[a]) for a in la]; sk = [key(t_code[a]) for a in sa]
    sm = difflib.SequenceMatcher(None, sk, lk, autojunk=False)
    match = {}
    for blk in sm.get_matching_blocks():
        for i in range(blk.size):
            match[la[blk.b + i]] = sa[blk.a + i]
    # labels: the songs, the shared names through the matches, then by address
    labels = {}
    for nm, a in songs.items():
        labels[a] = prefix + nm
    for i, a in enumerate(la):                       # levels 5-8: the pattern size and table
        ins = code[a]
        if ins.mnemonic == 'mulu.w' and ins.op_str == '(a0), d0':
            labels[target(code[la[i - 1]])] = prefix + 'PatternSize'
        if ins.mnemonic == 'movea.l' and ins.op_str.endswith('(pc), a2'):
            labels[target(ins)] = prefix + 'PatternBase'
    for a, s in match.items():
        tl, ts = target(code[a]), target(t_code[s])
        if tl is None or ts is None or tl in labels:
            continue
        if ts in t_names:
            labels[tl] = rename(t_names[ts], prefix)
    used = set()
    for a in la:
        t = target(code[a])
        if t is not None:
            used.add(t)
    # outside the block (its sample table, periods, samples): the level file's own labels
    blocks = sorted((0x4D300 + int(o, 16), n) for n, o in
                    re.findall(r'^([A-Za-z_][A-Za-z0-9_]*):\n\s+incbin\s+"[^"]+",\$([0-9A-F]+)', src, re.M))
    for t in sorted(used):
        if not (base <= t < base + ln):
            at, n = max(x for x in blocks if x[0] <= t)
            labels[t] = n if t == at else '%s+$%X' % (n, t - at)
    for t in sorted(used):
        if t not in labels:
            labels[t] = '%s_%X' % (prefix, t)
    labels[base] = block                                 # the entry: the level A's name
    names_seen = {}
    for a, n in sorted(labels.items()):
        if not (base <= a < base + ln):
            continue                    # (a name used twice: the second by address)
        if n in names_seen and names_seen[n] != a:
            labels[a] = '%s_%X' % (n, a)
        names_seen.setdefault(labels[a], a)
    # the pattern tables: the Patterns label, and the songs' other pattern bases
    pats = sorted(a for a, n in labels.items() if n.endswith('Patterns') or n.startswith(prefix + 'Patterns'))
    # out
    out = []
    end = base + ln
    a = base
    code_end = max(la) + code[max(la)].size
    while a < end:
        if a in labels and a != base:
            out.append('%s:' % labels[a])
        if a in code:
            ins = code[a]
            line = vasm(ins, labels)
            c = own_comment(line, prefix) or (comment_of(t_lines.get(match.get(a), '')) if a in match else '')
            if out and re.search(r'Patterns\(pc\),a0', out[-1]) and 'move.l  a0,d0' in line:
                c = ''                                  # (the pattern table, not a song)
            out.append(('%-39s %s' % (line, c)) if c else line)
            a += ins.size
            continue
        # data up to the next label or code
        nxt = min([x for x in list(labels) + list(code) if x > a] + [end])
        chunk = data[a - base:nxt - base]
        name = labels.get(a, '')
        if a >= code_end and name.endswith('Patterns'):
            # patterns: a row (sample, note, volume, flags) a line, each ending $FF,$FF
            size = PATSIZE[(prefix, name[len(prefix):], level)]
            for k in range(0, len(chunk), size):
                pat = chunk[k:k + size]
                out.append('; pattern %d' % (k // size))
                r = 0
                while r < len(pat):                 # rows of 4, then the end ($FF,$FF)
                    n = 4 if len(pat) - r >= 4 else len(pat) - r
                    out.append('                dc.b    ' + ','.join('$%02X' % x for x in pat[r:r + n]))
                    r += n
            a = nxt
            continue
        if a >= code_end and name[len(prefix):] in SONG_ROW:
            # a song: a row (pattern, transpose for each channel) a line, ending $FF
            row = SONG_ROW[name[len(prefix):]]
            for r in range(0, len(chunk), row):
                out.append('                dc.b    ' + ','.join('$%02X' % x for x in chunk[r:r + row]))
            a = nxt
            continue
        if a < code_end or len(chunk) % 2:
            # variables in the code: words (or bytes, if odd)
            if len(chunk) % 2 == 0:
                for i in range(0, len(chunk), 16):
                    w = chunk[i:i + 16]
                    out.append('                dc.w    ' + ','.join('$%04X' % (w[j] << 8 | w[j + 1]) for j in range(0, len(w), 2)))
            else:
                for i in range(0, len(chunk), 16):
                    out.append('                dc.b    ' + ','.join('$%02X' % x for x in chunk[i:i + 16]))
        else:
            for i in range(0, len(chunk), 8):
                out.append('                dc.b    ' + ','.join('$%02X' % x for x in chunk[i:i + 8]))
        a = nxt
    return path, m, out, len(match), len(la), labels


HEADERS = {
    'fixed': """; The level's music player: the shared player's code (src/shared.s,
; JinglePlayer: the commands, the rows, the slides and the fade are
; described there) with this level's songs.  d1/d3 start a tune on channels
; 0-1 (MusLevelTune; MusBossTune, looping from MusBossLoop), d4 a jingle on
; all four (MusStageClear, MusGameOver%s).  Patterns are 24 rows ($62
; bytes, MusPatterns).
; Written from the incbin by tools/gen_music.py (names and comments lined up
; with the shared player's); the source of truth from then on.""",
    'var': """; The level's music player: the shared player's code (src/shared.s,
; JinglePlayer: the commands, the rows, the slides and the fade are
; described there) with a pattern table and size for each song
; (MusPatternBase, MusPatternSize): the level tune's patterns are 16 rows
; ($42 bytes, MusTunePatterns), the boss tune's and the jingles' 24 rows
; ($62, MusPatterns).  d1/d3 start a tune on channels 0-1 (MusLevelTune;
; MusBossTune, looping from MusBossLoop), d4 a jingle on all four
; (MusStageClear, MusGameOver).
; Written from the incbin by tools/gen_music.py (names and comments lined up
; with the shared player's); the source of truth from then on.""",
    'end': """; The ending's music player (LV_EndMusic, called through UpdateJingle as
; the shared player is): the shared player's code (src/shared.s, JinglePlayer)
; with 32-row patterns ($82 bytes, EndPatterns) and one song, EndEndTune, on
; all four channels.
; Written from the incbin by tools/gen_music.py (names and comments lined up
; with the shared player's); the source of truth from then on.""",
}


def main():
    tmpl = shared_template()
    for level, block, prefix, songs in PLAYERS:
        path, m, out, nm, nl, labels = generate(level, block, prefix, songs, tmpl)
        print('level %d %s: %d instructions, %d lined up with the shared player\'s' % (level, block, nl, nm))
        src = open(path).read()
        kind = 'end' if prefix == 'End' else ('var' if level >= 5 else 'fixed')
        text = HEADERS[kind] % (', MusGameStart' if level == 1 else '') if kind == 'fixed' else HEADERS[kind]
        head = text + '\n%s:\n' % block
        body = head + '\n'.join(out) + '\n'
        src = src[:m.start()] + body + src[m.end():]
        open(path, 'w').write(src)


if __name__ == '__main__':
    main()
