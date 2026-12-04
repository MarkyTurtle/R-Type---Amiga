"""The title menu and the cheats (src/menu.s, src/resident.s), run in the emulator of
tools/screen.py: the engine, the graphics and the title file in memory, the menu at MENU_ORG
and the cheats' hooks at RES_ORG, the title sequence
from its start.  Each case starts from the same saved moment (the title's text typed).

  python3 -I enhanced/tools/test_menu.py      (after build.py; --png DIR saves the screens)"""
import copy, os, struct, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from screen import Title, BUILD, RET
from unicorn.m68k_const import UC_M68K_REG_A7, UC_M68K_REG_D0, UC_M68K_REG_SR

fails = 0


def check(ok, what):
    global fails
    print(('ok    ' if ok else 'FAIL  ') + what)
    fails += not ok


def main():
    png = sys.argv[sys.argv.index('--png') + 1] if '--png' in sys.argv else None
    menu = open(os.path.join(BUILD, 'menu.bin'), 'rb').read()
    resident = open(os.path.join(BUILD, 'resident.bin'), 'rb').read()
    lay = {}
    for line in open(os.path.join(os.path.dirname(BUILD), 'src', 'files.i')):
        p = line.split()
        if len(p) >= 3 and p[1] == 'equ' and p[2].startswith('$'):
            lay[p[0]] = int(p[2][1:], 16)
        elif len(p) >= 3 and p[1] == 'equ' and '+' in p[2] and p[2].split('+')[0] in lay:
            base, off = p[2].split('+')
            lay[p[0]] = lay[base] + int(off)
    files = [(lay['MENU_ORG'], menu), (lay['RES_ORG'], resident)]
    t = Title(extra=files)
    g = t.g
    m = {}                                           # the menu's and resident.s's symbols
    import re
    for lst in ('menu.bin.lst', 'resident.bin.lst'):
        for line in open(os.path.join(BUILD, lst), errors='replace'):
            r = re.match(r'^([A-Za-z_]\w*)\s+A:([0-9A-F]+)', line)
            if r:
                m[r.group(1)] = int(r.group(2), 16)
    state = lambda: t.var('TitleState', 4)
    flags = lambda: t.r8(g['CheatFlags'])

    # the title, typed out
    t.frames(330)
    check(not t.started and t.text(72, 23, 10) == 'start game' and t.text(86, 23, 7) == 'options'
          and t.text(72, 34, 1) == '<' and t.text(110, 33, 9) == ' freeplay',
          'the title: start game (chosen), options, freeplay')
    if png: t.png(os.path.join(png, 'title.png'))
    code = m['MenuHeld'] - lay['RES_ORG']             # resident.s up to its variables
    check(bytes(t.u.mem_read(lay['RES_ORG'], code)) == resident[:code],
          "resident.s intact after the title sequence (nothing else uses RES_ORG)")
    mem = bytes(t.u.mem_read(0, 0x80000)); ctx = t.u.context_save()
    keep = {k: copy.copy(v) for k, v in t.__dict__.items() if k not in ('u', 'g', 'odd')}

    def load():
        t.u.mem_write(0, mem); t.u.context_restore(ctx)
        t.__dict__.update({k: copy.copy(v) for k, v in keep.items()})

    t.press('', True)
    check(t.started, 'fire on start game: the game starts (TitleSequence returns)')
    load(); t.press('D')
    check(t.text(72, 34, 1) == ' ' and t.text(86, 34, 1) == '<', 'down: options chosen')
    load(); t.press('U'); t.press('U')
    check(t.text(72, 34, 1) == '<', 'up twice: start game again')
    load(); left = t.var('TitleDelay', 2)
    t.frames(left - 20); t.press('D'); t.frames(100)
    check(t.text(86, 23, 7) == 'options' and not t.started,
          'a press keeps the title up past its 200 frames')
    load(); t.frames(t.var('TitleDelay', 2) + 100)
    check(t.r8(m['MenuPage']) == 0 and state() == g['St_ShowHighScores'], 'left alone, the title times out to the credits')
    t.press('', True, hold=1, wait=0)
    check(not t.started and t.r8(m['MenuPage']) == 1 and state() == g['St_ShowCredits']
          and t.text(72, 23, 10) == 'start game' and t.text(72, 34, 1) == '<',
          'fire on the credits: the title and its menu at once (not a game)')
    # the same screens as the title arrived at the usual way (letters, text and wipe)
    load(); t.frames(40)
    scr = lambda: (bytes(t.u.mem_read(g['SCREEN_A'] if 'SCREEN_A' in g else 0x2D1BA, 0xDD00)),
                   bytes(t.u.mem_read(g['SCREEN_B'] if 'SCREEN_B' in g else 0x3AEBA, 0xDD00)))
    ref = scr()
    if png: t.png(os.path.join(png, 'title_ref.png'))
    for page, go in (('credits', g['St_ShowHighScores']), ('high scores', g['St_ShowTitle']),
                     ('the letters flying in', g['St_TitleLetters'])):
        load(); t.frames(t.var('TitleDelay', 2) + 2)
        for _ in range(2000):
            if state() == go: break
            t.frames(1)
        t.frames(30)
        t.press('', True, hold=1, wait=0)
        same = scr()
        for k in range(2):
            d = [i for i in range(0xDD00) if same[k][i] != ref[k][i]]
            if d: print('   screen', k, len(d), 'bytes differ, lines', sorted({i // 0xD0 for i in d})[:12])
        check(not t.started and t.r8(m['MenuPage']) == 1 and same[0] == ref[0] and same[1] == ref[1],
              'fire on %s: both screens as the finished title at once' % page)
        if png: t.png(os.path.join(png, 'title_now_%s.png' % page.split()[0]))
        t.frames(3, '', False); t.press('', True)
        check(t.started, '  then fire starts the game')
    # fire while the credits or the high-score table are typed out (pressed from a hook on
    # PrintString: here the typing happens within one frame)
    from unicorn import UC_HOOK_CODE
    from screen import CIAA_PRA
    for page, st in (('credits', g['St_ShowCredits']), ('high scores', g['St_ShowHighScores'])):
        load(); t.frames(t.var('TitleDelay', 2) + 2)
        for _ in range(3000):
            if state() == st and t.r8(g['TitleFadeSteps']) == 0: break
            t.frames(1)
        seen = []
        def typing(uc, addr, size, ud, st=st):
            if state() == st and t.r8(g['TitleFadeSteps']) == 0xFF:
                seen.append(1)
                if len(seen) == 40: t.w8(CIAA_PRA, 0x7F)
        h = t.u.hook_add(UC_HOOK_CODE, typing, begin=g['PrintString'], end=g['PrintString'])
        for _ in range(10):                         # (the fade's last step waits 4 frames)
            t.frames(1)
            if seen: break
        t.u.hook_del(h)
        same = scr()
        check(len(seen) >= 40 and not t.started and t.r8(m['MenuPage']) == 1
              and state() == g['St_ShowCredits'] and same[0] == ref[0] and same[1] == ref[1],
              'fire while the %s are typed: the finished title at once' % page)
        t.frames(3, '', False); t.press('', True)
        check(t.started, '  then fire starts the game')

    # the options page
    load(); t.press('D'); t.press('', True)
    check(t.r8(m['MenuPage']) == 2 and t.text(46, 22, 7) == 'options' and t.text(72, 9, 14) == 'infinite lives'
          and t.text(72, 30, 3) == 'off' and t.text(72, 37, 1) == '<', 'options: the page, infinite lives chosen')
    if png: t.png(os.path.join(png, 'options.png'))
    t.frames(400)
    check(t.r8(m['MenuPage']) == 2 and not t.started, 'options: no time-out')
    t.press('R')
    check(flags() & 2 and t.text(72, 30, 3) == 'on ', 'right: infinite lives on')
    t.press('', True)
    check(not flags() & 2, 'fire: off again')
    t.press('D'); t.press('', True)
    check(flags() & 4 and t.text(82, 30, 2) == 'on', 'invincibility on')
    t.press('D'); t.press('L')
    check(t.r8(m['StartStage']) == 7 and t.text(92, 31, 1) == '8', 'start stage: left from 1 is 8')
    t.press('R'); t.press('R')
    check(t.r8(m['StartStage']) == 1 and t.text(92, 31, 1) == '2', 'start stage: right twice is 2')
    t.press('D'); t.press('R'); t.press('R')
    check(t.r8(m['Weapons']) == 2 and t.text(102, 30, 3) == 'red', 'full weapons: red')
    t.press('D'); t.press('R')
    check(flags() & 1 and t.text(112, 30, 2) == 'on', 'stage skip key on')
    t.press('D')
    check(t.r8(m['SpriteBullets']) and t.text(122, 9, 14) == 'sprite bullets' and t.text(122, 30, 2) == 'on',
          'sprite bullets: on by default')
    t.press('R')
    check(not t.r8(m['SpriteBullets']) and t.text(122, 30, 3) == 'off', 'sprite bullets: off')
    t.press('', True)
    check(t.r8(m['SpriteBullets']) and t.text(122, 30, 3) == 'on ', 'fire: on again')
    t.press('D')
    check(t.r8(m['BitsShield']) and t.text(132, 9, 17) == 'bits stop bullets' and t.text(132, 30, 2) == 'on',
          'bits stop bullets: on by default')
    t.press('L')
    check(not t.r8(m['BitsShield']) and t.text(132, 30, 3) == 'off', 'bits stop bullets: off')
    t.press('R')
    check(t.r8(m['BitsShield']) and t.text(132, 30, 3) == 'on ', 'bits stop bullets: on again')
    t.press('D')
    check(t.r8(m['ShipBox']) and t.text(142, 9, 17) == 'balanced ship box' and t.text(142, 30, 2) == 'on',
          'balanced ship box: on by default')
    t.press('R')
    check(not t.r8(m['ShipBox']) and t.text(142, 30, 3) == 'off', 'balanced ship box: off')
    t.press('R')
    check(t.r8(m['ShipBox']) and t.text(142, 30, 3) == 'on ', 'balanced ship box: on again')
    t.press('D')
    check(t.r8(m['LaserFull']) and t.text(152, 9, 19) == 'red laser full size' and t.text(152, 30, 2) == 'on',
          'red laser full size: on by default')
    t.press('R')
    check(not t.r8(m['LaserFull']) and t.text(152, 30, 3) == 'off', 'red laser full size: off')
    t.press('R')
    check(t.r8(m['LaserFull']) and t.text(152, 30, 3) == 'on ', 'red laser full size: on again')
    t.press('D'); t.press('R'); t.press('R'); t.press('R')
    check(t.r8(m['SoundNum']) == 3 and t.text(162, 30, 2) == '03', 'sound effect: 03')
    t.sounds = []; t.press('', True)
    check(t.sounds == [3], 'fire plays it (PlaySound 3)')
    t.press('L'); t.press('L'); t.press('L'); t.press('L')
    check(t.r8(m['SoundNum']) == 13, 'sound effect: left from 00 is 13')
    if png: t.png(os.path.join(png, 'options_set.png'))
    t.press('D', hold=1, wait=2); t.press('D', hold=1, wait=2)
    check(t.r8(m['MenuItem']) == 0, 'down from exit: back to the top')
    t.press('U'); t.press('R')
    check(t.r8(m['MenuPage']) == 2, 'right on exit does nothing')
    t.press('', True)
    check(t.r8(m['MenuPage']) == 0 and state() in (g['St_TitleStart'], g['St_TitleLetters']), 'fire on exit: the title again')
    t.frames(330)
    check(t.text(110, 33, 9) == 'cheats on' and t.r8(m['MenuPage']) == 1, 'the title says cheats on')
    moves = []
    for _ in range(60):
        t.frames(1, 'D'); moves.append(t.r8(m['MenuItem']))
    flips = sum(a != b for a, b in zip(moves, moves[1:]))
    check(7 <= flips <= 10, 'down held for 60 frames: a move, then repeats after 20 frames, every 5 (%d)' % (flips + 1))

    # fire while the text is typed: the rest at once, and no game
    t2 = Title(extra=files)
    t2.frames(120)
    t2.frames(60, '', True)
    check(not t2.started and t2.text(208, 31, 14) == 'C 1987 by irem' and t2.r8(m['MenuPage']) == 1,
          'fire held while the title types: done at once, no game')
    t2.frames(5, '', True)
    check(not t2.started, 'the held fire is not a press for the menu')
    t2.frames(3, '', False); t2.press('', True)
    check(t2.started, 'released and pressed again: the game starts')

    # the cheats' hooks
    load()
    for st in range(8):
        t.w8(m['StartStage'], st); t.w8(g['CheatFlags'], 0); t.w8(m['Weapons'], 0)
        t.call(lay['MJ_NEWGAME'])
        ok = t.r8(g['Level']) == st and t.r32(g['LevelTablePtr']) == g['LevelTable'] + 10 * st
        if not ok: break
    check(ok, 'NewGame: Level and LevelTablePtr from the start stage (1-8)')
    t.w8(m['StartStage'], 0); t.call(lay['MJ_NEWGAME'])
    check(t.r8(m['CheatUsed']) == 0, '... a game without cheats counts')
    t.w8(g['CheatFlags'], 1); t.call(lay['MJ_NEWGAME'])
    check(t.r8(m['CheatUsed']) != 0, '... with one (here the stage skip), it does not')
    t.w32(g['Score'], 123456)
    r = t.call(lay['MJ_SCORE'])
    check(r[UC_M68K_REG_D0] == 0, 'St_HighScore: no score for the table after cheating')
    t.w8(g['CheatFlags'], 0); t.call(lay['MJ_NEWGAME']); r = t.call(lay['MJ_SCORE'])
    check(r[UC_M68K_REG_D0] == 123456, '... the score otherwise')
    for f, want in ((0, 4), (2, 5)):
        t.w8(g['CheatFlags'], f); t.w16(g['Lives'], 5); t.call(lay['MJ_LOSELIFE'])
        check(t.r16(g['Lives']) == want, 'ShipRespawn: %s' % ('a life lost' if f == 0 else 'infinite lives: none lost'))
    for f, want in ((0, 0xFF), (4, 0)):
        t.w8(g['CheatFlags'], f); t.w8(g['ShipHit'], 0); t.call(lay['MJ_SHIPHIT'])
        check(t.r8(g['ShipHit']) == want, 'a deadly touch: %s' % ('ShipHit set' if f == 0 else 'invincible: not set'))

    def weapons(ret):
        for k in ('ForceActive', 'ForceLevel', 'BitsFlags', 'MissilesEnabled', 'LaserType'):
            t.w8(g[k], 0)
        # jumped to from ResetShipWeapons: the return address on the stack is its caller's
        ctx = t.u.context_save()
        t.w32(0x7FE00, ret)
        t.u.reg_write(UC_M68K_REG_A7, 0x7FE00)
        t.u.emu_start(lay['MJ_WEAPONS'], ret, count=100_000)
        t.u.context_restore(ctx)
        return [t.r8(g[k]) for k in ('ForceActive', 'ForceLevel', 'BitsFlags', 'MissilesEnabled', 'LaserType')], t.r32(g['ForceState'])
    t.w8(m['Weapons'], 3)
    w, fs = weapons(g['SpawnShipArmed'])
    check(w == [0xFF, 3, 3, 0xFF, 2] and fs == g['Force_Reset'],
          'full weapons (yellow) at a ship start: the Force at level 3 coming in, both Bits, missiles, laser 2')
    w, fs = weapons(g['SpawnShipArmed'] + 0x100)
    check(w == [0, 0, 0, 0, 0] and fs == g['Force_Idle'], '... not from the other callers (a death, the ending)')
    t.w8(m['Weapons'], 0)
    w, fs = weapons(g['SpawnShipArmed'])
    check(w == [0, 0, 0, 0, 0] and fs == g['Force_Idle'], '... nor with it off')

    for name, tt in (('the menu runs', t), ('the typing run', t2)):
        check(not tt.odd, '%s: no word or long access at an odd address (a 68000 address error)%s'
              % (name, ''.join(' pc $%X addr $%X' % (pc, a) for pc, a, _ in tt.odd[:3])))

    print('%d failed' % fails if fails else 'all passed')
    sys.exit(1 if fails else 0)


if __name__ == '__main__':
    main()
