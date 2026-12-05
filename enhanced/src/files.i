;==============================================================================
; The enhanced disk's file ids (the order of the files in FileTable).  The
; build tool (tools/build.py) writes each file's place on the disk into the
; table in stage 2, which copies it to the game's FileTable.
;==============================================================================
FID_BOOT        equ     0       ; title picture + font + stage 2 -> $6EFA0 (bootblock)
FID_MUSIC       equ     1       ; TFMX replay, smpl, mdat -> $52300
FID_GAMELOW     equ     2       ; the engine -> $A4
FID_GAMEMAIN    equ     3       ; the $6000 graphics block -> $6000
FID_SHARED      equ     4       ; title data and jingle player -> $4A300
FID_HISCORE     equ     5       ; the high-score block (512 bytes, stored)
FID_LEVEL1      equ     6       ; level n, parts A and B together -> $4A2E4: FID_LEVEL1 + n - 1
FID_RESIDENT    equ     14      ; the cheats' hooks -> RES_ORG (stage 2, once)
FID_MENU        equ     15      ; the title menu -> MENU_ORG (with the title file)
FID_DISPLAY     equ     16      ; the scroller -> DISP_ORG (LoadLevel, with each level)
NFILES          equ     17

FT_SIZE         equ     12      ; offset.l, length on the disk.l, unpacked end.l

WRITE_BUF       equ     $74000  ; SaveHighScores' MFM track (free at the title)
WRITE_GAP       equ     700     ; words of gap before sector 0
WRITE_WORDS     equ     WRITE_GAP+11*544+2

;==============================================================================
; The cheats and the title menu.
;   resident.s -> RES_ORG, loaded once by stage 2: the cheats' hooks and the
;     settings, in the gap between the object table and the level file at
;     $4A2E4.  (The table is 41 objects, $4935A-$49D47: InitObjects links 40
;     and then clears the next field of a 41st at $49D0A, which becomes the
;     last free object.)
;   menu.s -> MENU_ORG, loaded with the title file every time the title
;     starts (LoadShared): the title menu, at the top of memory, which is free
;     during play (as is the byte loader's MFM buffer between loads).
; The engine reaches them through these jump-table entries (jmp (xxx).l).
;==============================================================================
RES_ORG         equ     $49D48
RES_LIMIT       equ     $4A2E4
MENU_ORG        equ     $7F600
MENU_LIMIT      equ     $80000
MJ_FRAME        equ     MENU_ORG+0      ; TitleLoop, every frame: Z set = start the game
MJ_TITLETEXT    equ     MENU_ORG+6      ; St_TitleText: a4 = the title's text list
MJ_TYPEFIRE     equ     MENU_ORG+12     ; fire while the credits or scores are typed
MJ_PRINTFIRE    equ     RES_ORG+0       ; PrintString: fire speeds the typing up
MJ_NEWGAME      equ     RES_ORG+6       ; NewGame: the start stage
MJ_LOSELIFE     equ     RES_ORG+12      ; ShipRespawn: infinite lives
MJ_SHIPHIT      equ     RES_ORG+18      ; the three ship deaths: invincibility
MJ_WEAPONS      equ     RES_ORG+24      ; ResetShipWeapons (jmp): full weapons
MJ_SCORE        equ     RES_ORG+30      ; St_HighScore: no table entry after cheating
MJ_LOADTITLE    equ     RES_ORG+36      ; LoadShared (jmp): the title file and the menu
MJ_DRAWOBJ      equ     RES_ORG+42      ; ObjAnimDraw (jmp): the object's blit, clipped
MJ_BLITBOB      equ     RES_ORG+48      ; BlitBob (jmp): clipped
MJ_DRAWMAP      equ     RES_ORG+54      ; DrawMap (jmp)
MJ_SETBPL       equ     RES_ORG+60      ; SetBitplanes (jmp)
MJ_CLEARPF      equ     RES_ORG+66      ; ClearPlayfield (jmp): the scroller on or off
MJ_LOADDISP     equ     RES_ORG+72      ; LoadLevel: the scroller's file
MJ_SWAP         equ     RES_ORG+78      ; SwapScreens (jmp): every frame
MJ_FRAMEDONE    equ     RES_ORG+84      ; FrameDone (jmp): the frame drawn
MJ_LOOPWAIT     equ     RES_ORG+90      ; MainLoop: Z clear = the last picture not shown yet
MJ_POOLPOP      equ     RES_ORG+96      ; ObjPoolPop (jmp): a spare object when none is free
MJ_INSERT       equ     RES_ORG+102     ; ObjInsert (jmp): but not the spare
MJ_SPRITES      equ     RES_ORG+108     ; CopperInt's end (jmp): the enemy bullets' sprites
MJ_SHIELD       equ     RES_ORG+114     ; UpdateEnemyBullets (jsr): the Force's BoxTest, then
                                        ;  the Bits' (BitsShield); pops d3-d4/a3
MJ_SHIPMAP      equ     RES_ORG+120     ; ShipHitsMap (jsr): its GetMapCell - the nose, or
                                        ;  two points (Balanced)
MJ_LASERMAP     equ     RES_ORG+126     ; UpdateAntiAirLaser (jsr): its top and bottom against
                                        ;  the map too (Balanced); then d1 + 14, d0 = d6
DISP_ORG        equ     $7DA00          ; the scroller (scroller.s), in play only: past the
DISP_LIMIT      equ     $80000          ;  draw lists, in the MFM buffer's, the high scores'
                                        ;  and the title menu's places (all free in play)
DISP_LOAD       equ     $79A00          ; loaded there (under the MFM buffer and the draw
                                        ;  lists, above every level: build.py checks), then
                                        ;  copied up to DISP_ORG (LoadDisplay)
DJ_DRAWMAP      equ     DISP_ORG+0
DJ_SETBPL       equ     DISP_ORG+6
DJ_ENTER        equ     DISP_ORG+12
DJ_RECBOB       equ     DISP_ORG+18     ; BlitBob in play: onto the draw list
DJ_LEAVE        equ     DISP_ORG+24
DJ_FRAME        equ     DISP_ORG+30
DJ_FRAMEDONE    equ     DISP_ORG+36
DJ_RECOBJ       equ     DISP_ORG+42     ; ObjAnimDraw in play: onto the draw list
DJ_DRAIN        equ     DISP_ORG+48     ; until every picture drawn has been shown
DJ_SPRITES      equ     DISP_ORG+54     ; each frame (CopperInt's end): ForceMap (the Force's
                                        ;  corners against the map), then SprBuild (the
                                        ;  shown picture's bullets into the sprites)
DJ_LASER        equ     DISP_ORG+60     ; LaserMapHook in play: LaserMap, the red laser's top
                                        ;  and bottom (and when fired the cells before the
                                        ;  ship) against the map
DJ_BULLETS      equ     DISP_ORG+66     ; UpdateEnemyBullets (jmp): in play FastBullets, the
                                        ;  same game, the boxes worked out once a frame and
                                        ;  the bullets put on the draw list directly
DJ_FORCESHIP    equ     DISP_ORG+72     ; HitByForceOrShip (jmp): in play FastForceOrShip,
                                        ;  the same tests, the Force's and the ship's boxes
                                        ;  worked out once (again after an interrupt)
DJ_REFLECT      equ     DISP_ORG+78     ; UpdateLasers' animated-cell test (jsr): in play
                                        ;  ReflectHit (with balanced collisions a Blaster's
                                        ;  right half stops the blue laser too)
DRAW_LISTS      equ     $7C000          ; in play: the draw lists (from just under the MFM
                                        ;  buffer's place, used only while loading; 1K
                                        ;  lower since FastBullets, Dec 2026)

; CheatFlags (in the engine, cheats.s): one bit per cheat
CHEATB_SKIP     equ     0               ; N skips the stage
CHEATB_LIVES    equ     1               ; infinite lives
CHEATB_INVINCIBLE equ   2               ; the ship can't be killed
