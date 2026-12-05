;==============================================================================
; R-Type (enhanced): the corkscrew scroller
;==============================================================================
; Loaded with every level (LoadLevel) to DISP_ORG, the top of memory, which is
; free during play (the title menu and the byte loader's MFM buffer use it
; on the title and while loading).  Used only while a level is playing: from
; StartLevel's ClearPlayfield (DispEnter) until the next ClearPlayfield, for
; the stage-clear, game-over or ending text, or the title (DispLeave).  Those
; screens keep the original's layout.  The resident file's hooks in the
; engine come here while DispMode is set.
;
; The original redraws all 20 x 13 tiles into the back buffer every frame
; (about 128K cycles of a 25 Hz frame, docs/TODO.md).  Here:
;
; Three buffers in the original's screen memory: two shown in turn and a
; pristine one with only the tiles.  A buffer is 208 lines (13 tile rows) of
; 4 interleaved planes x 21 words: the 20 fetched and one never shown.  The
; display's bitplane pointers move on 2 bytes for every 16 pixels scrolled
; (a corkscrew: each plane's line is a row of it; the word scrolled off the
; left of one becomes the hidden 21st word of the one before), so map column
; c of plane-row R is always at buffer + 2c + 42R, the same place in all
; three buffers.  The buffers grow by 2 bytes a column (RUNON at the end).
;
; Each frame, into the buffer being drawn (X; the other shown one is Y):
;  1. what X's list says to copy back from the pristine buffer: the BOBs it
;     had two frames ago, and the tiles that changed while Y was drawn (or
;     the whole buffer, when the list overflowed);
;  2. the visible map (21 columns x 13 rows) against SHADOW, the tile each
;     slot of the pristine buffer holds: a tile that differs (a new column,
;     a tile animation, a destroyed block, a patch) is drawn into the
;     pristine buffer and X, and put on Y's list.  The tile animations run
;     for the 20 visible columns as DrawMap ran them;
;  3. the game's BOBs (DispClipBlit), clipped to what is shown, each one put
;     on X's list.
; SHADOW's slots are the screen's 21 columns; when the scroll moves on a
; column they move with it (ShadowFollow).  A level that loops back (level
; 5's boss) is carried on: the buffers' column goes on to the right
; (LoopShift) while the map is read where ScrollX is.
;
; 50 Hz (enhanced/README.md, "50 Hz"): the BOBs are recorded on draw lists
; (DispRecBob, DispRecObj) at the scroll they were drawn at (DrawSX), and at
; the game frame's end two pictures are drawn - an in-between one, each BOB
; half way from where it was (Render1, RenderMid), then the game frame's own
; - into whichever of two or three shown buffers is free (WaitFree), each
; shown on its frame (Queue, DispFrame).
;
; Also here, as they are only needed in play:
;   - the enemy bullets as hardware sprites (SprInit ... SprForce): fixed
;     bullet slots before and after the engine's sprite data (SPRBUF), only
;     their control words written each frame;
;   - balanced collisions' map tests for the red laser (LaserMap) and the
;     Force (ForceMap), sharing TouchCell.
;   - the enemy bullets' update (FastBullets, UpdateEnemyBullets in play):
;     the same game, its boxes worked out once a game frame and the
;     bullets put on the draw list directly.
;
; Engine symbols below $8000 are reached with short (.w) addresses: two bytes
; less each, which the raster build (RASTER, below) needs to fit below SPRBUF.
;==============================================================================

                include "files.i"
                include "game_syms.i"

; RASTER (build.py --raster, rtype_raster.adf): the background colour shows
; what the CPU is doing - red the game's logic, yellow the map scan and its
; tiles, green the half-way picture, blue the game frame's own, black waiting
; (the copper's COLOR00 write is turned off meanwhile, so the colours run on
; past the top of the frame)
RASTER_LOGIC    equ     $0C00
RASTER_SCAN     equ     $0CC0
RASTER_MID      equ     $00C0
RASTER_NOW      equ     $000F
RASTER_WAIT     equ     $0000
raster          macro
                ifd     RASTER
                move.w  #\1,(CUSTOM+$180).l
                endc
                endm

                org     DISP_ORG

; the jump table (DJ_* in files.i)
                jmp     (DispDrawMap).l
                jmp     (DispSetBitplanes).l
                jmp     (DispEnter).l
                jmp     (DispRecBob).l
                jmp     (DispLeave).l
                jmp     (DispFrame).l
                jmp     (DispFrameDone).l
                jmp     (DispRecObj).l
                jmp     (DispDrain).l
                jmp     (ForceMap).l            ; DJ_SPRITES (ForceMap goes on to SprBuild)
                jmp     (LaserMap).l            ; DJ_LASER
                jmp     (FastBullets).l         ; DJ_BULLETS (UpdateEnemyBullets)
                jmp     (FastForceOrShip).l     ; DJ_FORCESHIP (HitByForceOrShip)
                jmp     (ReflectHit).l          ; DJ_REFLECT (UpdateLasers)

PR_BYTES        equ     42              ; a plane's line: 20 words fetched, 1 hidden
PF_LINE         equ     4*PR_BYTES      ; a line, 168
PF_LINES        equ     208             ; 13 tile rows
PF_COLS         equ     21
PF_ROWS         equ     13
STRIDE          equ     846*PR_BYTES    ; a buffer: 2 + 208 lines + RUNON + 2, in plane-rows
REGION          equ     $2D1BA          ; the original's screens
BASE0           equ     REGION+2        ; (2 bytes before for a BOB's left spill)
BASE1           equ     BASE0+STRIDE
PRIS            equ     BASE1+STRIDE
THIRD           equ     DRAW_LISTS-STRIDE       ; a third shown buffer, where there is room
BASE2           equ     THIRD+2                 ;  (ThreeBufs): just under the draw lists
SHADOW          equ     REGION+3*STRIDE ; PF_ROWS x PF_COLS words
MAXRECT         equ     96
LIST0           equ     SHADOW+PF_ROWS*PF_COLS*2
LIST1           equ     LIST0+MAXRECT*8
LIST2           equ     LIST1+MAXRECT*8
TRIM_TAB        equ     LIST2+MAXRECT*8 ; TrimBob's table: TRIM_N entries of 16 bytes
TRIM_N          equ     128             ;  (the mask, BLTSIZE, the first drawn row's
WORK_END        equ     TRIM_TAB+16*TRIM_N ;  byte, its row, the rows drawn)
                ifgt    WORK_END-$48BBA
                fail    "the buffers and lists are over the screens' memory"
                endc
                ifgt    PF_LINES*PF_LINE+2*270+4-STRIDE   ; (stage 1: 268 columns)
                fail    "no room for the corkscrew's run-on"
                endc
LOOP_MAXCOL     equ     266             ; the buffers' first column at most, a level's
                                        ;  loop carried on (LoopShift): within the above

; a draw (DispClipBlit's list): its key, place in the level, size, graphics
D_CALL          equ     0
D_A0            equ     4
D_A3            equ     8
D_ORD           equ     12
D_X             equ     14
D_Y             equ     16
D_SIZE_W        equ     18
D_GFX           equ     20
D_MASK          equ     24
D_SIZE          equ     28
MAXDRAW         equ     100
ALL_ROWS        equ     94                      ; a whole buffer's copy: 9 blits of 94 rows
                ifne    846-(846/ALL_ROWS)*ALL_ROWS
                fail    "ALL_ROWS doesn't divide a buffer's 846 rows"
                endc
MID_NEAR        equ     32                      ; a draw's move in a game frame, at most,
                                                ;  to be the same one half way
MID_LIST        equ     DRAW_LISTS+2*MAXDRAW*D_SIZE ; the half-way picture: x, y, and the
                                                ;  draw whose graphics (this one's, or the
                                                ;  last game frame's for one held)
SubList         equ     MID_LIST+8*MAXDRAW      ; the copper's detour (BuildSubList), 32 words
; the scroller's variables (DispEnter sets them all up)
VARS            equ     SubList+64
Buf0            equ     VARS                    ; the shown buffers (B_*): two, or three
Buf1            equ     VARS+B_SIZE
Buf2            equ     VARS+2*B_SIZE
CurBufPtr       equ     VARS+3*B_SIZE           ; the buffer being drawn
DrawNow         equ     CurBufPtr+4             ; this game frame's draw list
DrawPrev        equ     DrawNow+4               ;  and the last one's
CopperBack      equ     DrawPrev+4              ; the copper list just past the jump to SubList
ShadowCol       equ     CopperBack+4            ; the first column SHADOW was last for
FirstSlot       equ     ShadowCol+2             ; the first row's slot
CurS            equ     FirstSlot+2             ; this game frame's scroll bytes
CurV            equ     CurS+2                  ;  and the screen's top line in the buffers
RenderLines     equ     CurV+2                  ; how many raster lines the last picture took
HiddenLeft      equ     RenderLines+2           ; the hidden column's tiles still to draw now
CoperCount      equ     HiddenLeft+2            ; copper interrupts (frames)
CoperAtFlip     equ     CoperCount+2            ;  at the last flip
DrawCount       equ     CoperAtFlip+2           ; this game frame's draws
DrawPrevCount   equ     DrawCount+2             ;  the last one's
TickPending     equ     DrawPrevCount+2         ; a game frame to draw (byte)
DrawPtr         equ     TickPending+2           ; the next entry on this game frame's list
DrawEnd         equ     DrawPtr+4               ;  and the list's end
OffX            equ     DrawEnd+4               ; a picture's place: level to screen
OffY            equ     OffX+2
NBufs           equ     OffY+2                  ; shown buffers: 2, or 3 (ThreeBufs)
ShowIdx         equ     NBufs+2                 ; the one on the screen
DrawIdx         equ     ShowIdx+2               ; the one drawn next
Queued          equ     DrawIdx+2               ; pictures drawn, waiting to be shown
LastShowAt      equ     Queued+2                ; the frame (CoperCount) the last one is due
NowStep         equ     LastShowAt+2            ; the game frame's own picture's step
DrawSX          equ     NowStep+2               ; the scroll this game frame's draws were
DrawSY          equ     DrawSX+2                ;  made at (their place in the level less
                                                ;  it: on the screen - level 5's boss
                                                ;  loop changes ScrollX after them)
LoopShift       equ     DrawSY+2                ; added to ScrollX for the buffers' column
LastSX          equ     LoopShift+2             ;  (a level looping back), ScrollX last time
BufCol          equ     LastSX+2                ; 2 x the buffers' first column (long)
LaserLast       equ     BufCol+4                ; the red laser's x last frame (LaserMap)
FB_VARS         equ     LaserLast+2             ; FastBullets' boxes, worked out once a
FB_SX           equ     0                       ;  game frame (each test: k - the bullet's
FB_SY           equ     2                       ;  x or y, unsigned, <= a limit): the ship
FB_SYL          equ     4
FB_FX           equ     6                       ; the Force (FX, FY, FXL, FYL: movem)
FB_FY           equ     8
FB_FXL          equ     10
FB_FYL          equ     12
FB_UX           equ     14                      ; the Bits (UX, UY, LX, LY: movem)
FB_UY           equ     16
FB_LX           equ     18
FB_LY           equ     20
FB_SCX          equ     22                      ; the scroll
FB_SCY          equ     24
FB_BITS         equ     26                      ; the Bits that stop bullets (byte: bit 0
FB_SIZE         equ     28                      ;  the upper, bit 1 the lower)
FC_VARS         equ     FB_VARS+FB_SIZE         ; FastForceOrShip's boxes (words):
FC_FX           equ     FC_VARS                 ;  the Force's x, y (as HitByForceOrShip
FC_FY           equ     FC_VARS+2               ;  has them for BoxTest), width, height;
FC_FW           equ     FC_VARS+4               ;  the ship's x, y, height
FC_FH           equ     FC_VARS+6
FC_SX           equ     FC_VARS+8
FC_SY           equ     FC_VARS+10
FC_SH           equ     FC_VARS+12
FC_VBL          equ     FC_VARS+14              ; VblCountLo and CoperCount when they were
FC_COP          equ     FC_VARS+16              ;  worked out (the interrupts move the
FC_OK           equ     FC_VARS+18              ;  ship and the Force); FC_OK (byte) cleared
VARS_END        equ     FC_VARS+20              ;  each game frame (DispDrawMap)

HIDDEN_TILES    equ     2               ; the hidden column's tiles drawn a game frame (13 in 7)

VIEW_TOP        equ     32              ; the original's buffer: line of the view's top
VIEW_LEFT       equ     48              ; and its x
VIEW_LINES      equ     192
ROW_TABLE       equ     $48BFA          ; the map's row pointers (BuildMapRows)

; a buffer: +0.l base  +4.w scroll bytes  +6.w the line at the top of the
; screen (ScrollY mod 208)  +8.w rects  +10.b all  +12.l its list
B_BASE          equ     0
B_S             equ     4
B_V             equ     6
B_N             equ     8
B_ALL           equ     10
B_LIST          equ     12
B_CON           equ     16              ; its BPLCON1 (the fine scroll it was drawn for)
B_STEP          equ     18              ; drawn, waiting: frames after the last flip before
                                        ;  it may be shown (1; 2 without a half-way picture)
B_SIZE          equ     20
; The enemy bullets as hardware sprites (SpriteBullets, resident.s): at the
; top of the scroller's space, in play only (chip memory).  Each sprite's
; data: SB_K bullet slots, the engine's own (the Force's frame, copied; the
; Bits and the ship, which SpriteHook puts there), SB_K slots more, an end.
; A slot is its control words and a bullet's 6 lines, there from the start;
; each frame only the control words are written, the copper pointed at the
; first slot used, and the first unused one after made the end.
SB_K            equ     4                       ; slots before, and after
SB_SLOT         equ     4+6*4
SB_SLOTS        equ     SB_K*SB_SLOT
SB_STRIDE       equ     2*SB_SLOTS+$A4+4        ; SPR4's to SPR5's (SPR6's to SPR7's)
SB_FREG         equ     2*SB_SLOTS+4+22*4+4     ; a Force sprite's (its frames: 22 lines
                                                ;  at most)
SPRBUF          equ     $80000-(3*SB_STRIDE+SB_R7USE+4*SB_FREG)
SB_R4           equ     SPRBUF                  ; SPR4, SPR5 at SB_STRIDE
SB_E4           equ     SB_R4+SB_SLOTS          ; (SprE4)
SB_R6           equ     SB_R4+2*SB_STRIDE       ; SPR6, SPR7
SB_E6           equ     SB_R6+SB_SLOTS          ; (SprE6)
SB_R7USE        equ     2*SB_SLOTS+$3C+4        ; (SPR6's and SPR7's: the rest is spare)
SB_RF           equ     SB_R6+SB_STRIDE+SB_R7USE ; SPR0-3, SB_FREG apart (from the end
                                                ;  of SPR7's)
SB_REND         equ     SB_RF+4*SB_FREG
SB_PAIRMAX      equ     2*SB_K                  ; bullets in a pair, at most
SB_PAIRSIZE     equ     4+SB_PAIRMAX*4          ; a pair's: count, of them before the
SB_PICSIZE      equ     4*SB_PAIRSIZE           ;  engine's, (SPRxPOS, CTL) by line; a
SB_END          equ     SB_REND                 ;  picture's: its four pairs'; one a shown
                                                ;  buffer
SB_MAP          equ     $490A2                  ; the lines taken, a pair's 17 words each,
SB_PIC          equ     SB_MAP+4*34             ;  and the pictures' lists: in the engine's
                                                ;  SPR4-7 data, unused while ours are
                                                ;  (SpriteHook writes the data again when
                                                ;  it is used; SprRestore the ends)
                ifgt    SB_PIC+3*SB_PICSIZE-$492DA
                fail    "the sprite bullets' lists run past the engine's SPR7 data"
                endc
SB_VARS         equ     SB_R6+2*SB_SLOTS+$3C+4  ; (SPR6's space past its end: the rest)
SB_FORCE        equ     SB_VARS                 ; the engine's SPR0-3 pointers
SB_AFT          equ     SB_FORCE+16             ; the pairs' first slots after (even sprite)
SB_TOP          equ     SB_AFT+16               ; the pairs' tops (SprMakeMap's SprSpan)
SB_CUR          equ     SB_TOP+8                ; the picture's lists
SB_HOFF         equ     SB_CUR+4                ; its HSTART less x: $80 + its delay
SB_FSIZE        equ     SB_HOFF+2               ; a Force sprite's size in SB_FORCE's (0: to do)
SB_NBUL         equ     SB_FSIZE+2              ; the game frame's bullets (first frames)
SB_MAPOK        equ     SB_NBUL+2               ; the picture's line maps made
SB_ON           equ     SB_MAPOK+1              ; our sprite data in use (SprInit)
SB_USE          equ     SB_ON+1                 ; the game frame's bullets as sprites
SB_FCOPY        equ     SB_USE+1                ; the Force's frame to copy whole
SB_OURS         equ     SB_FCOPY+1              ; bullets shown (else the engine's alone)
SB_VEND         equ     SB_OURS+1
                ifgt    SB_VEND-(SB_R6+SB_STRIDE)
                fail    "the sprite bullets' variables run into SPR7's"
                endc
                ifgt    SB_END-DISP_LIMIT
                fail    "the sprite bullets' space runs past DISP_LIMIT"
                endc
BULLET_GFX      equ     $19D90                  ; an enemy bullet's first frame
SB_FROM         equ     6                       ; sprites only for game frames with this
                                                ;  many bullets or more (fewer: as cheap
                                                ;  blitted, without the sprites' costs)
SB_MARGIN       equ     8                       ; lines kept clear round the Force, ship, Bits
                                                ;  (and to whole 16-line words)
                ifgt    VARS_END-DISP_ORG
                fail    "the scroller's variables run into its code"
                endc

;==============================================================================
; DispEnter: from StartLevel's ClearPlayfield.  The three buffers cleared,
; every slot of SHADOW unknown (so the first frame draws every tile), the
; copper's bitplane modulos for the new layout.
;==============================================================================
DispEnter:
                movem.l d0-d7/a0-a6,-(a7)
                lea.l   (CUSTOM).l,a6
                lea.l   (REGION).l,a0
                moveq   #2,d1
.clear:         btst.b  #$6,$2(a6)
                bne.b   .clear
                move.l  #$FFFFFFFF,$44(a6)
                move.l  #$01000000,$40(a6)      ; D only: zeros
                clr.w   $66(a6)
                move.l  a0,$54(a6)
                move.w  #(846<<6)|PF_COLS,$58(a6)
                adda.l  #STRIDE,a0
                dbra    d1,.clear
                moveq   #2,d2                   ; a third shown buffer on this stage?
                moveq   #0,d0
                move.b  (Level).w,d0
                cmp.w   #8,d0
                bcc.b   .two
                lea.l   ThreeBufs(pc),a0
                tst.b   (a0,d0.w)
                beq.b   .two
                moveq   #3,d2
.w3:            btst.b  #$6,$2(a6)
                bne.b   .w3
                move.l  #THIRD,$54(a6)
                move.w  #(846<<6)|PF_COLS,$58(a6)
.two:
                move.w  #$7FFF,(ShadowCol).l    ; (the first frame: all unknown)
                lea.l   (TRIM_TAB).l,a0         ; TrimBob's table empty (a new level's
                moveq   #TRIM_N-1,d0            ;  graphics)
.t:             clr.l   (a0)
                lea.l   16(a0),a0
                dbra    d0,.t
                lea.l   VARS(pc),a0             ; the variables: all 0, then
                moveq   #(VARS_END-VARS)/2,d0
.v:             clr.w   (a0)+
                dbra    d0,.v
                move.l  #BASE0,(Buf0+B_BASE).l
                move.l  #LIST0,(Buf0+B_LIST).l
                move.l  #BASE1,(Buf1+B_BASE).l
                move.l  #LIST1,(Buf1+B_LIST).l
                move.l  #BASE2,(Buf2+B_BASE).l
                move.l  #LIST2,(Buf2+B_LIST).l
                move.w  d2,(NBufs).l            ; Buf0 drawn first; none on the screen yet
                subq.w  #1,d2                   ;  (the last one counts as shown)
                move.w  d2,(ShowIdx).l
                move.l  #Buf0,(CurBufPtr).l
                move.l  #DRAW_LISTS,(DrawNow).l
                move.l  #DRAW_LISTS+MAXDRAW*D_SIZE,(DrawPrev).l
                move.l  #DRAW_LISTS,(DrawPtr).l
                move.l  #DRAW_LISTS+MAXDRAW*D_SIZE,(DrawEnd).l
                move.l  #BASE0,(DrawBuffer).w
                bsr.w   FindWaitEC              ; the copper list's wait for line $EC:
                lea.l   4(a0),a1
                move.l  a1,(CopperBack).l       ;  where SubList goes back to,
                movea.l a0,a1
                lea.l   Buf0(pc),a0
                bsr.w   BuildSubList            ;  SubList (no split yet),
                bsr.w   SprInit                 ; (the sprite bullets: none yet)
                bsr.w   DispFrame
                move.l  #$008A0000,(a1)         ;  and a jump to it (COPJMP2) instead
                bsr.w   FindModulos             ; the bitplane modulos for these buffers
                move.w  #PF_LINE-40,(a0)
                move.w  #PF_LINE-40,(a1)
.w:             btst.b  #$6,$2(a6)
                bne.b   .w
                st.b    (Flip50Hz).w            ; the display flips every frame
                ifd     RASTER
                lea.l   (CopperList).w,a0       ; (the copper's COLOR00 write: a no-op)
.c0:            cmp.w   #$0180,(a0)+
                bne.b   .c0
                move.w  #$01FE,-2(a0)
                endc
                st.b    (DispMode).l            ; ready: the hooks come here now
                movem.l (a7)+,d0-d7/a0-a6
                rts

; DispLeave: from any other ClearPlayfield: the original's layout again.
DispLeave:
                movem.l d0-d2/a0-a1,-(a7)
                clr.b   (Flip50Hz).w            ; (SprBuild stops)
                bsr.w   SprRestore              ; the engine's sprite pointers back
                ifd     RASTER
                lea.l   (CopperList).w,a0       ; (the copper's COLOR00 write back)
.c0:            cmp.w   #$01FE,(a0)+
                bne.b   .c0
                move.w  #$0180,-2(a0)
                move.w  #0,(CUSTOM+$180).l
                endc
                bsr.b   FindWaitEC
                move.l  #$EC01FFFE,(a0)
                bsr.b   FindModulos
                move.w  #$A8,(a0)
                move.w  #$A8,(a1)
                move.l  #SCREEN_A,d0            ; as SetBitplanes left it
                tst.b   (BufferToggle).w
                bne.b   .a
                move.l  #SCREEN_B,d0
.a:             move.l  d0,(DrawBuffer).w
                lea.l   ($48BBA).l,a0           ; and the copper on the other screen, as
                move.w  (FineScrollY).w,d0      ;  SetBitplanes points it (the text screens
                lsl.w   #2,d0                   ;  that follow type into the screens at once,
                move.l  (a0,d0.w),d0            ;  and the ending never flips: without this
                add.l   #$3C8C0,d0              ;  the copper still showed the scroller's
                tst.b   (BufferToggle).w        ;  last buffer)
                bne.b   .b
                add.l   #$2EBC0-$3C8C0,d0
.b:             lea.l   (CopBplPtrs).w,a0
                moveq   #3,d1
                moveq   #52,d2
                jsr     (SetCopperPtrs).w
                move.w  (ScrollBplcon1).w,(CopBplcon1).w
                movem.l (a7)+,d0-d2/a0-a1
                rts

; FindModulos -> a0, a1 = the copper list's BPL1MOD and BPL2MOD values (the
; first, the playfield's)
FindModulos:
                lea.l   (CopperList).w,a0
.f1:            cmp.w   #$0108,(a0)+
                bne.b   .f1
                lea.l   (CopperList).w,a1
.f2:            cmp.w   #$010A,(a1)+
                bne.b   .f2
                rts

; FindWaitEC -> a0 = the copper list's wait for line $EC (or the jump that
; replaced it)
FindWaitEC:
                lea.l   (CopperList).w,a0
.f:             cmp.l   #$EC01FFFE,(a0)
                beq.b   .r
                cmp.l   #$008A0000,(a0)
                beq.b   .r
                addq.l  #4,a0
                bra.b   .f
.r:             rts

; DispFrame: SwapScreens, every frame (at line $EC, after the copper has
; been through SubList): COP2LC back to SubList for the next frame (SubList
; leaves it at its way back), and the ship's update for the next VBL (the
; original gives two at each 25 Hz flip; here a flip can be missed, when a
; half-way picture is late).
; The flips: the next picture waiting is shown when its step's frames have
; passed since the last flip (FrameReady for SwapScreens, which flips and
; clears it; FlipCountdown kept at 0, so its own pacing never stops one).
DispFrame:
                move.l  #SubList,(CUSTOM+$84).l
                addq.w  #1,(CoperCount).l
                move.w  #1,(ShipUpdatesLeft).w  ; the ship moves every frame, flip or not
                clr.w   (FlipCountdown).w
                clr.b   (FrameReady).w
                tst.w   (Queued).l
                beq.b   .r
                movem.l d0/a0,-(a7)
                move.w  ShowIdx(pc),d0
                bsr.b   NextIdx
                bsr.b   BufAt
                move.w  CoperCount(pc),d0
                sub.w   CoperAtFlip(pc),d0
                cmp.w   B_STEP(a0),d0
                blt.b   .no
                st.b    (FrameReady).w
.no:            movem.l (a7)+,d0/a0
.r:             rts

; BufAt: d0.w = a buffer's number -> a0 = it.  NextIdx: d0.w = the number
; after it, round the buffers.
BufAt:          move.w  d0,-(a7)
                mulu.w  #B_SIZE,d0
                lea.l   Buf0(pc),a0
                adda.w  d0,a0
                move.w  (a7)+,d0
                rts
NextIdx:        addq.w  #1,d0
                cmp.w   NBufs(pc),d0
                bcs.b   .r
                moveq   #0,d0
.r:             rts

; WaitFree: until there is a buffer to draw into: no more than NBufs - 2
; pictures waiting (one is on the screen, one is drawn).  Uses d0.
; (FrameReady set while it waits: the interrupt sets it again anyway, and it
; is how the test machines know to flip.)
WaitFree:       move.w  NBufs(pc),d0
                subq.w  #2,d0
                cmp.w   Queued(pc),d0
                bge.b   .r
                st.b    (FrameReady).w
                bra.b   WaitFree
.r:             rts

; DispDrain: until every picture drawn has been shown (ClearPfHook, before
; the buffers change).
DispDrain:      tst.w   (Queued).l
                beq.b   .r
                st.b    (FrameReady).w
                bra.b   DispDrain
.r:             rts

; DueBase -> d0.w: the frame the last picture drawn is shown on (the last
; flip's, if none is waiting; else when it is due).
DueBase:        move.w  CoperAtFlip(pc),d0
                tst.w   (Queued).l
                beq.b   .r
                move.w  LastShowAt(pc),d0
.r:             rts

; Queue: the picture just drawn (into DrawIdx) to be shown, d1.w = its step;
; the next buffer to draw into.  Uses d0-d2, a0.
Queue:          bsr.b   DueBase
                add.w   d1,d0                   ; due: the last one's + its step,
                move.w  CoperCount(pc),d2       ;  or the next frame if that's later
                addq.w  #1,d2
                cmp.w   d0,d2
                ble.b   .due
                move.w  d2,d0
.due:           move.w  d0,(LastShowAt).l
                move.w  DrawIdx(pc),d0
                bsr.b   BufAt
                move.w  d1,B_STEP(a0)
                bsr.b   NextIdx
                move.w  d0,(DrawIdx).l
                addq.w  #1,(Queued).l
                st.b    (FrameReady).w
                rts


;==============================================================================
; The enemy bullets as hardware sprites (SpriteBullets, the options page)
;==============================================================================
; All eight channels are in use: the Force (SPR0-3, two attached pairs), the
; ship and the Bits (SPR4/5: upper Bit, ship's left half, lower Bit chained;
; SPR6/7: ship's right half).  A bullet goes in a pair above or below
; those, as an attached pair, in sprite colours 25-27 (orange $F90, red
; $C00, yellow $FD0 for the playfield's $B70-$D70, $B00, $FF0: all 16 are
; the ship's, Bits' and Force's, so not exact).  Only its rows 4-9 have
; anything in them: 6 lines.
; Each sprite's data is laid out once (SprInit): SB_K bullet slots, the
; engine's (SpriteHook puts the Bits and the ship there; the Force's frame
; is copied in when it changes, SprForce), SB_K slots more, an end.  The
; slots have the bullet's lines already.
; When a picture is drawn (RenderMid) a bullet's first frame tries the pairs
; (SprBullet): lines free of the Force, the ship and the Bits as they are
; now - from the first of them to the last - SB_MARGIN either side (they
; move at 50 Hz, the picture is shown up to two frames later), and of the
; picture's other bullets with a line between; and a slot free on its side.
; One taken goes on the picture's list (SB_PIC, by buffer) and isn't
; blitted; the rest are BOBs as before (and the frames when a bullet breaks
; up).  Each frame (SprBuild, CopperInt's end) the shown picture's bullets
; are only their slots' control words: the copper pointed at the first slot
; used before the engine's, the first unused one after made the end.  A
; bullet that has come to overlap the engine's after all is left out that
; frame.  So the in-between pictures' bullets (half way) are shown the
; same way.  A Bit not owned (x 0, so not seen; the engine parks it at the
; screen's top or bottom) is put next to the ship, out of the bullets' way.
; A Force not shown (x 0) is left out: the copper on the slots after it.

; SprInit: DispEnter.  Our sprite data, if SpriteBullets: the slots' lines,
; SpriteHook given its addresses.
SprInit:        movem.l d0-d3/a0-a2,-(a7)
                clr.b   (SB_ON).l
                clr.w   (SB_NBUL).l
                clr.b   (SB_USE).l
                tst.b   (SpriteBullets).l
                beq.w   .r
                lea.l   SprLay(pc),a2           ; SPR4-7: the slots before and after
                moveq   #3,d3
.s:             movea.l (a2)+,a0                ; before
                movea.l (a2)+,a1                ; after
                move.w  (a2)+,d0                ; (odd)
                bsr.w   SprSlots
                movea.l a1,a0
                bsr.w   SprSlots
                clr.l   (a0)                    ; the end after them
                clr.l   (a1)                    ; (the first after: the end, for now)
                dbra    d3,.s
                lea.l   SB_RF(pc),a0            ; the Force's: before (after: by its
                moveq   #0,d3                   ;  frames' size, SprForce)
.sf:            move.w  d3,d0
                and.w   #1,d0
                bsr.w   SprSlots
                lea.l   SB_FREG-SB_SLOTS(a0),a0
                addq.w  #1,d3
                cmp.w   #4,d3
                bcs.b   .sf
                move.l  #SB_E4+$A4,(SB_AFT+8).l
                move.l  #SB_E6+$3C,(SB_AFT+12).l
                clr.w   (SB_FSIZE).l            ; (the Force's copy: to do)
                clr.l   (SB_FORCE).l
                move.w  sr,-(a7)                ; SpriteHook's addresses, at once
                ori.w   #$0700,sr
                move.l  #SB_E4,(SprE4).l
                move.l  #SB_E6,(SprE6).l
                move.w  #SB_STRIDE,(SprStride).l
                st.b    (SB_ON).l
                bsr.w   SprIdle                 ; (the copper on SPR4-7's data here)
                move.w  (a7)+,sr
                lea.l   (SB_PIC).l,a0           ; no bullets in the pictures (in the
                moveq   #3*4-1,d0               ;  engine's data: now SpriteHook is off
.p:             clr.l   (a0)                    ;  it)
                lea.l   SB_PAIRSIZE(a0),a0
                dbra    d0,.p
.r:             movem.l (a7)+,d0-d3/a0-a2
                rts
; SprLay: SPR4-7's slots before, after, and whether the odd sprite
SprLay:         dc.l    SB_R4,SB_E4+$A4
                dc.w    0
                dc.l    SB_R4+SB_STRIDE,SB_E4+$A4+SB_STRIDE
                dc.w    1
                dc.l    SB_R6,SB_E6+$3C
                dc.w    0
                dc.l    SB_R6+SB_STRIDE,SB_E6+$3C+SB_STRIDE
                dc.w    1

; SprSlots: a0 = SB_K slots: the bullet's lines (d0 = 0: even sprite, planes
; 0/1; else odd, 2/3), the control words 0.  a0 on past them.
SprSlots:       movem.l d1/a1,-(a7)
                lea.l   BulletSprA(pc),a1
                tst.w   d0
                beq.b   .a
                lea.l   BulletSprB(pc),a1
.a:             moveq   #SB_K-1,d1
.l:             clr.l   (a0)+
                move.l  (a1),(a0)+
                move.l  4(a1),(a0)+
                move.l  8(a1),(a0)+
                move.l  12(a1),(a0)+
                move.l  16(a1),(a0)+
                move.l  20(a1),(a0)+
                dbra    d1,.l
                movem.l (a7)+,d1/a1
                rts

; SprRestore: DispLeave.  SpriteHook back on the engine's addresses, the
; copper on the engine's lists.
SprRestore:     movem.l d0-d1/a0-a1,-(a7)
                tst.b   (SB_ON).l
                beq.b   .r
                move.w  sr,-(a7)
                ori.w   #$0700,sr
                clr.b   (SB_ON).l
                move.l  #$490A2,(SprE4).l
                move.l  #$491F2,(SprE6).l
                move.w  #$A8,(SprStride).l
                lea.l   SprChains(pc),a1
                moveq   #4,d0
.c:             move.l  (a1)+,d1
                movea.l d1,a0                   ; (its data: the lists were there - empty
                clr.l   (a0)                    ;  until SpriteHook's next; the end after)
                movea.l 12(a1),a0
                clr.l   (a0)
                bsr.b   SprSetCop
                addq.w  #1,d0
                cmp.w   #8,d0
                bcs.b   .c
                moveq   #0,d0                   ; the Force's: the engine's frame
                lea.l   SB_FORCE(pc),a1
.f:             move.l  (a1)+,d1
                beq.b   .n
                bsr.b   SprSetCop
.n:             addq.w  #1,d0
                cmp.w   #4,d0
                bcs.b   .f
                move.w  (a7)+,sr
.r:             movem.l (a7)+,d0-d1/a0-a1
                rts
SprChains:      dc.l    $490A2,$4914A,$491F2,$4929A     ; SPR4-7 (the engine's)
                dc.l    $49146,$491EE,$4922E,$492D6     ; (their ends)

; SprSetCop: d0.w = a channel, d1.l = a list: the copper's pointer.  Uses a0.
SprSetCop:      cmp.w   #4,d0
                bcc.b   .s
                lea.l   (CopForceSprites).w,a0  ; SPR0PTH's value, PTL's 4 on
                bra.b   .w
.s:             lea.l   (CopSpr4+2-32).l,a0     ; SPR4PTH's value (CopSpr4+2), PTL's 4 on
.w:             move.w  d0,-(a7)
                lsl.w   #3,d0
                adda.w  d0,a0
                move.w  (a7)+,d0
                swap    d1
                move.w  d1,(a0)
                swap    d1
                move.w  d1,4(a0)
                rts

; SprPicStart: RenderMid, after Bring: the picture (DrawIdx) has no bullets
; yet; its HSTART offset; its line maps made at its first bullet.
SprPicStart:    tst.b   (SB_ON).l               ; (the lists are in the engine's data)
                beq.b   .o
                movem.l d2/a2,-(a7)
                bsr.b   SprPicList
                move.l  a2,(SB_CUR).l
                clr.l   (a2)                    ; (its pairs: none)
                clr.l   SB_PAIRSIZE(a2)
                clr.l   2*SB_PAIRSIZE(a2)
                clr.l   3*SB_PAIRSIZE(a2)
                clr.b   (SB_MAPOK).l
                move.w  B_CON(a5),d2            ; HSTART: where a blit's first pixel
                and.w   #15,d2                  ;  shows, $81 + x + the delay, less the
                add.w   #$80,d2                 ;  sprite's one
                move.w  d2,(SB_HOFF).l
                movem.l (a7)+,d2/a2
.o:             rts

; SprPicList -> a2 = the picture being drawn's bullet list (SB_PIC, DrawIdx).
; Uses d2.
SprPicList:     move.w  DrawIdx(pc),d2
                mulu.w  #SB_PICSIZE,d2
                lea.l   (SB_PIC).l,a2
                adda.w  d2,a2
                rts

; SprSpan: d0.w = a pair (0-3) -> d4 = the first line of the engine's in
; it (VSTART), d5 = the line after its last (VSTOP), from where the engine
; puts them; 0, 0: none (the Force at x 0, not shown: every bullet after).
; A Bit not owned as SprBuild puts it, next to the ship.  Uses a0.
SprSpan:        cmp.w   #2,d0
                bcc.b   .b
                cmpi.w  #$60,(ForcePos).w       ; the Force (at x 0: not shown)
                bcs.b   .none
                moveq   #0,d5
                move.b  (ForceAnimLevel).w,d5   ; (its height, as UpdateForce's)
                lsl.w   #4,d5
                lea.l   (ForceAnimTable).w,a0
                move.w  $E(a0,d5.w),d5
                move.w  (ForceY).w,d4
                add.w   d4,d5
                rts
.b:             move.w  (ShipY).w,d4            ; the ship
                moveq   #14,d5
                add.w   d4,d5
                cmp.w   #3,d0
                beq.b   .r
                sub.w   #13,d4                  ; with the Bits (not owned: next to it)
                add.w   #13,d5
                btst.b  #0,(BitsFlags).w
                beq.b   .u
                move.w  (UpperBitY).w,d4
.u:             btst.b  #1,(BitsFlags).w
                beq.b   .r
                moveq   #12,d5
                add.w   (LowerBitY).w,d5
.r:             rts
.none:          moveq   #0,d4
                moveq   #0,d5
                rts

; SprSetV: a0 = a segment of SPR4: its lines d1 .. d2 (VSTOP), in SPR5's too
SprSetV:        movem.l d1-d3,-(a7)
                moveq   #1,d3
.l:             move.b  d1,(a0)
                move.b  d2,2(a0)
                andi.b  #$F9,3(a0)
                btst    #8,d1
                beq.b   .a
                bset.b  #2,3(a0)
.a:             btst    #8,d2
                beq.b   .b
                bset.b  #1,3(a0)
.b:             lea.l   SB_STRIDE(a0),a0
                dbra    d3,.l
                lea.l   -2*SB_STRIDE(a0),a0
                movem.l (a7)+,d1-d3
                rts

; SprMakeMap: a picture's line maps, at its first bullet: in each pair the
; lines from the first of the engine's (the Force; the Bits and the ship;
; the ship) to the last, SB_MARGIN either side, to whole words; and the
; pairs' tops (SB_TOP).
SprMakeMap:     movem.l d0/d3-d5/a0-a2,-(a7)
                st.b    (SB_MAPOK).l
                lea.l   (SB_MAP).l,a1
                moveq   #34-1,d0                ; (4 pairs x 34 bytes)
.c:             clr.l   (a1)+
                dbra    d0,.c
                lea.l   (SB_MAP).l,a2
                moveq   #0,d0
.p:             bsr.w   SprSpan
                move.w  d0,d3
                add.w   d3,d3
                lea.l   SB_TOP(pc),a1
                move.w  d4,(a1,d3.w)
                cmp.w   #2,d0                   ; (the Force not copied: none in its
                bcc.b   .e                      ;  pairs - every line taken)
                tst.w   (SB_FSIZE).l
                bne.b   .e
                moveq   #0,d4
                move.w  #255,d5
                bra.b   .hi
.e:             tst.w   d4
                beq.b   .n                      ; (none: nothing in the way)
                sub.w   #SB_MARGIN,d4           ; whole words, with a margin
                bpl.b   .lo
                moveq   #0,d4
.lo:            cmp.w   #255,d4
                bgt.b   .n
                add.w   #SB_MARGIN,d5
                cmp.w   #255,d5
                ble.b   .hi
                move.w  #255,d5
.hi:            lsr.w   #4,d4
                lsr.w   #4,d5
                sub.w   d4,d5
                add.w   d4,d4
                lea.l   (a2,d4.w),a1
.fill:          move.w  #-1,(a1)+
                dbra    d5,.fill
.n:             lea.l   34(a2),a2
                addq.w  #1,d0
                cmp.w   #4,d0
                bcs.b   .p
                movem.l (a7)+,d0/d3-d5/a0-a2
                rts

; SprBullet: RenderMid, an enemy bullet at d0 (x, the buffer's pixels from
; the fetch, as for its blit), d3 (the screen's line): onto this picture's
; sprite bullets if a pair has its lines free (VSTART - 1 .. VSTOP: eight
; bits, in two words of a pair's line map) and a slot on that side of the
; engine's; into the pair's list by line.  Z set: taken (not blitted).
; Uses d1, d2, d4, d5, d7, a2, a3 (RenderMid sets them after).
SPRTRY          macro                           ; (pair \1)
                move.l  34*\1(a3,d7.w),d4       ; its lines free?
                and.l   d5,d4
                bne.b   .n\1
                cmp.w   (SB_TOP+2*\1).l,d1      ; a slot on its side?
                bcc.b   .a\1
                cmpi.w  #SB_K,\1*SB_PAIRSIZE+2(a2)
                bcs.b   .b\1
                bra.b   .n\1
.a\1:           move.w  \1*SB_PAIRSIZE(a2),d4
                sub.w   \1*SB_PAIRSIZE+2(a2),d4
                cmp.w   #SB_K,d4
                bcs.b   .t\1
                bra.b   .n\1
.b\1:           addq.w  #1,\1*SB_PAIRSIZE+2(a2)
.t\1:           or.l    d5,34*\1(a3,d7.w)
                lea.l   \1*SB_PAIRSIZE(a2),a2
                bra.w   .take
.n\1:
                endm
SprBullet:      move.w  d3,d1
                addq.w  #4,d1                   ; rows 4-9: lines d1 .. d1 + 5
                bmi.w   .no                     ; (cut at the top or the bottom: a BOB)
                cmp.w   #VIEW_LINES-6,d1
                bgt.w   .no
                add.w   #$2C,d1                 ; d1 = VSTART
                move.w  d0,d2
                add.w   SB_HOFF(pc),d2          ; d2 = HSTART
                cmp.w   #$1FF,d2
                bhi.w   .no
                tst.b   (SB_MAPOK).l
                bne.b   .m
                bsr.w   SprMakeMap
.m:             movea.l SB_CUR(pc),a2           ; a2 = the picture's pairs
                move.w  d1,d7                   ; the lines' word and mask
                subq.w  #1,d7
                moveq   #15,d4
                and.w   d7,d4
                move.l  #$FF000000,d5           ; (VSTART - 1 .. VSTOP)
                lsr.l   d4,d5
                lsr.w   #4,d7
                add.w   d7,d7                   ; d7 = the word's byte in a map
                lea.l   (SB_MAP).l,a3
                SPRTRY  0
                SPRTRY  1
                SPRTRY  2
                SPRTRY  3
.no:            moveq   #1,d4                   ; (Z clear)
                rts
.take:          move.w  d1,d5                   ; its control words: SPRxPOS
                lsl.w   #8,d5                   ;  (VSTART, HSTART >> 1)
                move.w  d2,d7
                lsr.w   #1,d7
                move.b  d7,d5
                move.w  d1,d7                   ;  and SPRxCTL (VSTOP, HSTART's bit 0)
                addq.w  #6,d7
                lsl.w   #8,d7
                btst    #0,d2
                beq.b   .c
                addq.w  #1,d7
.c:             move.w  (a2),d4                 ; in by its line (SPRxPOS's order)
                addq.w  #1,(a2)
                addq.l  #4,a2
                lsl.w   #2,d4
                adda.w  d4,a2                   ; a2 = past the last
.ins:           tst.w   d4
                beq.b   .put
                cmp.w   -4(a2),d5               ; the one before lower down: on one
                bcc.b   .put
                move.l  -4(a2),(a2)
                subq.l  #4,a2
                subq.w  #4,d4
                bra.b   .ins
.put:           move.w  d5,(a2)+
                move.w  d7,(a2)
                moveq   #0,d4                   ; (Z set)
                rts

; SprBuild: CopperInt's end, every frame in play (SpriteHook): the Bits not
; owned next to the ship; the Force's frame; the shown picture's bullets
; into their slots.  All registers free.
SprBuild:       tst.b   (SB_ON).l
                beq.w   .r
                tst.b   (Flip50Hz).w            ; (DispLeave going on)
                beq.w   .r
                move.w  ShowIdx(pc),d0          ; the picture on the screen: bullets?
                mulu.w  #SB_PICSIZE,d0
                lea.l   (SB_PIC).l,a3
                adda.w  d0,a3                   ; a3 = its pairs' lists
                move.w  (a3),d0
                or.w    SB_PAIRSIZE(a3),d0
                or.w    2*SB_PAIRSIZE(a3),d0
                or.w    3*SB_PAIRSIZE(a3),d0
                bne.b   .on
                tst.b   (SB_OURS).l             ; none: the engine's alone (nothing to
                beq.w   .r                      ;  do if so already)
                bra.w   SprIdle
.on:            st.b    (SB_OURS).l
                move.w  (ShipY).w,d3            ; Bits not owned: next to the ship
                btst.b  #0,(BitsFlags).w
                bne.b   .ub
                move.w  d3,d1
                sub.w   #13,d1
                move.w  d3,d2
                subq.w  #1,d2
                lea.l   SB_E4(pc),a0
                bsr.w   SprSetV
.ub:            btst.b  #1,(BitsFlags).w
                bne.b   .lb
                move.w  d3,d1
                add.w   #15,d1
                moveq   #12,d2
                add.w   d1,d2
                lea.l   (SB_E4+$70).l,a0
                bsr.w   SprSetV
.lb:            bsr.w   SprForce
                lea.l   SprPairs(pc),a4
                moveq   #0,d7                   ; d7 = the pair
.pair:          movea.l (a4)+,a0                ; a0 = its even sprite's first slot
                moveq   #0,d1
                move.w  (a4)+,d1                ; d1 = its odd sprite's, less it
                movea.l (a4)+,a1                ; a1 = its copper pointers
                cmp.w   #2,d7                   ; (the Force not copied: the engine's
                bcc.b   .go                     ;  frame)
                tst.w   (SB_FSIZE).l
                bne.b   .go
                move.w  d7,d0
                lsl.w   #3,d0
                lea.l   SB_FORCE(pc),a0
                move.l  4(a0,d0.w),d2
                movea.l (a0,d0.w),a0
                move.l  a0,d0
                bra.b   .cp2
.go:            lea.l   4(a3),a2                ; a2 = its bullets (by line)
                move.w  (a3),d6
                bne.b   .some
                moveq   #0,d3                   ; none: the copper on the engine's, the
                lea.l   SB_SLOTS(a0),a0         ;  first slot after it the end
                bra.b   .cop
.some:          move.w  d7,d0
                bsr.w   SprSpan                 ; d4 = its top, d5 its bottom (uses a0)
                movea.l -10(a4),a0
                move.w  2(a3),d3                ; d3 = those before the engine's
                sub.w   d3,d6                   ; d6 = those after
                move.w  d3,d0
                lsl.w   #2,d0
                lea.l   (a2,d0.w),a5            ; a5 = the first after
                tst.w   d4
                bne.b   .sh
                movea.l a2,a5                   ; (none of the engine's: all after, the
                add.w   d3,d6                   ;  copper on the slots after it)
                moveq   #0,d3
                move.w  d7,d0
                lsl.w   #2,d0
                lea.l   SB_AFT(pc),a0
                movea.l (a0,d0.w),a0
                bra.b   .cop
.sh:            tst.w   d3                      ; those before that have come to
                beq.b   .k                      ;  overlap: left out (the last)
                move.w  d4,d2
                subq.w  #7,d2                   ; (VSTART + 6 before the top)
                cmp.w   #255,d2
                bhi.b   .k
.dr:            cmp.b   -4(a2,d0.w),d2          ; (SPRxPOS's high byte: VSTART)
                bcc.b   .k
                subq.w  #4,d0
                subq.w  #1,d3
                bne.b   .dr
.k:             moveq   #SB_K,d0                ; the first slot used
                sub.w   d3,d0
                move.w  d0,d2                   ; (x 28)
                lsl.w   #5,d0
                lsl.w   #2,d2
                sub.w   d2,d0
                adda.w  d0,a0
.cop:           move.l  a0,d0                   ; the copper: the pair's two pointers
                move.l  a0,d2
                add.l   d1,d2
.cp2:           move.w  d0,4(a1)
                swap    d0
                move.w  d0,(a1)
                move.w  d2,12(a1)
                swap    d2
                move.w  d2,8(a1)
                cmp.w   #2,d7
                bcc.b   .wr
                tst.w   (SB_FSIZE).l
                beq.b   .full
.wr:            bra.b   .wb                     ; those before: their control words
.lw:            move.l  (a2)+,d0
                move.l  d0,(a0)
                bset    #7,d0                   ; (the odd: ATTACH)
                move.l  d0,(a0,d1.w)
                lea.l   SB_SLOT(a0),a0
.wb:            dbra    d3,.lw
                move.w  d7,d0                   ; after: past those that overlap
                lsl.w   #2,d0
                lea.l   SB_AFT(pc),a0
                movea.l (a0,d0.w),a0
                moveq   #SB_K,d3                ; (d3: slots left)
                movea.l a5,a2
                cmp.w   #255,d5                 ; (its bottom past the bullets' lines)
                bls.b   .wa
                move.w  #255,d5
                bra.b   .wa
.la:            cmp.b   (a2),d5                 ; (SPRxPOS's high byte: VSTART)
                bcc.b   .skip
                tst.w   d3
                beq.b   .full
                subq.w  #1,d3
                move.l  (a2)+,d0
                move.l  d0,(a0)
                bset    #7,d0
                move.l  d0,(a0,d1.w)
                lea.l   SB_SLOT(a0),a0
                bra.b   .wa
.skip:          addq.l  #4,a2
.wa:            dbra    d6,.la
                tst.w   d3
                beq.b   .full
                clr.l   (a0)                    ; the first unused: the end
                clr.l   (a0,d1.w)
.full:          lea.l   SB_PAIRSIZE(a3),a3
                addq.w  #1,d7
                cmp.w   #4,d7
                bcs.w   .pair
.r:             rts
; SprPairs: each pair's even sprite's first slot, its odd sprite's offset,
; its copper pointers (SPRxPTH's value; PTL's 4 on; the odd's 8 on)
SprPairs:       dc.l    SB_RF
                dc.w    SB_FREG
                dc.l    CopForceSprites
                dc.l    SB_RF+2*SB_FREG
                dc.w    SB_FREG
                dc.l    CopForceSprites+16
                dc.l    SB_R4
                dc.w    SB_STRIDE
                dc.l    CopSpr4+2
                dc.l    SB_R6
                dc.w    SB_STRIDE
                dc.l    CopSpr4+2+16

; SprIdle: no bullets shown: the copper on the engine's alone - SPR4-7 its
; data here, the slots after it the end; the Force's frames where they are.
SprIdle:        movem.l d0-d1/a0-a1,-(a7)
                clr.b   (SB_OURS).l
                lea.l   SprIdles(pc),a1
                moveq   #4,d0
.c:             move.l  (a1)+,d1                ; its data
                bsr.w   SprSetCop
                movea.l d1,a0
                adda.w  (a1)+,a0
                clr.l   (a0)                    ; the end after it
                addq.w  #1,d0
                cmp.w   #8,d0
                bcs.b   .c
                moveq   #0,d0                   ; the Force's: the engine's frame
                lea.l   SB_FORCE(pc),a1
.f:             move.l  (a1)+,d1
                beq.b   .n
                bsr.w   SprSetCop
.n:             addq.w  #1,d0
                cmp.w   #4,d0
                bcs.b   .f
                movem.l (a7)+,d0-d1/a0-a1
                rts
SprIdles:       dc.l    SB_E4
                dc.w    $A4
                dc.l    SB_E4+SB_STRIDE
                dc.w    $A4
                dc.l    SB_E6
                dc.w    $3C
                dc.l    SB_E6+SB_STRIDE
                dc.w    $3C

; SprForce: SprBuild (keeps a3).  The engine's Force pointers (UpdateForce sets them
; when its frame changes) kept in SB_FORCE; that frame's four sprites copied
; after their slots (their lines when the frame changed, else their control
; words, which UpdateForce writes each frame) - and when its size changes
; (its level), the slots after them made again.
SprForce:       lea.l   (CopForceSprites).w,a1
                move.w  (a1),d0
                swap    d0
                move.w  4(a1),d0
                cmp.l   #SPRBUF,d0              ; (ours: no change)
                bcs.b   .new
                cmp.l   #SB_REND,d0
                bcs.b   .old
.new:           lea.l   SB_FORCE(pc),a2
                moveq   #3,d1
.g:             move.w  (a1),d0
                swap    d0
                move.w  4(a1),d0
                move.l  d0,(a2)+
                addq.l  #8,a1
                dbra    d1,.g
                st.b    (SB_FCOPY).l
.old:           lea.l   SB_FORCE(pc),a2
                move.l  4(a2),d2
                sub.l   (a2),d2                 ; d2 = a sprite's size
                cmp.w   SB_FSIZE(pc),d2
                beq.b   .same
                clr.w   (SB_FSIZE).l
                cmp.l   #8+22*4,d2              ; (not a frame we have the space for:
                bhi.b   .r                      ;  not copied, the engine's shown)
                cmp.l   #8+4,d2
                bcs.b   .r
                move.w  d2,(SB_FSIZE).l
                st.b    (SB_FCOPY).l
                lea.l   (SB_RF+SB_SLOTS-4).l,a0 ; the slots after: past its lines
                adda.w  d2,a0
                moveq   #3,d3
.af:            move.w  d3,d0                   ; (SPR0 d3 3: even)
                not.w   d0
                and.w   #1,d0
                bsr.w   SprSlots
                clr.l   (a0)                    ; the end after them
                lea.l   -SB_SLOTS(a0),a1
                clr.l   (a1)                    ; (and for now after the frame)
                lea.l   SB_FREG-SB_SLOTS(a0),a0
                dbra    d3,.af
                lea.l   (SB_RF+SB_SLOTS-4).l,a0
                adda.w  d2,a0
                move.l  a0,(SB_AFT).l
                lea.l   2*SB_FREG(a0),a0
                move.l  a0,(SB_AFT+4).l
.same:          cmpi.w  #$60,(ForcePos).w       ; (not shown, x 0: not needed - the
                bcc.b   .sh                     ;  copper past it; the whole frame when
                st.b    (SB_FCOPY).l            ;  it is shown again)
                rts
.sh:            lea.l   (SB_RF+SB_SLOTS).l,a1   ; a1 = SPR0's copy
                moveq   #3,d3
                tst.b   (SB_FCOPY).l
                bne.b   .whole
.ct:            movea.l (a2)+,a0                ; the control words only
                move.l  (a0),(a1)
                lea.l   SB_FREG(a1),a1
                dbra    d3,.ct
.r:             rts
.whole:         clr.b   (SB_FCOPY).l
                lsr.w   #2,d2
                subq.w  #2,d2                   ; d2 = its longs less the end, - 1
.w:             movea.l (a2)+,a0
                movea.l a1,a4
                move.w  d2,d1
.cp:            move.l  (a0)+,(a4)+
                dbra    d1,.cp
                lea.l   SB_FREG(a1),a1
                dbra    d3,.w
                rts

; FastBullets: UpdateEnemyBullets (jumped to, DJ_BULLETS).  In play the
; same game as the original's, faster: it took about 1.3K cycles a bullet
; (21K a game frame in stage 3's thickest stretches), most of it in calls -
; GetMapCell, BoxTest for the ship, MJ_SHIELD's BoxTests for the Force and
; the Bits, BlitBob's way through BlitBobClip to DispRecBob.  Here:
;   - the boxes are worked out once (FB_VARS: they don't change in the
;     loop) and each BoxTest is one unsigned compare an axis: BoxTest's
;     dx = k0 - bx passes for -left <= dx <= right, which is
;     k0 + left - bx <= left + right, unsigned;
;   - the map cell (GetMapCell at x+8, y+7) is looked up inline;
;   - each bullet goes on the draw list directly, as DispRecBob puts it:
;     the key BlitBob's return (EnemyBulletDrawn) and the bullet (D_A3),
;     D_ORD 0 (one draw a bullet), its first frame counted (SB_NBUL);
;     DrawSX/DrawSY once, if any was put on.
; Outside play (DispMode clear) the original.  Ends as it does: d7 $FFFF,
; a3 past the bullets; a0, a5, a6 kept.
FastBullets:
                move.w  #$30,$60(a6)            ; (the instruction the jmp replaced)
                tst.b   (DispMode).l
                bne.b   .go
                jmp     (UpdateEnemyBullets+6).w
.go:            move.w  #$30,$66(a6)
                move.l  a5,-(a7)
                lea.l   FB_VARS(pc),a5
                movem.w (ShipPos).w,d0-d1       ; the ship: dx = x+3 - (bx+5), from
                add.w   #18,d0                  ;  -20 to 6; dy = y + HitboxY - (by+4),
                move.w  d0,FB_SX(a5)            ;  from -HitboxH to 6
                move.w  (ShipHitboxH).w,d2
                add.w   (ShipHitboxY).w,d1
                add.w   d2,d1
                subq.w  #4,d1
                move.w  d1,FB_SY(a5)
                addq.w  #6,d2
                move.w  d2,FB_SYL(a5)
                movem.w (ForcePos).w,d0-d1      ; the Force: dx from -width to 6, dy
                sub.w   #$5F+5,d0               ;  from -height to 6
                sub.w   #$C+4,d1
                add.w   (ForceHitbox).w,d0
                add.w   (ForceHitboxY).w,d1
                movem.w (ForceHitboxSize).w,d2-d3
                add.w   d2,d0
                add.w   d3,d1
                addq.w  #6,d2
                addq.w  #6,d3
                movem.w d0-d3,FB_FX(a5)
                movem.w (UpperBitHitPos).w,d0-d3 ; the Bits (BulletShield): dx and dy
                addq.w  #2,d0                   ;  from -7 to 6 (and the lower Bit's,
                addq.w  #3,d1                   ;  LowerBitHitPos, follows the upper's)
                addq.w  #2,d2
                addq.w  #3,d3
                movem.w d0-d3,FB_UX(a5)
                moveq   #0,d0
                tst.b   (BitsShield).l
                beq.b   .nb
                moveq   #3,d0
                and.b   (BitsFlags).w,d0
.nb:            move.b  d0,FB_BITS(a5)
                move.w  (ScrollX).w,d5          ; d5, d6: GetMapCell's x+8-$30 and
                move.w  d5,FB_SCX(a5)           ;  y+7-$20 less the bullet's x, y
                add.w   #8-$30,d5
                move.w  (ScrollY).w,d6
                move.w  d6,FB_SCY(a5)
                add.w   #7-$20,d6
                movea.l DrawPtr(pc),a2
                lea.l   ($48BFA).l,a1           ; the map's rows (GetMapCell's table)
                lea.l   (EnemyBullets).w,a3
                moveq   #15,d7
.b:             move.w  (a3),d2                 ; x (0: none)
                beq.w   .next
                move.w  2(a3),d3                ; y
                move.b  8(a3),d4                ; breaking up?
                bne.w   .expl
                move.w  d3,d1                   ; the map
                add.w   d6,d1
                bmi.b   .ship
                lsr.w   #2,d1
                and.w   #$FFFC,d1
                movea.l (a1,d1.w),a4
                move.w  d2,d0
                add.w   d5,d0
                bmi.b   .ship
                lsr.w   #3,d0
                and.w   #$FFFE,d0
                btst.b  #7,(a4,d0.w)            ; solid
                bne.w   .expl
.ship:          move.w  FB_SX(a5),d0
                sub.w   d2,d0
                cmp.w   #26,d0
                bhi.b   .force
                move.w  FB_SY(a5),d0
                sub.w   d3,d0
                cmp.w   FB_SYL(a5),d0
                bhi.b   .force
                tst.b   (ShipAlive).w
                beq.w   .kill
                jsr     (MJ_SHIPHIT).l
                bra.w   .kill
.force:         move.w  FB_FX(a5),d0
                sub.w   d2,d0
                cmp.w   FB_FXL(a5),d0
                bhi.b   .bits
                move.w  FB_FY(a5),d0
                sub.w   d3,d0
                cmp.w   FB_FYL(a5),d0
                bls.b   .expl
.bits:          move.b  FB_BITS(a5),d1
                beq.b   .move
                lsr.b   #1,d1
                bcc.b   .lo
                move.w  FB_UX(a5),d0
                sub.w   d2,d0
                cmp.w   #13,d0
                bhi.b   .lo
                move.w  FB_UY(a5),d0
                sub.w   d3,d0
                cmp.w   #13,d0
                bls.b   .expl
.lo:            lsr.b   #1,d1
                bcc.b   .move
                move.w  FB_LX(a5),d0
                sub.w   d2,d0
                cmp.w   #13,d0
                bhi.b   .move
                move.w  FB_LY(a5),d0
                sub.w   d3,d0
                cmp.w   #13,d0
                bls.b   .expl
.move:          cmp.w   #$20,d2                 ; off the screen: gone
                bcs.b   .kill
                cmp.w   #$170,d2
                bhi.b   .kill
                cmp.w   #$10,d3
                bcs.b   .kill
                cmp.w   #$E0,d3
                bhi.b   .kill
                add.w   4(a3),d2
                add.w   6(a3),d3
                movem.w d2-d3,(a3)
                bra.b   .draw
.expl:          addi.l  #$E0,$A(a3)             ; breaking up: its next frame
                addq.b  #1,d4
                move.b  d4,8(a3)
                cmp.b   #4,d4
                bls.b   .draw
.kill:          clr.w   (a3)
                bra.b   .next
.draw:          cmpa.l  DrawEnd(pc),a2          ; onto the draw list (DispRecBob's)
                bcc.b   .next
                move.l  #EnemyBulletDrawn,(a2)+ ; D_CALL
                clr.l   (a2)+                   ; D_A0
                move.l  a3,(a2)+                ; D_A3
                clr.w   (a2)+                   ; D_ORD
                add.w   FB_SCX(a5),d2
                move.w  d2,(a2)+                ; D_X, in the level
                add.w   FB_SCY(a5),d3
                move.w  d3,(a2)+                ; D_Y
                move.w  #$E02,(a2)+             ; D_SIZE_W
                move.l  $A(a3),d0
                move.l  d0,(a2)+                ; D_GFX
                cmp.l   #BULLET_GFX,d0
                bne.b   .m
                addq.w  #1,(SB_NBUL).l
.m:             moveq   #$70,d1
                add.l   d1,d0
                move.l  d0,(a2)+                ; D_MASK
.next:          lea.l   $E(a3),a3
                dbra    d7,.b
                cmpa.l  DrawPtr(pc),a2
                beq.b   .r
                move.l  a2,(DrawPtr).l
                move.w  FB_SCX(a5),(DrawSX).l
                move.w  FB_SCY(a5),(DrawSY).l
.r:             movea.l (a7)+,a5
                rts

; FastForceOrShip: HitByForceOrShip (jumped to, DJ_FORCESHIP), for each
; object from ObjCollisions: d3, d4 its box's centre, a3, a4 its extents.
; The original works out the Force's box and the ship's for every object
; (two BoxTest calls); here they are worked out once (FC_*), and again when
; an interrupt has run since (the VBL moves the ship, the copper interrupt
; the Force: VblCountLo, CoperCount) or a new game frame started (FC_OK),
; and BoxTest's tests are inline, the same.  The Force touching: 1 damage
; (ObjDamage, called as from HitByForceOrShip: it may drop out of the whole
; collision check).  The ship touching: on in HitByForceOrShip itself
; (ForceShipHit, d0 = 1 as BoxTest left it); not: d0 = 0, Z set.
; Outside play (DispMode clear) the original.
FastForceOrShip:
                tst.b   (DispMode).l
                bne.b   .go
                movem.w (ForcePos).w,d0-d1      ; (the instruction the jmp replaced)
                jmp     (HitByForceOrShip+8).w
.go:            bsr.b   .boxes
                move.w  FC_FX(pc),d0            ; the Force: BoxTest's dx, from -width
                sub.w   d3,d0                   ;  (left of the object) to a3
                bpl.b   .fr
                neg.w   d0
                cmp.w   FC_FW(pc),d0
                bhi.b   .ship
                bra.b   .fy
.fr:            cmp.w   a3,d0
                bhi.b   .ship
.fy:            move.w  FC_FY(pc),d1            ; dy, from -height to a4
                sub.w   d4,d1
                bpl.b   .fb
                neg.w   d1
                cmp.w   FC_FH(pc),d1
                bhi.b   .ship
                bra.b   .fhit
.fb:            cmp.w   a4,d1
                bhi.b   .ship
.fhit:          moveq   #1,d0
                jsr     (ObjDamage).w
                bsr.b   .boxes                  ; (an interrupt meanwhile?)
.ship:          move.w  FC_SX(pc),d0            ; the ship: dx from -16 to a3
                sub.w   d3,d0
                bpl.b   .sr
                neg.w   d0
                cmp.w   #16,d0
                bhi.b   .no
                bra.b   .sy
.sr:            cmp.w   a3,d0
                bhi.b   .no
.sy:            move.w  FC_SY(pc),d1            ; dy from -height to a4
                sub.w   d4,d1
                bpl.b   .sb
                neg.w   d1
                cmp.w   FC_SH(pc),d1
                bhi.b   .no
                bra.b   .shit
.sb:            cmp.w   a4,d1
                bhi.b   .no
.shit:          moveq   #1,d0
                jmp     (ForceShipHit).w
.no:            moveq   #0,d0
                rts
; .boxes: FC_* up to date.  Uses d0, d1, d5, d6.
.boxes:         move.b  FC_OK(pc),d0
                beq.b   .new
                move.w  (VblCountLo).w,d0
                cmp.w   FC_VBL(pc),d0
                bne.b   .new
                move.w  CoperCount(pc),d0
                cmp.w   FC_COP(pc),d0
                bne.b   .new
                rts
.new:           move.w  (VblCountLo).w,(FC_VBL).l
                move.w  CoperCount(pc),(FC_COP).l
                st.b    (FC_OK).l
                movem.w (ForcePos).w,d0-d1      ; as HitByForceOrShip
                sub.w   #$5F,d0
                sub.w   #$C,d1
                add.w   (ForceHitbox).w,d0
                add.w   (ForceHitboxY).w,d1
                movem.w (ForceHitboxSize).w,d5-d6
                movem.w d0-d1/d5-d6,(FC_FX).l
                movem.w (ShipPos).w,d0-d1
                addq.w  #$5,d0
                add.w   (ShipHitboxY).w,d1
                move.w  (ShipHitboxH).w,d6
                movem.w d0-d1/d6,(FC_SX).l
                rts

;==============================================================================
; ReflectHit: UpdateLasers (jsr, DJ_REFLECT), the blue reflect laser's next
; cell a1 solid.  The original: an animated cell (bit 14) is hit (bit 13)
; and stops the laser; any other bounces it.  But a Blaster (level 1's
; guns in the map) is two cells, the left one animated and the right one
; plain solid, and its routine takes a hit on either: the blue laser
; bounced off its right half, doing nothing (shots, the red laser and the
; Force do hit it).  With balanced collisions a solid cell with an animated
; one to its left is hit as well.  Return: hit (UpdateLasers marks the cell
; and stops the laser); a bounce goes on at ReflectBounce.
;==============================================================================
ReflectHit:
                btst.b  #$6,(a1)                ; animated: hit (as the original)
                bne.b   .hit
                tst.b   (Balanced).l
                beq.b   .bounce
                tst.b   (DispMode).l
                beq.b   .bounce
                btst.b  #$6,-2(a1)              ; a Blaster's right half: hit
                bne.b   .hit
.bounce:        addq.l  #4,a7
                jmp     (ReflectBounce).w
.hit:           rts

; LaserMap: resident.s's LaserMapHook in play (DJ_LASER), in place of
; UpdateAntiAirLaser's add.w #$E,d1 and move.w d6,d0 before it tests its
; front end's middle (line 14 of its 30) against the map.  The original
; tests only that point, so the helix passes over the cells its top and
; bottom cross: a ceiling turret above the ship's reach, a stage 4 trail
; row above or below.  With Balanced its front end's lines 4 and 25 too:
; a solid cell there is marked hit, a destructible one cleared - but the
; laser goes on (only the middle ends it on a wall, as before).  Just fired,
; also the three columns behind its front end, top, middle and bottom: the
; cells right in front of the ship, which its front end starts past.
LaserMap:       move.b  (Balanced).l,d0
                beq.b   .o
                move.w  d1,d3                   ; d3 = its y
                moveq   #0,d2                   ; d2 = x back from its front end
                bsr.b   .tb                     ; its front end: top and bottom
                move.w  d6,d0                   ; just fired? (not where it was last
                sub.w   d5,d0                   ;  frame, less its speed)
                cmp.w   LaserLast(pc),d0
                beq.b   .x
                moveq   #-16,d0                 ; then the 3 columns of cells behind the
                tst.w   d5                      ;  front, to the ship, that it was never
                bpl.b   .f                      ;  in front of: those right ahead of the
                neg.w   d0                      ;  ship
.f:             movea.w d0,a0
.k:             add.w   a0,d2
                moveq   #14,d4
                bsr.b   .pt                     ; (the middle too: not ending it)
                bsr.b   .tb
                move.w  d2,d0
                bpl.b   .p
                neg.w   d0
.p:             cmp.w   #48,d0
                bne.b   .k
.x:             move.w  d6,(LaserLast).l
                move.w  d3,d1
.o:             add.w   #$E,d1
                move.w  d6,d0
                rts
.tb:            moveq   #4,d4                   ; lines 4 and 25 at d2
                bsr.b   .pt
                moveq   #25,d4
.pt:            move.w  d6,d0                   ; the cell at the front end + d2, line d4
                add.w   d7,d0
                add.w   d2,d0
                move.w  d3,d1
                add.w   d4,d1
; TouchCell: the map cell at d0, d1 (game coordinates): solid, marked hit (as
; the shots and the Force do: a blaster turret takes it), and destructible,
; cleared.  Uses d0, d1, a4.
TouchCell:      jsr     (GetMapCell).w
                beq.b   .r
                bset.b  #5,(a4)                 ; hit
                btst.b  #4,(a4)
                beq.b   .r
                clr.w   (a4)                    ; destructible: gone
.r:             rts

; ForceMap: each frame in play (DJ_SPRITES, the copper interrupt, after
; UpdateForce), with Balanced: the Force's box's four corners (ForceHitbox,
; 2 pixels in) touch the map too.  The original's Force touches the cell
; at one point of it and the next in its way (docked: that cell and the one
; below): it went further into the cells under its point than above, and
; left cells its edges crossed.  These only hit or clear: its moving and
; halting on walls stay the original's.  Then SprBuild.
ForceMap:       tst.b   (Balanced).l
                beq.b   .o
                tst.b   (ForceActive).w
                beq.b   .o
                tst.b   (ShipAlive).w
                beq.b   .o
                movem.w (ForcePos).w,d2-d3      ; (as UpdateForce: on the screen)
                cmp.w   #$1C6,d2
                bhi.b   .o
                cmp.w   #$66,d2
                bls.b   .o
                movem.w (ForceHitbox).w,d4-d7   ; its box: x, y, width, height
                add.w   d4,d2
                add.w   d5,d3
                sub.w   #$5F-2,d2               ; (the sprite's x, y to the game's)
                sub.w   #$C-2,d3
                subq.w  #4,d6
                subq.w  #4,d7
                moveq   #3,d4
.k:             move.w  d2,d0
                btst    #0,d4
                beq.b   .x
                add.w   d6,d0
.x:             move.w  d3,d1
                btst    #1,d4
                beq.b   .y
                add.w   d7,d1
.y:             bsr.b   TouchCell
                dbra    d4,.k
.o:             bra.w   SprBuild

; An enemy bullet's rows 4-9 as sprite data: planes 0/1 (the even sprite),
; planes 2/3 (the odd, attached); colours 25 orange, 26 red, 27 yellow.
BulletSprA:     dc.l    $000001C0,$03800060,$07C00330,$07C00330,$03800060,$000001C0
BulletSprB:     dc.l    $000001C0,$000003E0,$000007F0,$000007F0,$000003E0,$000001C0

; ThreeBufs: by Level (0-7), whether the stage has room for a third shown
; buffer at THIRD (build.py checks each level's end, and level 4's map copy)
ThreeBufs:      dc.b    0,1,1,1,1,1,1,1
                even

; BuildSubList: SubList for the buffer just shown, a0: when its top line V is
; more than 16 lines down, the screen reaches the buffer's bottom and wraps:
; the bitplane pointers go back to its top line at screen line 208 - V.
; Then the wait for line $EC that the jump replaced, and the way back.
BuildSubList:
                movem.l d0-d3/a0-a2,-(a7)
                lea.l   SubList(pc),a1
                move.w  B_V(a0),d0
                move.w  #PF_LINES-VIEW_LINES,d1
                cmp.w   d1,d0
                bls.b   .nosplit
                move.w  #PF_LINES+$2C-1,d1      ; the raster line before the split
                sub.w   d0,d1
                lsl.w   #8,d1
                move.b  #$DF,d1
                move.w  d1,(a1)+                ; wait for its end
                move.w  #$FFFE,(a1)+
                move.l  B_BASE(a0),d2
                moveq   #0,d3
                move.w  B_S(a0),d3
                add.l   d3,d2                   ; the buffer's top line
                move.w  #$00E0,d1
                moveq   #3,d3
.p:             swap    d2
                move.w  d1,(a1)+
                move.w  d2,(a1)+
                addq.w  #2,d1
                swap    d2
                move.w  d1,(a1)+
                move.w  d2,(a1)+
                addq.w  #2,d1
                add.l   #PR_BYTES,d2
                dbra    d3,.p
.nosplit:       move.l  #$EC01FFFE,(a1)+        ; the wait the jump replaced
                move.l  CopperBack(pc),d0       ; then back, past the jump
                move.w  #$0084,(a1)+            ; COP2LC
                swap    d0
                move.w  d0,(a1)+
                move.w  #$0086,(a1)+
                swap    d0
                move.w  d0,(a1)+
                move.l  #$008A0000,(a1)+        ; COPJMP2
                movem.l (a7)+,d0-d3/a0-a2
                rts

; CurBuf -> a0 = the buffer being drawn (DrawBuffer), a1 = the other.  Uses d7.
CurBuf:
                move.w  DrawIdx(pc),d7
                mulu.w  #B_SIZE,d7
                lea.l   Buf0(pc),a0
                adda.w  d7,a0
                rts

;==============================================================================
; DispSetBitplanes: SetBitplanes, from SwapScreens (in the copper
; interrupt): the buffer just drawn is shown, the other one is drawn next.
;==============================================================================
DispSetBitplanes:
                move.w  CoperCount(pc),(CoperAtFlip).l
                eori.b  #$FF,(BufferToggle).w
                move.w  ShowIdx(pc),d0          ; the next picture waiting
                bsr.w   NextIdx
                move.w  d0,(ShowIdx).l
                tst.w   (Queued).l
                beq.b   .q
                subq.w  #1,(Queued).l
.q:             move.w  d0,-(a7)
                bsr.w   NextIdx                 ; (DrawBuffer: the buffer after it - with
                bsr.w   BufAt                   ;  two, the one drawn next; it changes at
                move.l  B_BASE(a0),(DrawBuffer).w   ;  every flip, as the tools expect)
                move.w  (a7)+,d0
                bsr.w   BufAt
                move.w  B_CON(a0),(CopBplcon1).w    ; (the logic may be a frame on)
                bsr.w   BuildSubList
                move.l  B_BASE(a0),d0
                moveq   #0,d1
                move.w  B_S(a0),d1
                add.l   d1,d0
                move.w  B_V(a0),d1
                mulu.w  #PF_LINE,d1
                add.l   d1,d0
                lea.l   (CopBplPtrs).w,a0
                moveq   #3,d1
                moveq   #PR_BYTES,d2
                jmp     (SetCopperPtrs).w

;==============================================================================
; DispDrawMap: DrawMap.  The fine scroll as DrawMap sets it, then the
; buffer brought up to date: steps 1 and 2 above.
;==============================================================================
DispDrawMap:
                raster  RASTER_SCAN
                clr.b   (FC_OK).l               ; (FastForceOrShip: its boxes again)
                moveq   #0,d0
                move.w  (ScrollX).w,d0
                move.w  d0,d1
                and.w   #$F,d1
                move.w  d1,(FineScrollX).w
                neg.w   d1
                add.w   #$F,d1
                move.w  d1,d2
                lsl.w   #$4,d1
                or.w    d2,d1
                move.w  d1,(ScrollBplcon1).w
                lsr.w   #$3,d0
                and.w   #$FFFE,d0               ; d0 = 2 x the first column (as DrawMap)
                ; A level that loops back (level 5's boss: ScrollX from $BC0 back to
                ; $B40 while the map's columns there repeat) is carried on in the
                ; buffers: their column goes on to the right (ScrollX + LoopShift),
                ; and only the new columns are drawn, as the map against SHADOW
                ; finds them - not the whole screen again.  Until the run-on is used
                ; up (LOOP_MAXCOL): then back where ScrollX is, all drawn again.
                move.w  (ScrollX).w,d1
                move.w  d1,d2
                sub.w   LastSX(pc),d2
                move.w  d1,(LastSX).l
                cmp.w   #-16,d2                 ; back a column or more: by whole columns
                bgt.b   .lp
                neg.w   d2
                add.w   #15,d2
                and.w   #$FFF0,d2
                add.w   d2,(LoopShift).l
.lp:            add.w   LoopShift(pc),d1
                lsr.w   #4,d1
                cmp.w   #LOOP_MAXCOL,d1
                bls.b   .lc
                clr.w   (LoopShift).l
                move.w  (ScrollX).w,d1
                lsr.w   #4,d1
.lc:            add.w   d1,d1
                and.l   #$FFFF,d1
                move.l  d1,(BufCol).l           ; 2 x the buffers' first column
                move.w  (ScrollY).w,d2
                move.w  d2,d3
                and.w   #$F,d3
                move.w  d3,(FineScrollY).w
                lsr.w   #$2,d2
                and.w   #$FFFC,d2               ; d2 = the first row x 4
                moveq   #0,d4
                move.w  d2,d4
                lsr.w   #2,d4
                divu.w  #PF_ROWS,d4
                swap    d4                      ; d4 = its slot: map row mod 13
                move.w  d4,(FirstSlot).l
                move.w  (BufCol+2).l,(CurS).l   ; this game frame's scroll, for both
                lsl.w   #4,d4                   ;  of its pictures
                add.w   d3,d4
                move.w  d4,(CurV).l             ; the screen's top line in the buffers
                st.b    (TickPending).l
                lea.l   Buf0(pc),a5             ; (for the tile changes: DrawTile)
                ; 2. the map against SHADOW
.scan:          move.w  d0,-(a7)
                move.w  (BufCol+2).l,d0
                bsr.w   ShadowFollow            ; SHADOW moved with the scroll
                move.w  (a7)+,d0
                lea.l   (ROW_TABLE).l,a0
                movea.l (a0,d2.w),a0
                adda.l  d0,a0                   ; a0 = the first cell
                movea.l (MapRowBytes).w,a2
                suba.w  #2*PF_COLS,a2           ; a2 = to the next row's first cell
                movea.l (LV_Tiles).l,a3
                move.w  FirstSlot(pc),d4        ; d4 = the row's slot
.wait3:         btst.b  #$6,$2(a6)
                bne.b   .wait3
                move.l  #$FFFFFFFF,$44(a6)
                move.l  #$09F00000,$40(a6)
                clr.w   $64(a6)                 ; AMOD
                move.w  #PR_BYTES-2,$66(a6)     ; DMOD
                move.w  #HIDDEN_TILES,(HiddenLeft).l
                move.w  d4,d6                   ; d6 = the row's first tile in the
                mulu.w  #16*PF_LINE,d6          ;  pristine buffer, a4 = its SHADOW (each
                add.l   #PRIS,d6                ;  on from row to row)
                add.l   BufCol(pc),d6
                move.w  d4,d7
                mulu.w  #2*PF_COLS,d7
                lea.l   (SHADOW).l,a4
                adda.w  d7,a4
                moveq   #PF_ROWS-1,d3           ; (d3 counts as DrawMap's does: the tile
.row:           moveq   #PF_COLS/2-1,d2         ;  animations use it)
.col:           cmpm.l  (a0)+,(a4)+             ; the 20 shown cells two at a time, as
                dbne    d2,.col                 ;  they are (SHADOW holds each cell's
                                                ;  word; an animated one's drawn tile,
                                                ;  bit 14 clear, so it never matches)
                bne.b   .diff2
.hidden:        movea.l d6,a1                   ; the hidden 21st column: no animation
                lea.l   2*(PF_COLS-1)(a1),a1    ;  (when it is shown it is one of the
                move.w  (a0)+,d1                ;  20), and only HIDDEN_TILES of its tiles
                and.w   #$FFF,d1                ;  a game frame: it is 16 game frames
                cmp.w   (a4)+,d1                ;  before it is shown (what is left then
                beq.b   .same2                  ;  is drawn as any shown tile is)
                tst.w   (HiddenLeft).l
                beq.b   .same2
                subq.w  #1,(HiddenLeft).l
                move.w  d1,-2(a4)
                bsr.w   DrawTile
.same2:         adda.l  a2,a0
                add.l   #16*PF_LINE,d6
                addq.w  #1,d4
                cmp.w   #PF_ROWS,d4
                bne.b   .nw
                moveq   #0,d4                   ; (the buffer's top row next)
                move.l  #PRIS,d6
                add.l   BufCol(pc),d6
                lea.l   (SHADOW).l,a4
.nw:            dbra    d3,.row
                raster  RASTER_LOGIC
                rts
.diff2:         subq.l  #4,a0                   ; one of the two differs (or both): each
                subq.l  #4,a4                   ;  on its own
                moveq   #PF_COLS/2-1,d1
                sub.w   d2,d1
                lsl.w   #2,d1
                movea.l d6,a1
                adda.w  d1,a1                   ; a1 = the first one's tile
                bsr.b   Cell
                bsr.b   Cell
                dbra    d2,.col
                bra.b   .hidden

; Cell: one shown cell, a0 / a4 at it in the map and SHADOW, a1 at its tile
; in the pristine buffer, d6 = the row's first tile there.  SHADOW holds the
; cell's word as it was drawn (since Dec 2026: the scan compares the map's
; words as they are, cmpm): a cell whose flags only changed (a hit) goes
; into SHADOW and isn't drawn; one whose tile changed is drawn; an animated
; one goes through the level's animation, as DrawMap calls it, and SHADOW
; holds the tile it showed (bit 14 clear: it never matches the map, so the
; animation runs every frame, as before).  a0, a4 and a1 on to the next.
Cell:           move.w  (a0)+,d1
                cmp.w   (a4)+,d1
                beq.b   .next
                btst    #$E,d1
                beq.b   .plain
                movem.l d0/d2-d7/a1-a5,-(a7)    ; a tile animation (level 1's Blasters),
                move.l  a1,d2                   ;  called as DrawMap calls it: d2 counts
                sub.l   d6,d2                   ;  19 down to 0 along the row
                lsr.w   #1,d2
                neg.w   d2
                add.w   #PF_COLS-2,d2
                moveq   #0,d1
                move.w  -2(a0),d1
                moveq   #0,d0
                move.w  (ScrollX).w,d0
                lsr.w   #$3,d0
                and.w   #$FFFE,d0
                move.w  d1,d7
                and.w   #$F,d7
                lsl.w   #$2,d7
                movea.l (LV_TileAnims).l,a4
                movea.l (a4,d7.w),a4
                jsr     (a4)
                movem.l (a7)+,d0/d2-d7/a1-a5
                and.w   #$FFF,d1                ; the tile it shows now
                move.w  -2(a4),d7
                and.w   #$FFF,d7
                cmp.w   d7,d1
                beq.b   .next
.draw:          move.w  d1,-2(a4)
                bsr.w   DrawTile
                bra.b   .next
.plain:         move.w  -2(a4),d7               ; not animated: the cell's word into
                move.w  d1,-2(a4)               ;  SHADOW; drawn only if its tile changed
                eor.w   d1,d7                   ;  (its flags change as it is hit, with
                and.w   #$FFF,d7                ;  nothing to draw)
                beq.b   .next
                bsr.b   DrawTile
.next:          addq.l  #2,a1
                rts

; ShadowFollow: d0 = 2 x the first column.  SHADOW's slots are the screen's
; columns, and the buffer's rows (map row mod 13, which a vertical scroll
; doesn't move): when the scroll moves on one column they move with it (the
; new one unknown); a bigger jump, all unknown.
ShadowFollow:
                movem.l d0-d3/a0-a1,-(a7)
                lsr.w   #1,d0
                move.w  d0,d1
                sub.w   ShadowCol(pc),d1
                move.w  d0,(ShadowCol).l
                tst.w   d1
                beq.b   .r
                cmp.w   #1,d1
                beq.b   .left
                cmp.w   #-1,d1
                beq.b   .right
.all:           lea.l   (SHADOW).l,a0
                move.w  #PF_ROWS*PF_COLS-1,d0
.a:             move.w  #$FFFF,(a0)+
                dbra    d0,.a
.r:             movem.l (a7)+,d0-d3/a0-a1
                rts
.left:          lea.l   (SHADOW).l,a0           ; on one column: each row's slots move
                moveq   #PF_ROWS-1,d1           ;  one to the left
.l1:            lea.l   2(a0),a1
                moveq   #PF_COLS-2,d0
.l2:            move.w  (a1)+,(a0)+
                dbra    d0,.l2
                move.w  #$FFFF,(a0)+
                dbra    d1,.l1
                bra.b   .r
.right:         lea.l   (SHADOW+PF_ROWS*PF_COLS*2).l,a0 ; back one: to the right
                moveq   #PF_ROWS-1,d1
.r1:            lea.l   -2(a0),a1
                moveq   #PF_COLS-2,d0
.r2:            move.w  -(a1),-(a0)
                dbra    d0,.r2
                move.w  #$FFFF,-(a0)
                dbra    d1,.r1
                bra.b   .r

; DrawTile: tile d1 into the pristine buffer at a1, and onto both shown
; buffers' lists (each copies it when it is next drawn).  Blitter: A -> D,
; AMOD 0, DMOD 40 set.  Uses d1, d7.
DrawTile:
                and.l   #$FFF,d1
                lsl.l   #$7,d1
                add.l   a3,d1
.w1:            btst.b  #$6,$2(a6)
                bne.b   .w1
                move.l  d1,$50(a6)
                move.l  a1,$54(a6)
                move.w  #$1001,$58(a6)
                move.l  a1,d7
                sub.l   #PRIS,d7                ; the offset
                move.l  #($1001<<16)|(PR_BYTES-2),d1
                move.l  a5,-(a7)
                lea.l   Buf0(pc),a5
                bsr.b   AddRect
                lea.l   Buf1(pc),a5
                bsr.b   AddRect
                cmpi.w  #3,(NBufs).l
                bne.b   .r
                lea.l   Buf2(pc),a5
                bsr.b   AddRect
.r:             movea.l (a7)+,a5
                rts

; AddRect: d7 = offset, d1 = size.w << 16 | modulo.w, a5 = the buffer: onto
; its list (or, when full, the whole buffer).
AddRect:
                tst.b   B_ALL(a5)
                bne.b   .r
                movem.l d6/a4,-(a7)
                move.w  B_N(a5),d6
                cmp.w   #MAXRECT,d6
                bcc.b   .full
                addq.w  #1,B_N(a5)
                lsl.w   #3,d6
                movea.l B_LIST(a5),a4
                adda.w  d6,a4
                move.l  d7,(a4)+
                move.l  d1,(a4)
                movem.l (a7)+,d6/a4
.r:             rts
.full:          st.b    B_ALL(a5)
                movem.l (a7)+,d6/a4
                rts

;==============================================================================
; TrimBob: a BOB's blank rows, top and bottom (its mask's rows clear: the
; blit leaves the screen as it is there), left out of its blit - and so of
; its rectangle, which Bring puts back.  The objects' frames have many
; (stage 3's most drawn, 23 rows, 10 of them blank): the blits 9-20% less
; over stages 1, 3, 5 and 7, twice a game frame.  The same picture.
; The render looks each BOB up in TRIM_TAB itself (by the mask and
; BLTSIZE: TRIM_N entries of 16 bytes, by the mask's address; emptied by
; DispEnter for each level's graphics): the first drawn row's byte and row,
; and BLTSIZE for the rows drawn (rows 0: all blank, skipped as the other
; empty ones are).  TrimBob is the rest, for a frame not in the table yet:
; In: d1 = BLTSIZE (rows << 8 | words, the shift word's with them), a3 =
; the mask (interleaved: a row is 4 plane-rows of words - 1 words), a1 =
; its entry.  Out: Z clear: the entry filled in; Z set: left as it is (no
; rows, or a blit of the shift word only, as some objects make).
; Uses d4, d5, d7.
;==============================================================================
TrimBob:
                cmp.w   #$100,d1                ; (no rows, or a blit of the shift word
                bcs.b   .as                     ;  only, no words of its own: as it is)
                move.w  d1,d4
                and.w   #62,d4
                bne.b   .scan
.as:            moveq   #0,d4                   ; Z set: as it is
                rts
.scan:          movem.l d0/d2/d6/a0/a2,-(a7)
                move.l  a3,(a1)
                move.w  d1,4(a1)
                moveq   #63,d6
                and.w   d1,d6
                subq.w  #1,d6                   ; d6 = a plane-row's words
                move.w  d6,d7
                lsl.w   #3,d7                   ; d7 = a row's bytes (4 plane-rows)
                move.w  d1,d2
                lsr.w   #8,d2                   ; d2 = rows
                moveq   #0,d4                   ; d4 = the first drawn row
                movea.l a3,a0
.t:             cmp.w   d2,d4
                beq.b   .none
                move.w  d6,d0
                subq.w  #1,d0
                movea.l a0,a2
.tw:            tst.w   (a2)+
                dbne    d0,.tw
                bne.b   .bot
                adda.w  d7,a0
                addq.w  #1,d4
                bra.b   .t
.bot:           move.w  d2,d5                   ; d5 = the last drawn row (a drawn one
                move.w  d7,d0                   ;  above stops it)
                mulu.w  d2,d0
                movea.l a3,a0
                adda.l  d0,a0
.b:             suba.w  d7,a0
                subq.w  #1,d5
                move.w  d6,d0
                subq.w  #1,d0
                movea.l a0,a2
.bw:            tst.w   (a2)+
                dbne    d0,.bw
                beq.b   .b
                sub.w   d4,d5
                addq.w  #1,d5                   ; the rows drawn
                move.w  d4,d0
                mulu.w  d7,d0
                move.w  d0,6(a1)
                move.w  d4,8(a1)
                lsl.w   #8,d5
                bra.b   .done
.none:          moveq   #0,d5                   ; all blank: nothing drawn
.done:          and.w   #$FF,d1
                or.w    d1,d5
                move.w  d5,10(a1)               ; BLTSIZE for the rows drawn
                movem.l (a7)+,d0/d2/d6/a0/a2
                moveq   #1,d4                   ; Z clear: trimmed (the entry)
                rts

;==============================================================================
; DispRecObj, DispRecBob: a BOB in a game frame, not drawn now: put on this
; game frame's draw list (DrawPtr) with its place in the level and its key,
; for the two pictures (Render).
; DispRecObj: from DrawObjClip's start (display.s; ObjAnimDraw's draw) in
; play: a0 = the object, a1 = its definition.  DrawObjClip's tests and
; registers here in one (it went through them, then came here, until Dec
; 2026): the x test (an object off the left or right not drawn), white
; this frame (bit 0 of $23, cleared: the mask as the graphics too), then
; onto the list - BLTSIZE (a1), the graphics $E(a0), the mask $10(a1)
; past them.  The key: ObjAnimDraw and the object (its parts drawn in a
; row counted in D_ORD).  Uses d0, d2, d4, a2, a3.
;==============================================================================
DispRecObj:
                move.w  $A(a0),d0
                add.w   (FineScrollX).w,d0
                bmi.b   .r
                cmp.w   #$170,d0
                bhi.b   .r
                movea.l $E(a0),a2               ; graphics
                move.l  a2,d4
                add.l   $10(a1),d4              ; mask
                bclr.b  #$0,$23(a0)             ; white
                beq.b   .g
                movea.l d4,a2
.g:             movea.l DrawPtr(pc),a3
                cmpa.l  DrawEnd(pc),a3
                bcc.b   .r
                moveq   #0,d2                   ; D_ORD: 0, or the next part of the
                cmpa.l  DrawNow(pc),a3          ;  object drawn just before
                beq.b   .k
                cmpa.l  D_A0-D_SIZE(a3),a0
                bne.b   .k
                cmpi.l  #ObjAnimDraw,D_CALL-D_SIZE(a3)
                bne.b   .k
                move.w  D_ORD-D_SIZE(a3),d2
                addq.w  #1,d2
.k:             move.l  #ObjAnimDraw,(a3)+      ; D_CALL
                move.l  a0,(a3)+                ; D_A0
                clr.l   (a3)+                   ; D_A3
                move.w  d2,(a3)+                ; D_ORD
                move.w  (ScrollX).w,d0
                move.w  d0,(DrawSX).l
                add.w   $A(a0),d0
                move.w  d0,(a3)+                ; D_X, in the level
                move.w  (ScrollY).w,d0
                move.w  d0,(DrawSY).l
                add.w   $C(a0),d0
                move.w  d0,(a3)+                ; D_Y
                move.w  (a1),(a3)+              ; D_SIZE_W
                move.l  a2,(a3)+                ; D_GFX
                move.l  d4,(a3)+                ; D_MASK
                move.l  a3,(DrawPtr).l
.r:             rts

; DispRecBob: from BlitBobClip (display.s; BlitBob, jumped to: (a7) is its
; caller): d0.w, d3.w = x, y (without the fine scroll), d1.w = BLTSIZE,
; a1 = graphics, a2 = mask.  The key: the call and the shot, beam or
; laser's slot, in a0 - or for an enemy bullet in a3 (the others leave a3
; as it happens to be: a laser segment's is the segment before's bounce);
; a caller's parts drawn in a row counted in D_ORD (a beam's segments).
; Keeps all but d0, d3, d4, as BlitBob did.
DispRecBob:
                move.l  a4,-(a7)
                movea.l DrawPtr(pc),a4
                cmpa.l  DrawEnd(pc),a4
                bcc.w   .r
                add.w   (ScrollX).w,d0
                move.w  d0,D_X(a4)              ; in the level
                add.w   (ScrollY).w,d3
                move.w  d3,D_Y(a4)
                move.w  (ScrollX).w,(DrawSX).l
                move.w  (ScrollY).w,(DrawSY).l
                move.w  d1,D_SIZE_W(a4)
                move.l  a1,D_GFX(a4)
                move.l  a2,D_MASK(a4)
                move.l  4(a7),d4                ; the call
                move.l  d4,D_CALL(a4)
                move.l  a0,D_A0(a4)
                clr.l   D_A3(a4)
                cmp.l   #UpdateEnemyBullets,d4
                bcs.b   .ord
                cmp.l   #DirectionTo,d4
                bcc.b   .ord
                clr.l   D_A0(a4)                ; (an enemy bullet: a3)
                move.l  a3,D_A3(a4)
                cmpa.l  #BULLET_GFX,a1          ; (its first frame: counted, SB_FROM)
                bne.b   .ord
                addq.w  #1,(SB_NBUL).l
.ord:           moveq   #0,d0
                cmpa.l  DrawNow(pc),a4
                beq.b   .o
                cmp.l   D_CALL-D_SIZE(a4),d4
                bne.b   .o
                move.l  D_A0(a4),d3
                cmp.l   D_A0-D_SIZE(a4),d3
                bne.b   .o
                move.l  D_A3(a4),d3
                cmp.l   D_A3-D_SIZE(a4),d3
                bne.b   .o
                move.w  D_ORD-D_SIZE(a4),d0
                addq.w  #1,d0
.o:             move.w  d0,D_ORD(a4)
                lea.l   D_SIZE(a4),a4
                move.l  a4,(DrawPtr).l
.r:             movea.l (a7)+,a4
                rts

;==============================================================================
; BlitPart: one cookie-cut blit of a BOB into the buffer a5 (RenderMid's
; two-part case, across the buffer's wrap)
;==============================================================================
; d3 = buffer line, d1 = lines, d0 = byte in the line, d2 = width, d4 =
; shift, d5/d7 = modulos, a2/a3 = graphics/mask.  Keeps all but d3.
BlitPart:       movem.l d0-d2/d4,-(a7)
                mulu.w  #PF_LINE,d3
                ext.l   d0
                add.l   d0,d3                   ; d3 = the offset in the buffer
                lsl.w   #8,d1
                or.w    d2,d1                   ; BLTSIZE
                move.l  d3,d0
                add.l   B_BASE(a5),d0
.wait:          btst.b  #$6,$2(a6)
                bne.b   .wait
                move.w  d5,$62(a6)
                move.w  d5,$64(a6)
                move.w  d7,$60(a6)
                move.w  d7,$66(a6)
                move.w  d4,$42(a6)
                or.w    #$FCA,d4
                move.w  d4,$40(a6)
                move.l  a3,$50(a6)
                move.l  a2,$4C(a6)
                move.l  d0,$48(a6)
                move.l  d0,$54(a6)
                move.w  d1,$58(a6)
                swap    d1
                move.w  d7,d1                   ; size << 16 | modulo
                move.l  d7,-(a7)
                move.l  d3,d7
                bsr.w   AddRect
                move.l  (a7)+,d7
                movem.l (a7)+,d0-d2/d4
                rts

;==============================================================================
; DispFrameDone: FrameDone (jumped to), in play.  After a game frame: its
; picture half way from the last one (each BOB half way, in the level, from
; where it was drawn last game frame: matched by its key), shown at the
; next frame, then its own picture, at the one after; the display flips
; every frame (Flip50Hz), the game still runs a frame every two (25 Hz).  If
; the game frame ended too late for the half-way picture's frame, there is
; only its own.  Without a game frame (a state that only waits), the last
; picture again.  Run-ahead: it returns as soon as the game frame's own
; picture is drawn, and the main loop starts the next game frame while that
; picture waits for its flip (LoopWaitHook, resident.s).
; The pictures queue up in the shown buffers, round in turn (two; three
; where there is room, ThreeBufs): each is drawn as soon as a buffer is
; free (WaitFree) and shown when its step's frames have passed since the
; last flip (Queue, DispFrame): 1 after a half-way picture, 2 after a game
; frame's own picture with none before it.  With three, a picture can be
; drawn a frame early, so a game frame too busy for its two PAL frames can
; borrow time from lighter ones on either side.  The half-way picture is
; drawn only if it can be ready for its frame: the one after the last
; picture's (shown, or due).
;==============================================================================
DispFrameDone:
                movem.l d0-d7/a0-a6,-(a7)
                lea.l   (CUSTOM).l,a6
                raster  RASTER_WAIT
                bsr.w   WaitFree                ; a buffer to draw into (the logic ran
                move.l  DrawPtr(pc),d0          ;  ahead of the pictures: LoopWaitHook)
                sub.l   DrawNow(pc),d0          ; this game frame's draws
                divu.w  #D_SIZE,d0
                move.w  d0,(DrawCount).l
                tst.b   (TickPending).l
                beq.w   .again
                clr.b   (TickPending).l
                clr.b   (SB_USE).l              ; its bullets as sprites? (the option, and
                tst.b   (SB_ON).l               ;  enough of them)
                beq.b   .su
                cmpi.w  #SB_FROM,(SB_NBUL).l
                scc     (SB_USE).l
.su:            clr.w   (SB_NBUL).l             ; (the next game frame's count from now)
                move.w  #2,(NowStep).l          ; (without a half-way picture: 25 Hz)
                bsr.w   DueBase                 ; the half-way picture's frame: the one
                addq.w  #1,d0                   ;  after the last picture drawn
                move.w  d0,d5
                sub.w   CoperCount(pc),d0       ; flips to it
                ble.b   .now                    ; (gone: only this game frame's picture)
                subq.w  #1,d0
                mulu.w  #313,d0                 ; time enough to draw it (as long as the
                move.w  d0,d4                   ;  last picture took)?  Whole frames to it
                bsr.w   BeamLine                ;  and the lines to the next flip, at the
                move.w  #$EC,d1                 ;  copper interrupt's line $EC
                sub.w   d0,d1
                bpl.b   .left
                add.w   #313,d1
.left:          add.w   d4,d1
                move.w  RenderLines(pc),d2
                addq.w  #6,d2                   ; (and a little over)
                cmp.w   d2,d1
                bcs.b   .now
                move.w  d5,-(a7)
                moveq   #1,d7
                raster  RASTER_MID
                bsr.w   Render                  ; half way
                raster  RASTER_WAIT
                move.w  (a7)+,d0                ; drawn in time for its frame?
                sub.w   CoperCount(pc),d0
                ble.b   .now                    ; no: this game frame's picture over it
                moveq   #1,d1
                bsr.w   Queue
                move.w  #1,(NowStep).l
                bsr.w   WaitFree
.now:           moveq   #0,d7
                raster  RASTER_NOW
                bsr.b   Render                  ; this game frame's
                raster  RASTER_WAIT
                move.w  NowStep(pc),d1
                bsr.w   Queue
                move.l  DrawNow(pc),d0          ; its list is the last one now
                move.l  DrawPrev(pc),a0
                move.l  a0,(DrawNow).l
                move.l  a0,(DrawPtr).l
                lea.l   MAXDRAW*D_SIZE(a0),a0
                move.l  a0,(DrawEnd).l
                move.l  d0,(DrawPrev).l
                move.w  DrawCount(pc),(DrawPrevCount).l
                bra.b   .set
.again:         movea.l DrawPrev(pc),a0         ; the last picture again
                move.w  DrawPrevCount(pc),d6
                bsr.w   RenderList
                moveq   #1,d1
                bsr.w   Queue
.set:           raster  RASTER_LOGIC            ; the main loop goes on with the next
                movem.l (a7)+,d0-d7/a0-a6       ;  game frame now
                jmp     (FrameDone+6).l

; BeamLine -> d0.w = the raster line now
BeamLine:
                move.l  (CUSTOM+$4).l,d0        ; VPOSR, VHPOSR
                lsr.l   #8,d0
                and.w   #$1FF,d0
                rts

; Render: the buffer being drawn brought up to this game frame (the copies
; its list asks for), then the game frame's BOBs: d7 = 0 where they are, 1
; half way from where they were.  How many lines it took -> RenderLines.
Render:
                bsr.b   BeamLine
                move.w  d0,-(a7)
                bsr.b   Render1
                bsr.b   BeamLine
                sub.w   (a7)+,d0
                bpl.b   .p
                add.w   #313,d0
.p:             move.w  d0,(RenderLines).l
                rts
Render1:
                movea.l DrawNow(pc),a0
                move.w  DrawCount(pc),d6
                tst.w   d7
                beq.w   RenderList
                ; half way: each draw's place from the last game frame's draw with
                ; its key, searched for from where the last one was found
                movea.l DrawPrev(pc),a1
                move.w  DrawPrevCount(pc),d5
                lea.l   MID_LIST(pc),a2          ; (the positions, then drawn from there)
                movea.l a0,a3
                move.w  d6,d4
                subq.w  #1,d4
                bmi.w   .go
                moveq   #0,d3                   ; d3 = where to search from (index)
.e:             bclr    #16,d3
                move.w  d5,d2                   ; d2 = entries left to try
                subq.w  #1,d2
                bmi.w   .new
                move.w  d3,d7
.s:             cmp.w   d5,d7
                bcs.b   .s1
                moveq   #0,d7
.s1:            move.w  d7,d0
                mulu.w  #D_SIZE,d0
                lea.l   (a1,d0.l),a4
                move.l  a4,d1
                movea.l a3,a5                   ; the key: D_CALL, D_A0, D_A3, D_ORD
                cmpm.l  (a5)+,(a4)+
                bne.b   .no
                cmpm.l  (a5)+,(a4)+
                bne.b   .no
                cmpm.l  (a5)+,(a4)+
                bne.b   .no
                cmpm.w  (a5)+,(a4)+
                bne.b   .no
                movea.l d1,a4                   ; the key: near where it was? (Draws
                move.w  D_X(a3),d0              ;  alike - enemy bullets, objects drawn
                sub.w   D_X(a4),d0              ;  by ObjAnimDraw - have one key: when
                bpl.b   .ax                     ;  one of them comes or goes the next
                neg.w   d0                      ;  would be matched with another, and
.ax:            cmp.w   #MID_NEAR,d0            ;  drawn half way between the two - a
                bhi.b   .far                    ;  big one seen to jump and come back;
                                                ;  or all of them at a jump of the
                                                ;  scroll, level 5's boss loop)
                move.w  D_Y(a3),d0
                sub.w   D_Y(a4),d0
                bpl.b   .ay
                neg.w   d0
.ay:            cmp.w   #MID_NEAR,d0
                bhi.b   .far
                addq.w  #1,d7                   ; found
                move.w  d7,d3
                move.l  D_CALL(a3),d0           ; the red crystal's helix: held where it
                cmp.l   #UpdateAntiAirLaser,d0  ;  was (its six frames are its phase, which
                bcs.b   .half                   ;  has no half way: half way on with the
                cmp.l   #UpdateLasers,d0        ;  new frame looks like two helices)
                bcc.b   .half
                movea.l a4,a5                   ; (drawn with the last frame's graphics)
                move.w  D_X(a4),d0
                move.w  D_Y(a4),d1
                bra.b   .put
.half:          movea.l a3,a5                   ; half way, with its own graphics
                move.w  D_X(a3),d0
                add.w   D_X(a4),d0
                asr.w   #1,d0
                move.w  D_Y(a3),d1
                add.w   D_Y(a4),d1
                asr.w   #1,d1
                bra.b   .put
.far:           bset    #16,d3                  ; (one too far: noted)
.no:            addq.w  #1,d7
                dbra    d2,.s
.new:           btst    #16,d3                  ; not found: moved further than
                beq.b   .gone                   ;  MID_NEAR - where it is now
                movea.l a3,a5
                move.w  D_X(a3),d0
                move.w  D_Y(a3),d1
                bra.b   .put
.gone:          move.w  #$8000,d0               ; (or new since the last game frame: it
                                                ;  isn't in this picture)
.put:           move.w  d0,(a2)+
                move.w  d1,(a2)+
                move.l  a5,(a2)+
                lea.l   D_SIZE(a3),a3
                dbra    d4,.e
.go:            lea.l   MID_LIST(pc),a2
                bra.b   RenderMid

; RenderList: a0 = a draw list, d6 = its count: drawn where they are.
; RenderMid: the same, a2 = the half-way picture's list (MID_LIST: x, y and
; the draw whose graphics, for each), or 0.  Each BOB clipped to the 192
; lines shown and the 20 words fetched plus one either side, on the
; buffer's lines from B_V on (two blits when it is across the buffer's
; wrap), its rectangle onto the buffer's list (for Bring, next time).
RenderList:
                suba.l  a2,a2
RenderMid:      bsr.w   Bring
                bsr.w   SprPicStart             ; (the picture's sprite bullets: none yet)
                movea.l a2,a4                   ; a4 = the half-way list, or 0
                move.w  (FineScrollX).w,d0      ; from the level to the screen: x + OffX
                sub.w   DrawSX(pc),d0           ;  in the buffer's pixels (less its
                sub.w   #VIEW_LEFT,d0           ;  left margin), y + OffY in the
                move.w  d0,(OffX).l             ;  screen's lines (at the scroll the
                move.w  #-VIEW_TOP,d0           ;  draws were made at)
                sub.w   DrawSY(pc),d0
                move.w  d0,(OffY).l
                subq.w  #1,d6
                bmi.w   .r
.d:             movea.l a0,a1                   ; a1 = the draw whose graphics
                move.w  D_X(a0),d0
                move.w  D_Y(a0),d3
                move.l  a4,d1
                beq.b   .at
                move.w  (a4)+,d0
                move.w  (a4)+,d3
                movea.l (a4)+,a1
                cmp.w   #$8000,d0               ; (new: not in the half-way picture)
                beq.w   .skip
.at:            add.w   OffX(pc),d0
                add.w   OffY(pc),d3             ; d3 = the line on the screen
                cmpi.l  #BULLET_GFX,D_GFX(a1)   ; an enemy bullet (its first frame): a
                bne.b   .bob                    ;  sprite, if a pair of channels has the
                tst.b   (SB_USE).l              ;  lines free (and the game frame has
                beq.b   .bob                    ;  enough of them: SB_FROM)
                bsr.w   SprBullet               ; (d1, d2, d4, d5, d7, a2, a3 are set
                beq.w   .skip                   ;  after)
.bob:           move.w  D_SIZE_W(a1),d1
                movea.l D_GFX(a1),a2
                movea.l D_MASK(a1),a3
                move.w  a3,d5                   ; less its blank rows (TrimBob's table:
                and.w   #(TRIM_N-1)<<4,d5       ;  the entry for this mask)
                lea.l   (TRIM_TAB).l,a1
                adda.w  d5,a1
                cmpa.l  (a1),a3
                bne.w   .tnew
                cmp.w   4(a1),d1
                bne.w   .tnew
.trim:          move.w  6(a1),d4                ; the first drawn row's byte
                adda.w  d4,a2
                adda.w  d4,a3
                add.w   8(a1),d3                ; its row
                move.w  10(a1),d1               ; BLTSIZE for the rows drawn
.trimmed:
                moveq   #63,d2
                and.w   d1,d2                   ; d2 = blit width
                lsr.w   #8,d1                   ; d1 = lines
                beq.w   .skip                   ; (0: the blitter's 1024 rows, of one word
                move.w  d2,d5                   ;  and no mask - some objects draw nothing so)
                subq.w  #1,d5
                add.w   d5,d5                   ; d5 = the graphics' plane-row
                tst.w   d3                      ; above the screen?
                bpl.b   .bottom
                move.w  d3,d7
                neg.w   d7
                sub.w   d7,d1
                ble.w   .skip
                moveq   #0,d3
                mulu.w  d5,d7
                lsl.l   #2,d7
                adda.l  d7,a2
                adda.l  d7,a3
.bottom:        move.w  #VIEW_LINES,d7
                sub.w   d3,d7
                ble.w   .skip
                cmp.w   d7,d1
                ble.b   .left
                move.w  d7,d1
.left:          move.w  d0,d4
                and.w   #$F,d4
                ror.w   #4,d4
                asr.w   #4,d0
                moveq   #-1,d7
                sub.w   d0,d7
                ble.b   .right
                sub.w   d7,d2
                ble.w   .skip
                moveq   #-1,d0
                add.w   d7,d7
                adda.w  d7,a2
                adda.w  d7,a3
.right:         move.w  d0,d7
                add.w   d2,d7
                sub.w   #PF_COLS-1+1,d7         ; words past the hidden one
                ble.b   .lines
                sub.w   d7,d2
                ble.w   .skip
.lines:         add.w   d0,d0
                add.w   B_S(a5),d0              ; d0 = the first word's byte in a line
                move.w  d2,d7
                add.w   d7,d7
                sub.w   d7,d5                   ; d5 = graphics modulo
                neg.w   d7
                add.w   #PR_BYTES,d7            ; d7 = screen modulo
                add.w   B_V(a5),d3              ; the buffer's line
                cmp.w   #PF_LINES,d3
                bcs.b   .nowrap
                sub.w   #PF_LINES,d3
.nowrap:        movea.w #PF_LINES,a1
                suba.w  d3,a1                   ; lines to the buffer's bottom
                cmpa.w  d1,a1
                blt.b   .two
                mulu.w  #PF_LINE,d3             ; one blit
                ext.l   d0
                add.l   d0,d3                   ; d3 = the offset in the buffer
                lsl.w   #8,d1
                or.w    d2,d1                   ; BLTSIZE
                move.l  d3,d0
                add.l   B_BASE(a5),d0
.wait:          btst.b  #$6,$2(a6)
                bne.b   .wait
                move.w  d5,$62(a6)
                move.w  d5,$64(a6)
                move.w  d7,$60(a6)
                move.w  d7,$66(a6)
                move.w  d4,$42(a6)
                or.w    #$FCA,d4
                move.w  d4,$40(a6)
                move.l  a3,$50(a6)
                move.l  a2,$4C(a6)
                move.l  d0,$48(a6)
                move.l  d0,$54(a6)
                move.w  d1,$58(a6)
                tst.b   B_ALL(a5)               ; its rectangle onto the buffer's list
                bne.b   .skip                   ;  (AddRect's work)
                move.w  B_N(a5),d2
                cmp.w   #MAXRECT,d2
                bcc.b   .full
                addq.w  #1,B_N(a5)
                lsl.w   #3,d2
                movea.l B_LIST(a5),a1
                adda.w  d2,a1
                move.l  d3,(a1)+                ; offset
                swap    d1
                move.w  d7,d1
                move.l  d1,(a1)                 ; size << 16 | modulo
.skip:          lea.l   D_SIZE(a0),a0
                dbra    d6,.d
.r:             rts
.full:          st.b    B_ALL(a5)
                bra.b   .skip
.two:           movem.l d6/a0/a4,-(a7)          ; across the buffer's wrap: the part
                move.w  a1,d6                   ;  above first,
                move.l  d1,-(a7)
                move.w  d6,d1
                bsr.w   BlitPart
                move.l  (a7)+,d1
                sub.w   d6,d1                   ; then the rest from the top line
                lsl.w   #2,d6                   ; the graphics on past the first part:
                move.w  d2,d3                   ;  its lines x 4 plane-rows x a plane-row
                add.w   d3,d3                   ;  of the graphics (the blit's width x 2
                add.w   d5,d3                   ;  + the graphics modulo)
                mulu.w  d3,d6
                adda.l  d6,a2
                adda.l  d6,a3
                moveq   #0,d3
                bsr.w   BlitPart
                movem.l (a7)+,d6/a0/a4
                bra.b   .skip
.tnew:          bsr.w   TrimBob                 ; a frame not seen yet (or the entry
                beq.w   .trimmed                ;  another's): looked at, or left as is
                bra.w   .trim

; Bring: the buffer being drawn (a5, from DrawBuffer) set to this game frame's
; scroll and given what its list asks for from the pristine buffer.  Keeps
; a0, a2, d6.
Bring:
                movem.l d6/a0/a2,-(a7)
                bsr.w   CurBuf
                movea.l a0,a5
                move.l  a5,(CurBufPtr).l
                move.w  CurS(pc),B_S(a5)
                move.w  CurV(pc),B_V(a5)
                move.w  (ScrollBplcon1).w,B_CON(a5)
.wait1:         btst.b  #$6,$2(a6)
                bne.b   .wait1
                move.l  #$FFFFFFFF,$44(a6)
                move.l  #$09F00000,$40(a6)      ; A -> D
                tst.b   B_ALL(a5)
                beq.b   .rects
                clr.b   B_ALL(a5)
                clr.w   B_N(a5)
                clr.l   $64(a6)                 ; AMOD, DMOD 0
                move.l  #REGION+2*STRIDE,$50(a6)
                move.l  B_BASE(a5),d7
                subq.l  #2,d7
                move.l  d7,$54(a6)
                moveq   #846/ALL_ROWS-1,d7      ; in pieces: the blitter is nasty, so
.all:           move.w  #(ALL_ROWS<<6)|PF_COLS,$58(a6) ; the CPU waits out a blit - in
.wa:            btst.b  #$6,$2(a6)              ;  one of 846 rows the copper interrupt
                bne.b   .wa                     ;  was held past the next frame's start
                dbra    d7,.all                 ;  (SubList not set up again: a black
                bra.b   .done                   ;  frame); the pointers go on between
.rects:         move.w  B_N(a5),d7
                beq.b   .done
                clr.w   B_N(a5)
                subq.w  #1,d7
                movea.l B_LIST(a5),a4
                move.l  B_BASE(a5),d6
.rect:          move.l  (a4)+,d5                ; offset
                move.l  (a4)+,d4                ; size, modulo
.wait2:         btst.b  #$6,$2(a6)
                bne.b   .wait2
                move.w  d4,$64(a6)
                move.w  d4,$66(a6)
                move.l  d5,d1
                add.l   #PRIS,d1
                move.l  d1,$50(a6)
                add.l   d6,d5
                move.l  d5,$54(a6)
                swap    d4
                move.w  d4,$58(a6)
                dbra    d7,.rect
.done:          btst.b  #$6,$2(a6)              ; (not while the last one runs)
                bne.b   .done
                move.l  #$FFFF0000,$44(a6)      ; (as GameFrame leaves them for BOBs)
                movem.l (a7)+,d6/a0/a2
                rts

DispEnd:
                ifgt    VARS_END-DISP_ORG
                fail    "the draw lists and variables run into the scroller (DISP_ORG)"
                endc
                ifgt    DispEnd-DISP_LIMIT
                fail    "the scroller is over its space (DISP_LIMIT)"
                endc

                ifgt    *-SPRBUF
                fail    "the scroller runs into the sprite bullets' space (SPRBUF)"
                endc
