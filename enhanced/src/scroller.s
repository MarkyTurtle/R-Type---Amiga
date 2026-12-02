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
; column they move with it (ShadowFollow).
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
                jmp     (SprBuild).l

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
WORK_END        equ     LIST2+MAXRECT*8
                ifgt    WORK_END-$48BBA
                fail    "the buffers and lists are over the screens' memory"
                endc
                ifgt    PF_LINES*PF_LINE+2*270+4-STRIDE   ; (stage 1: 268 columns)
                fail    "no room for the corkscrew's run-on"
                endc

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
VARS_END        equ     NowStep+2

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
; top of the scroller's space, in play only (chip memory)
SPRBUF          equ     $7F200
SB_LISTS        equ     SPRBUF                  ; the sprite channels' lists, each frame
SB_LISTS_END    equ     SB_LISTS+$A00
SB_PAIRMAX      equ     12                      ; bullets in a pair, at most
SB_PAIRSIZE     equ     2+SB_PAIRMAX*4          ; a pair's: count, (HSTART, VSTART) by line
SB_PICSIZE      equ     4*SB_PAIRSIZE           ; a picture's: its four pairs'; one a shown
SB_PIC          equ     SB_LISTS_END            ;  buffer
SB_MAP          equ     SB_PIC+3*SB_PICSIZE     ; the lines taken, a pair's 17 words each
SB_FORCE        equ     SB_MAP+4*34             ; the engine's SPR0-3 pointers (the Force)
SB_ORDER        equ     SB_FORCE+16             ; the pairs to try: (map.l, list offset.w),
SB_CUR          equ     SB_ORDER+4*6            ;  least to copy first; the picture's lists
SB_HOFF         equ     SB_CUR+4                ; its HSTART less x: $80 + its delay
SB_MAPOK        equ     SB_HOFF+2               ; its line maps made (at its first bullet)
SB_OURS         equ     SB_MAPOK+1              ; the copper on our lists (SprBuild)
SB_NBUL         equ     SB_OURS+1               ; the game frame's bullets (first frames)
SB_USE          equ     SB_NBUL+2               ; its pictures' bullets as sprites
SB_END          equ     SB_USE+2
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
                move.b  (Level).l,d0
                cmp.w   #8,d0
                bcc.b   .two
                lea.l   (ThreeBufs).l,a0
                tst.b   (a0,d0.w)
                beq.b   .two
                moveq   #3,d2
.w3:            btst.b  #$6,$2(a6)
                bne.b   .w3
                move.l  #THIRD,$54(a6)
                move.w  #(846<<6)|PF_COLS,$58(a6)
.two:
                move.w  #$7FFF,(ShadowCol).l    ; (the first frame: all unknown)
                lea.l   (VARS).l,a0             ; the variables: all 0, then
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
                move.l  #BASE0,(DrawBuffer).l
                bsr.w   FindWaitEC              ; the copper list's wait for line $EC:
                lea.l   4(a0),a1
                move.l  a1,(CopperBack).l       ;  where SubList goes back to,
                movea.l a0,a1
                lea.l   (Buf0).l,a0
                bsr.w   BuildSubList            ;  SubList (no split yet),
                bsr.w   SprInit                 ; (the sprite bullets: none yet)
                bsr.w   DispFrame
                move.l  #$008A0000,(a1)         ;  and a jump to it (COPJMP2) instead
                bsr.w   FindModulos             ; the bitplane modulos for these buffers
                move.w  #PF_LINE-40,(a0)
                move.w  #PF_LINE-40,(a1)
.w:             btst.b  #$6,$2(a6)
                bne.b   .w
                st.b    (Flip50Hz).l            ; the display flips every frame
                ifd     RASTER
                lea.l   (CopperList).l,a0       ; (the copper's COLOR00 write: a no-op)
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
                clr.b   (Flip50Hz).l            ; (SprBuild stops)
                bsr.w   SprRestore              ; the engine's sprite pointers back
                ifd     RASTER
                lea.l   (CopperList).l,a0       ; (the copper's COLOR00 write back)
.c0:            cmp.w   #$01FE,(a0)+
                bne.b   .c0
                move.w  #$0180,-2(a0)
                move.w  #0,(CUSTOM+$180).l
                endc
                bsr.w   FindWaitEC
                move.l  #$EC01FFFE,(a0)
                bsr.w   FindModulos
                move.w  #$A8,(a0)
                move.w  #$A8,(a1)
                move.l  #SCREEN_A,d0            ; as SetBitplanes left it
                tst.b   (BufferToggle).l
                bne.b   .a
                move.l  #SCREEN_B,d0
.a:             move.l  d0,(DrawBuffer).l
                lea.l   ($48BBA).l,a0           ; and the copper on the other screen, as
                move.w  (FineScrollY).l,d0      ;  SetBitplanes points it (the text screens
                lsl.w   #2,d0                   ;  that follow type into the screens at once,
                move.l  (a0,d0.w),d0            ;  and the ending never flips: without this
                add.l   #$3C8C0,d0              ;  the copper still showed the scroller's
                tst.b   (BufferToggle).l        ;  last buffer)
                bne.b   .b
                add.l   #$2EBC0-$3C8C0,d0
.b:             lea.l   (CopBplPtrs).l,a0
                moveq   #3,d1
                moveq   #52,d2
                jsr     (SetCopperPtrs).l
                move.w  (ScrollBplcon1).l,(CopBplcon1).l
                movem.l (a7)+,d0-d2/a0-a1
                rts

; FindModulos -> a0, a1 = the copper list's BPL1MOD and BPL2MOD values (the
; first, the playfield's)
FindModulos:
                lea.l   (CopperList).l,a0
.f1:            cmp.w   #$0108,(a0)+
                bne.b   .f1
                lea.l   (CopperList).l,a1
.f2:            cmp.w   #$010A,(a1)+
                bne.b   .f2
                rts

; FindWaitEC -> a0 = the copper list's wait for line $EC (or the jump that
; replaced it)
FindWaitEC:
                lea.l   (CopperList).l,a0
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
                move.w  #1,(ShipUpdatesLeft).l  ; the ship moves every frame, flip or not
                clr.w   (FlipCountdown).l
                clr.b   (FrameReady).l
                tst.w   (Queued).l
                beq.b   .r
                movem.l d0/a0,-(a7)
                move.w  (ShowIdx).l,d0
                bsr.w   NextIdx
                bsr.w   BufAt
                move.w  (CoperCount).l,d0
                sub.w   (CoperAtFlip).l,d0
                cmp.w   B_STEP(a0),d0
                blt.b   .no
                st.b    (FrameReady).l
.no:            movem.l (a7)+,d0/a0
.r:             rts

; BufAt: d0.w = a buffer's number -> a0 = it.  NextIdx: d0.w = the number
; after it, round the buffers.
BufAt:          move.w  d0,-(a7)
                mulu.w  #B_SIZE,d0
                lea.l   (Buf0).l,a0
                adda.w  d0,a0
                move.w  (a7)+,d0
                rts
NextIdx:        addq.w  #1,d0
                cmp.w   (NBufs).l,d0
                bcs.b   .r
                moveq   #0,d0
.r:             rts

; WaitFree: until there is a buffer to draw into: no more than NBufs - 2
; pictures waiting (one is on the screen, one is drawn).  Uses d0.
; (FrameReady set while it waits: the interrupt sets it again anyway, and it
; is how the test machines know to flip.)
WaitFree:       move.w  (NBufs).l,d0
                subq.w  #2,d0
                cmp.w   (Queued).l,d0
                bge.b   .r
                st.b    (FrameReady).l
                bra.b   WaitFree
.r:             rts

; DispDrain: until every picture drawn has been shown (ClearPfHook, before
; the buffers change).
DispDrain:      tst.w   (Queued).l
                beq.b   .r
                st.b    (FrameReady).l
                bra.b   DispDrain
.r:             rts

; DueBase -> d0.w: the frame the last picture drawn is shown on (the last
; flip's, if none is waiting; else when it is due).
DueBase:        move.w  (CoperAtFlip).l,d0
                tst.w   (Queued).l
                beq.b   .r
                move.w  (LastShowAt).l,d0
.r:             rts

; Queue: the picture just drawn (into DrawIdx) to be shown, d1.w = its step;
; the next buffer to draw into.  Uses d0-d2, a0.
Queue:          bsr.w   DueBase
                add.w   d1,d0                   ; due: the last one's + its step,
                move.w  (CoperCount).l,d2       ;  or the next frame if that's later
                addq.w  #1,d2
                cmp.w   d0,d2
                ble.b   .due
                move.w  d2,d0
.due:           move.w  d0,(LastShowAt).l
                move.w  (DrawIdx).l,d0
                bsr.w   BufAt
                move.w  d1,B_STEP(a0)
                bsr.w   NextIdx
                move.w  d0,(DrawIdx).l
                addq.w  #1,(Queued).l
                st.b    (FrameReady).l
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
; When a picture is drawn (RenderMid) a bullet's first frame tries the pairs
; (SprBullet): lines free of the Force, the ship and the Bits as they are
; now, SB_MARGIN either side (they move at 50 Hz, the picture is shown up
; to two frames later), and of the picture's other bullets with a line
; between.  One taken goes on the picture's list (SB_PIC, by buffer) and
; isn't blitted; the rest are BOBs as before (and the frames when a bullet
; breaks up).  Each frame, after the flip, SprBuild merges the shown
; picture's bullets into the engine's lists by line, a pair at a time,
; into SB_LISTS, and points the copper at them; a bullet that has come to
; overlap after all is left out that frame.  Pairs with none keep the
; engine's own lists.  So the in-between pictures' bullets (half way) are
; shown the same way.

; SprInit: DispEnter.  SprRestore: DispLeave, or SpriteBullets off.
SprInit:        movem.l d0/a0-a2,-(a7)
                lea.l   (CopForceSprites).l,a1
                lea.l   (SB_FORCE).l,a2
                moveq   #3,d0
.f:             move.w  (a1),(a2)+              ; the engine's SPR0-3 pointers
                move.w  4(a1),(a2)+
                addq.l  #8,a1
                dbra    d0,.f
                clr.b   (SB_OURS).l             ; (the copper on the engine's lists)
                lea.l   (SB_PIC).l,a0           ; no bullets in the pictures
                moveq   #3*4-1,d0
.p:             clr.w   (a0)
                lea.l   SB_PAIRSIZE(a0),a0
                dbra    d0,.p
                movem.l (a7)+,d0/a0-a2
                rts

SprRestore:     movem.l d0-d1/a0,-(a7)
                moveq   #7,d0
.c:             bsr.w   SprEngine
                bsr.w   SprSetCop
                dbra    d0,.c
                movem.l (a7)+,d0-d1/a0
                rts

; SprEngine: d0.w = a channel -> d1.l = the engine's list for it.
; SprSetCop: d0.w = a channel, d1.l = a list: the copper's pointer.  Uses a0.
SprEngine:      cmp.w   #4,d0
                bcc.b   .s
                lea.l   (SB_FORCE).l,a0
                move.w  d0,d1
                lsl.w   #2,d1
                move.l  (a0,d1.w),d1
                rts
.s:             lea.l   (SprChains-16).l,a0
                move.w  d0,d1
                lsl.w   #2,d1
                move.l  (a0,d1.w),d1
                rts
SprChains:      dc.l    $490A2,$4914A,$491F2,$4929A     ; SPR4-7 (CopperInt's)

SprSetCop:      cmp.w   #4,d0
                bcc.b   .s
                lea.l   (CopForceSprites).l,a0  ; SPR0PTH's value, PTL's 4 on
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
SprPicStart:    movem.l d2/a2,-(a7)
                bsr.w   SprPicList
                move.l  a2,(SB_CUR).l
                clr.w   (a2)                    ; (its pairs: none)
                clr.w   SB_PAIRSIZE(a2)
                clr.w   2*SB_PAIRSIZE(a2)
                clr.w   3*SB_PAIRSIZE(a2)
                clr.b   (SB_MAPOK).l
                move.w  B_CON(a5),d2            ; HSTART: where a blit's first pixel
                and.w   #15,d2                  ;  shows, $81 + x + the delay, less the
                add.w   #$80,d2                 ;  sprite's one
                move.w  d2,(SB_HOFF).l
                movem.l (a7)+,d2/a2
                rts

; SprMakeMap: a picture's line maps, at its first bullet: the lines taken
; in each pair by the Force (pairs 0 and 1), the Bits and the ship (2), the
; ship (3), as the engine's lists have them now; each segment on the
; screen, SB_MARGIN either side, to whole words.  And the order to try the
; pairs in: least of the engine's on the screen first (SprMerge copies it).
SprMakeMap:     movem.l d0-d6/a0-a3,-(a7)
                st.b    (SB_MAPOK).l
                lea.l   (SB_MAP).l,a1
                moveq   #34-1,d0                ; (4 pairs x 34 bytes)
.c:             clr.l   (a1)+
                dbra    d0,.c
                lea.l   (SB_ORDER).l,a3         ; the order: by cost, insertion
                moveq   #0,d0                   ; channel 0, 2, 4, 6
.p:             bsr.w   SprEngine
                movea.l d1,a0
                lea.l   (SB_MAP).l,a2
                move.w  d0,d3
                lsr.w   #1,d3
                mulu.w  #34,d3
                adda.w  d3,a2                   ; a2 = the pair's line map
                moveq   #0,d6                   ; d6 = its lines on the screen
                moveq   #7,d3                   ; (no more segments than that)
.s:             tst.l   (a0)
                beq.b   .n
                bsr.w   SprSeg                  ; d4, d5 = its lines
                move.w  d5,d1                   ; (on past them)
                sub.w   d4,d1
                lsl.w   #2,d1
                lea.l   4(a0,d1.w),a0
                cmp.w   #$2C+VIEW_LINES,d4      ; (off the screen: nothing in the way)
                bcc.b   .t
                cmp.w   #$2C,d5
                bls.b   .t
                add.w   d5,d6
                sub.w   d4,d6
                sub.w   #SB_MARGIN,d4           ; whole words, with a margin
                bpl.b   .lo
                moveq   #0,d4
.lo:            add.w   #SB_MARGIN,d5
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
.t:             dbra    d3,.s
.n:             move.w  d0,d4                   ; its entry, in pair order (sorted below),
                lsr.w   #1,d4                   ;  and its cost on the stack
                mulu.w  #SB_PAIRSIZE,d4         ; (its list's offset in a picture's)
                move.l  a2,(a3)+
                move.w  d4,(a3)+
                move.w  d6,-(a7)
                addq.w  #2,d0
                cmp.w   #8,d0
                bcs.w   .p
                moveq   #3,d0                   ; sorted by cost: three passes of a
                                                ;  bubble sort (the costs: 6(a7) pair 0's
                                                ;  .. (a7) pair 3's, in the entries' order)
.pass:          moveq   #2,d1
                lea.l   (SB_ORDER).l,a1
                lea.l   6(a7),a2                ; a2 = pair 0's cost; next is -2(a2)
.cmp:           move.w  (a2),d2
                cmp.w   -2(a2),d2
                bls.b   .ok                     ; (stable: ties keep their order)
                move.w  -2(a2),(a2)             ; swap the costs and the entries
                move.w  d2,-2(a2)
                move.l  (a1),d3
                move.l  6(a1),(a1)
                move.l  d3,6(a1)
                move.w  4(a1),d3
                move.w  10(a1),4(a1)
                move.w  d3,10(a1)
.ok:            subq.l  #2,a2
                addq.l  #6,a1
                dbra    d1,.cmp
                subq.w  #1,d0
                bne.b   .pass
                addq.l  #8,a7
                movem.l (a7)+,d0-d6/a0-a3
                rts

; SprPicList -> a2 = the picture being drawn's bullet list (SB_PIC, DrawIdx).
; Uses d2.
SprPicList:     move.w  (DrawIdx).l,d2
                mulu.w  #SB_PICSIZE,d2
                lea.l   (SB_PIC).l,a2
                adda.w  d2,a2
                rts

; SprSeg: a0 = a segment's control words -> d4 = VSTART, d5 = VSTOP
SprSeg:         move.b  (a0),d4                 ; SPRxPOS's high byte, CTL's bit 2
                and.w   #$FF,d4
                btst.b  #2,3(a0)
                beq.b   .v
                bset    #8,d4
.v:             move.b  2(a0),d5                ; SPRxCTL's high byte, its bit 1
                and.w   #$FF,d5
                btst.b  #1,3(a0)
                beq.b   .w
                bset    #8,d5
.w:             cmp.w   d4,d5                   ; (none: as if one line, at its start)
                bhi.b   .r
                move.w  d4,d5
.r:             rts

; SprBullet: RenderMid, an enemy bullet at d0 (x, the buffer's pixels from
; the fetch, as for its blit), d3 (the screen's line): onto this picture's
; sprite bullets if a pair has its lines free (VSTART - 1 .. VSTOP: eight
; bits, in two words of a pair's line map), the pairs in SB_ORDER's order;
; into the pair's list by line.  Z set: taken (not blitted).  Uses d1, d2,
; d4, d5, d7, a2, a3 (RenderMid sets them after).
SprBullet:      move.w  d3,d1
                addq.w  #4,d1                   ; rows 4-9: lines d1 .. d1 + 5
                bmi.w   .no                     ; (cut at the top or the bottom: a BOB)
                cmp.w   #VIEW_LINES-6,d1
                bgt.w   .no
                add.w   #$2C,d1                 ; d1 = VSTART
                move.w  d0,d2
                add.w   (SB_HOFF).l,d2          ; d2 = HSTART
                cmp.w   #$1FF,d2
                bhi.w   .no
                tst.b   (SB_MAPOK).l
                bne.b   .m
                bsr.w   SprMakeMap
.m:             movem.l d3/a1,-(a7)
                movea.l (SB_CUR).l,a2           ; a2 = the picture's pairs
                move.w  d1,d7                   ; the lines' word and mask
                subq.w  #1,d7
                moveq   #15,d4
                and.w   d7,d4
                lsl.w   #2,d4
                lea.l   (SprMasks).l,a3
                move.l  (a3,d4.w),d5
                lsr.w   #4,d7
                add.w   d7,d7                   ; d7 = the word's byte in a map
                lea.l   (SB_ORDER).l,a3
                rept    4                       ; (each pair, in the order)
                movea.l (a3)+,a1
                move.w  (a3)+,d4
                cmpi.w  #SB_PAIRMAX,(a2,d4.w)
                bcc.b   *+10                    ; (a full pair: the next)
                move.l  (a1,d7.w),d3
                and.l   d5,d3
                beq.b   .take
                endr
                movem.l (a7)+,d3/a1
.no:            moveq   #1,d4                   ; (Z clear)
                rts
.take:          or.l    d5,(a1,d7.w)
                lea.l   (a2,d4.w),a1            ; the pair's list: in by its line
                move.w  (a1),d4
                addq.w  #1,(a1)+
                lsl.w   #2,d4
                adda.w  d4,a1                   ; a1 = past the last
.ins:           tst.w   d4
                beq.b   .put
                cmp.w   -2(a1),d1               ; the one before lower down: on one
                bge.b   .put
                move.l  -4(a1),(a1)
                subq.l  #4,a1
                subq.w  #4,d4
                bra.b   .ins
.put:           move.w  d2,(a1)+
                move.w  d1,(a1)
                movem.l (a7)+,d3/a1
                moveq   #0,d4                   ; (Z set)
                rts

SprMasks:       dc.l    $FF000000,$7F800000,$3FC00000,$1FE00000
                dc.l    $0FF00000,$07F80000,$03FC0000,$01FE0000
                dc.l    $00FF0000,$007F8000,$003FC000,$001FE000
                dc.l    $000FF000,$0007F800,$0003FC00,$0001FE00

; SprBuild: CopperInt, every frame in play (after the flip): the shown
; picture's bullets merged into the pairs' lists.  All registers free.
SprBuild:       tst.b   (Flip50Hz).l            ; (DispLeave going on)
                beq.w   .r
                move.w  (ShowIdx).l,d0          ; the picture on the screen: bullets?
                mulu.w  #SB_PICSIZE,d0
                lea.l   (SB_PIC).l,a3
                adda.w  d0,a3
                tst.b   (SpriteBullets).l
                beq.b   .none
                move.w  (a3),d0                 ; (its four pairs' counts)
                or.w    SB_PAIRSIZE(a3),d0
                or.w    2*SB_PAIRSIZE(a3),d0
                or.w    3*SB_PAIRSIZE(a3),d0
                bne.b   .on
.none:          tst.b   (SB_OURS).l             ; none: the engine's lists (nothing to do
                beq.w   .r                      ;  if the copper has them already)
                bsr.b   .force
                clr.b   (SB_OURS).l
                bra.w   SprRestore
.on:            st.b    (SB_OURS).l
                bsr.b   .force
                bra.b   .go
.force:         lea.l   (CopForceSprites).l,a1  ; the engine's Force pointers, unless
                lea.l   (SB_FORCE).l,a2         ;  ours from the last frame (UpdateForce
                moveq   #3,d7                   ;  sets them when its frame changes)
.f:             move.w  (a1),d0
                swap    d0
                move.w  4(a1),d0
                cmp.l   #SB_LISTS,d0
                bcs.b   .eng
                cmp.l   #SB_LISTS_END,d0
                bcs.b   .ours
.eng:           move.l  d0,(a2)
.ours:          addq.l  #4,a2
                addq.l  #8,a1
                dbra    d7,.f
                rts
.go:            lea.l   (SB_LISTS).l,a4         ; a4 = where the lists go
                moveq   #0,d7                   ; d7 = the pair
.pair:          movea.l a3,a2                   ; its list (by line already)
                move.w  (a2)+,d6
                move.w  d7,d0
                add.w   d0,d0                   ; the even channel
                tst.w   d6
                bne.b   .merge
                bsr.w   SprEngine               ; none: the engine's lists
                bsr.w   SprSetCop
                addq.w  #1,d0
                bsr.w   SprEngine
                bsr.w   SprSetCop
                bra.b   .np
.merge:         moveq   #0,d4                   ; even: no ATTACH, its planes 0/1
                lea.l   (BulletSprA).l,a1
                bsr.w   SprMerge
                addq.w  #1,d0
                move.w  #$80,d4                 ; odd: ATTACH, planes 2/3
                lea.l   (BulletSprB).l,a1
                bsr.w   SprMerge
.np:            lea.l   SB_PAIRSIZE(a3),a3
                addq.w  #1,d7
                cmp.w   #4,d7
                bcs.b   .pair
.r:             rts

; SprMerge: channel d0, its engine list and the d6 bullets at a2 (HSTART,
; VSTART, by line) into a4 (on past it); the copper pointed at it.  d4 =
; $80 for the odd one (ATTACH), a1 = the bullet's data for the channel.  A
; bullet that doesn't fit (a line either side; past the space) is left out;
; an engine segment off the screen (a parked Bit, no Force) or out of order
; too.  Keeps d0, d4, d6, d7, a1-a3.
SprMerge:       movem.l d0/d6-d7/a2-a3,-(a7)
                move.l  a4,d1
                bsr.w   SprSetCop
                bsr.w   SprEngine
                movea.l d1,a0                   ; a0 = the engine's list
                moveq   #0,d7                   ; d7 = the last line used (+1);
                swap    d7                      ;  its high word: segments, at most 31
.l:             add.l   #$10000,d7
                cmp.l   #$200000,d7
                bcc.w   .end
                move.w  #$7FFF,d2               ; d2/d3 = the engine's next segment
                tst.l   (a0)
                beq.b   .ne
                moveq   #0,d2
                move.b  (a0),d2                 ; VSTART: SPRxPOS's high byte, CTL's bit 2
                move.w  2(a0),d0
                moveq   #0,d3
                move.b  2(a0),d3                ; VSTOP: CTL's high byte, its bit 1
                btst    #2,d0
                beq.b   .v1
                bset    #8,d2
.v1:            btst    #1,d0
                beq.b   .v2
                bset    #8,d3
.v2:            cmp.w   d2,d3                   ; (none: as if no lines)
                bhi.b   .ne
                move.w  d2,d3
.ne:            tst.w   d6
                beq.b   .eng
                move.w  2(a2),d1                ; the next bullet's VSTART
                cmp.w   d2,d1
                bcc.b   .eng                    ; (the engine's first)
                subq.w  #1,d6
                addq.l  #4,a2
                cmp.w   d7,d1                   ; a line after the last, and before
                bls.b   .l                      ;  the engine's next
                move.w  d1,d5
                addq.w  #6,d5
                cmp.w   d2,d5
                bcc.b   .l
                cmpa.l  #SB_LISTS_END-64,a4
                bcc.b   .l
                move.w  d1,d0                   ; SPRxPOS: VSTART, HSTART >> 1
                lsl.w   #8,d0
                move.w  -4(a2),d3
                lsr.w   #1,d3
                move.b  d3,d0
                move.w  d0,(a4)+
                move.w  d5,d0                   ; SPRxCTL: VSTOP, HSTART's bit 0, ATTACH
                lsl.w   #8,d0
                or.w    d4,d0
                btst    #0,-3(a2)
                beq.b   .c
                bset    #0,d0
.c:             move.w  d0,(a4)+
                move.l  (a1),(a4)+
                move.l  4(a1),(a4)+
                move.l  8(a1),(a4)+
                move.l  12(a1),(a4)+
                move.l  16(a1),(a4)+
                move.l  20(a1),(a4)+
                move.w  d5,d7
                bra.w   .l
.eng:           cmp.w   #$7FFF,d2
                beq.b   .end
                move.w  d3,d5                   ; its lines' longs
                sub.w   d2,d5
                cmp.w   #$2C+VIEW_LINES,d2      ; (off the screen - a parked Bit, no
                bcc.b   .skip                   ;  Force - or out of order: left out)
                cmp.w   #$2C,d3
                bls.b   .skip
                cmp.w   d7,d2
                bls.b   .skip
                cmpa.l  #SB_LISTS_END-64,a4
                bcc.b   .skip
                move.l  (a0)+,(a4)+             ; control, then the lines
                lsr.w   #1,d5                   ; (two a turn)
                bcc.b   .cp1
                move.l  (a0)+,(a4)+
.cp1:           subq.w  #1,d5
                bmi.b   .done
.cp:            move.l  (a0)+,(a4)+
                move.l  (a0)+,(a4)+
                dbra    d5,.cp
.done:          move.w  d3,d7
                bra.w   .l
.skip:          lsl.w   #2,d5
                lea.l   4(a0,d5.w),a0
                bra.w   .l
.end:           clr.l   (a4)+                   ; the end
                movem.l (a7)+,d0/d6-d7/a2-a3
                rts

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
                lea.l   (SubList).l,a1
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
                move.l  (CopperBack).l,d0       ; then back, past the jump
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
                move.w  (DrawIdx).l,d7
                mulu.w  #B_SIZE,d7
                lea.l   (Buf0).l,a0
                adda.w  d7,a0
                rts

;==============================================================================
; DispSetBitplanes: SetBitplanes, from SwapScreens (in the copper
; interrupt): the buffer just drawn is shown, the other one is drawn next.
;==============================================================================
DispSetBitplanes:
                move.w  (CoperCount).l,(CoperAtFlip).l
                eori.b  #$FF,(BufferToggle).l
                move.w  (ShowIdx).l,d0          ; the next picture waiting
                bsr.w   NextIdx
                move.w  d0,(ShowIdx).l
                tst.w   (Queued).l
                beq.b   .q
                subq.w  #1,(Queued).l
.q:             move.w  d0,-(a7)
                bsr.w   NextIdx                 ; (DrawBuffer: the buffer after it - with
                bsr.w   BufAt                   ;  two, the one drawn next; it changes at
                move.l  B_BASE(a0),(DrawBuffer).l   ;  every flip, as the tools expect)
                move.w  (a7)+,d0
                bsr.w   BufAt
                move.w  B_CON(a0),(CopBplcon1).l    ; (the logic may be a frame on)
                bsr.w   BuildSubList
                move.l  B_BASE(a0),d0
                moveq   #0,d1
                move.w  B_S(a0),d1
                add.l   d1,d0
                move.w  B_V(a0),d1
                mulu.w  #PF_LINE,d1
                add.l   d1,d0
                lea.l   (CopBplPtrs).l,a0
                moveq   #3,d1
                moveq   #PR_BYTES,d2
                jmp     (SetCopperPtrs).l

;==============================================================================
; DispDrawMap: DrawMap.  The fine scroll as DrawMap sets it, then the
; buffer brought up to date: steps 1 and 2 above.
;==============================================================================
DispDrawMap:
                raster  RASTER_SCAN
                moveq   #0,d0
                move.w  (ScrollX).l,d0
                move.w  d0,d1
                and.w   #$F,d1
                move.w  d1,(FineScrollX).l
                neg.w   d1
                add.w   #$F,d1
                move.w  d1,d2
                lsl.w   #$4,d1
                or.w    d2,d1
                move.w  d1,(ScrollBplcon1).l
                lsr.w   #$3,d0
                and.w   #$FFFE,d0               ; d0 = 2 x the first column (as DrawMap)
                move.w  (ScrollY).l,d2
                move.w  d2,d3
                and.w   #$F,d3
                move.w  d3,(FineScrollY).l
                lsr.w   #$2,d2
                and.w   #$FFFC,d2               ; d2 = the first row x 4
                moveq   #0,d4
                move.w  d2,d4
                lsr.w   #2,d4
                divu.w  #PF_ROWS,d4
                swap    d4                      ; d4 = its slot: map row mod 13
                move.w  d4,(FirstSlot).l
                move.w  d0,(CurS).l             ; this game frame's scroll, for both
                lsl.w   #4,d4                   ;  of its pictures
                add.w   d3,d4
                move.w  d4,(CurV).l             ; the screen's top line in the buffers
                st.b    (TickPending).l
                lea.l   (Buf0).l,a5             ; (for the tile changes: DrawTile)
                ; 2. the map against SHADOW
.scan:          bsr.w   ShadowFollow            ; SHADOW moved with the scroll
                lea.l   (ROW_TABLE).l,a0
                movea.l (a0,d2.w),a0
                adda.l  d0,a0                   ; a0 = the first cell
                movea.l (MapRowBytes).l,a2
                suba.w  #2*PF_COLS,a2           ; a2 = to the next row's first cell
                movea.l (LV_Tiles).l,a3
                move.w  (FirstSlot).l,d4        ; d4 = the row's slot
                move.l  #$4FFF4FFF,d5           ; (the tile and bit 14, the animation:
.wait3:         btst.b  #$6,$2(a6)              ;  an animated cell never matches)
                bne.b   .wait3
                move.l  #$FFFFFFFF,$44(a6)
                move.l  #$09F00000,$40(a6)
                clr.w   $64(a6)                 ; AMOD
                move.w  #PR_BYTES-2,$66(a6)     ; DMOD
                move.w  #HIDDEN_TILES,(HiddenLeft).l
                move.w  d4,d6                   ; d6 = the row's first tile in the
                mulu.w  #16*PF_LINE,d6          ;  pristine buffer, a4 = its SHADOW (each
                add.l   #PRIS,d6                ;  on from row to row)
                add.l   d0,d6
                move.w  d4,d7
                mulu.w  #2*PF_COLS,d7
                lea.l   (SHADOW).l,a4
                adda.w  d7,a4
                moveq   #PF_ROWS-1,d3           ; (d3 counts as DrawMap's does: the tile
.row:           moveq   #PF_COLS/2-1,d2         ;  animations use it)
.col:           move.l  (a0)+,d1                ; the 20 shown cells two at a time
                and.l   d5,d1
                cmp.l   (a4)+,d1
                dbne    d2,.col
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
                add.l   d0,d6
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
; in the pristine buffer, d6 = the row's first tile there: drawn if it
; differs from SHADOW (an animated one through the level's animation, as
; DrawMap calls it).  a0, a4 and a1 on to the next.
Cell:           move.w  (a0)+,d1
                and.w   d5,d1
                cmp.w   (a4)+,d1
                beq.b   .next
                btst    #$E,d1
                beq.b   .draw
                movem.l d0/d2-d7/a1-a5,-(a7)    ; a tile animation (level 1's Blasters),
                move.l  a1,d2                   ;  called as DrawMap calls it: d2 counts
                sub.l   d6,d2                   ;  19 down to 0 along the row
                lsr.w   #1,d2
                neg.w   d2
                add.w   #PF_COLS-2,d2
                moveq   #0,d1
                move.w  -2(a0),d1
                moveq   #0,d0
                move.w  (ScrollX).l,d0
                lsr.w   #$3,d0
                and.w   #$FFFE,d0
                move.w  d1,d7
                and.w   #$F,d7
                lsl.w   #$2,d7
                movea.l (LV_TileAnims).l,a4
                movea.l (a4,d7.w),a4
                jsr     (a4)
                movem.l (a7)+,d0/d2-d7/a1-a5
                and.w   #$FFF,d1
                cmp.w   -2(a4),d1
                beq.b   .next
.draw:          move.w  d1,-2(a4)
                bsr.w   DrawTile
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
                sub.w   (ShadowCol).l,d1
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
                lea.l   (Buf0).l,a5
                bsr.b   AddRect
                lea.l   (Buf1).l,a5
                bsr.b   AddRect
                cmpi.w  #3,(NBufs).l
                bne.b   .r
                lea.l   (Buf2).l,a5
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
; DispRecObj, DispRecBob: a BOB in a game frame, not drawn now: put on this
; game frame's draw list (DrawPtr) with its place in the level and its key,
; for the two pictures (Render).
; DispRecObj: from DrawObjClip (display.s; ObjAnimDraw): a0 = the object,
; d1.w = BLTSIZE, a2 = graphics, a3 = mask.  The key: ObjAnimDraw and the
; object (its parts drawn in a row counted in D_ORD).  Uses d0, d2, d4, a3.
;==============================================================================
DispRecObj:
                move.l  a3,d4                   ; (the mask)
                movea.l (DrawPtr).l,a3
                cmpa.l  (DrawEnd).l,a3
                bcc.b   .r
                moveq   #0,d2                   ; D_ORD: 0, or the next part of the
                cmpa.l  (DrawNow).l,a3          ;  object drawn just before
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
                move.w  $A(a0),d0
                add.w   (ScrollX).l,d0
                move.w  d0,(a3)+                ; D_X, in the level
                move.w  $C(a0),d0
                add.w   (ScrollY).l,d0
                move.w  d0,(a3)+                ; D_Y
                move.w  d1,(a3)+                ; D_SIZE_W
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
                movea.l (DrawPtr).l,a4
                cmpa.l  (DrawEnd).l,a4
                bcc.w   .r
                add.w   (ScrollX).l,d0
                move.w  d0,D_X(a4)              ; in the level
                add.w   (ScrollY).l,d3
                move.w  d3,D_Y(a4)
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
                cmpa.l  (DrawNow).l,a4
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
                move.l  (DrawPtr).l,d0          ;  ahead of the pictures: LoopWaitHook)
                sub.l   (DrawNow).l,d0          ; this game frame's draws
                divu.w  #D_SIZE,d0
                move.w  d0,(DrawCount).l
                tst.b   (TickPending).l
                beq.w   .again
                clr.b   (TickPending).l
                clr.b   (SB_USE).l              ; its bullets as sprites? (the option, and
                tst.b   (SpriteBullets).l       ;  enough of them)
                beq.b   .su
                cmpi.w  #SB_FROM,(SB_NBUL).l
                scc     (SB_USE).l
.su:            clr.w   (SB_NBUL).l             ; (the next game frame's count from now)
                move.w  #2,(NowStep).l          ; (without a half-way picture: 25 Hz)
                bsr.w   DueBase                 ; the half-way picture's frame: the one
                addq.w  #1,d0                   ;  after the last picture drawn
                move.w  d0,d5
                sub.w   (CoperCount).l,d0       ; flips to it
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
                move.w  (RenderLines).l,d2
                addq.w  #6,d2                   ; (and a little over)
                cmp.w   d2,d1
                bcs.b   .now
                move.w  d5,-(a7)
                moveq   #1,d7
                raster  RASTER_MID
                bsr.w   Render                  ; half way
                raster  RASTER_WAIT
                move.w  (a7)+,d0                ; drawn in time for its frame?
                sub.w   (CoperCount).l,d0
                ble.b   .now                    ; no: this game frame's picture over it
                moveq   #1,d1
                bsr.w   Queue
                move.w  #1,(NowStep).l
                bsr.w   WaitFree
.now:           moveq   #0,d7
                raster  RASTER_NOW
                bsr.w   Render                  ; this game frame's
                raster  RASTER_WAIT
                move.w  (NowStep).l,d1
                bsr.w   Queue
                move.l  (DrawNow).l,d0          ; its list is the last one now
                move.l  (DrawPrev).l,a0
                move.l  a0,(DrawNow).l
                move.l  a0,(DrawPtr).l
                lea.l   MAXDRAW*D_SIZE(a0),a0
                move.l  a0,(DrawEnd).l
                move.l  d0,(DrawPrev).l
                move.w  (DrawCount).l,(DrawPrevCount).l
                bra.b   .set
.again:         movea.l (DrawPrev).l,a0         ; the last picture again
                move.w  (DrawPrevCount).l,d6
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
                movea.l (DrawNow).l,a0
                move.w  (DrawCount).l,d6
                tst.w   d7
                beq.w   RenderList
                ; half way: each draw's place from the last game frame's draw with
                ; its key, searched for from where the last one was found
                movea.l (DrawPrev).l,a1
                move.w  (DrawPrevCount).l,d5
                lea.l   (MID_LIST).l,a2          ; (the positions, then drawn from there)
                movea.l a0,a3
                move.w  d6,d4
                subq.w  #1,d4
                bmi.w   .go
                moveq   #0,d3                   ; d3 = where to search from (index)
.e:             move.w  d5,d2                   ; d2 = entries left to try
                subq.w  #1,d2
                bmi.b   .new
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
                movea.l d1,a4                   ; found
                addq.w  #1,d7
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
.no:            addq.w  #1,d7
                dbra    d2,.s
.new:           move.w  #$8000,d0               ; (not found: new since the last game
                                                ;  frame, it isn't in this picture)
.put:           move.w  d0,(a2)+
                move.w  d1,(a2)+
                move.l  a5,(a2)+
                lea.l   D_SIZE(a3),a3
                dbra    d4,.e
.go:            lea.l   (MID_LIST).l,a2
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
                move.w  (FineScrollX).l,d0      ; from the level to the screen: x + OffX
                sub.w   (ScrollX).l,d0          ;  in the buffer's pixels (less its
                sub.w   #VIEW_LEFT,d0           ;  left margin), y + OffY in the
                move.w  d0,(OffX).l             ;  screen's lines
                move.w  #-VIEW_TOP,d0
                sub.w   (ScrollY).l,d0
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
.at:            add.w   (OffX).l,d0
                add.w   (OffY).l,d3             ; d3 = the line on the screen
                cmpi.l  #BULLET_GFX,D_GFX(a1)   ; an enemy bullet (its first frame): a
                bne.b   .bob                    ;  sprite, if a pair of channels has the
                tst.b   (SB_USE).l              ;  lines free (and the game frame has
                beq.b   .bob                    ;  enough of them: SB_FROM)
                bsr.w   SprBullet               ; (d1, d2, d4, d5, d7, a2, a3 are set
                beq.w   .skip                   ;  after)
.bob:           move.w  D_SIZE_W(a1),d1
                movea.l D_GFX(a1),a2
                movea.l D_MASK(a1),a3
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
                blt.w   .two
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
                bra.w   .skip

; Bring: the buffer being drawn (a5, from DrawBuffer) set to this game frame's
; scroll and given what its list asks for from the pristine buffer.  Keeps
; a0, a2, d6.
Bring:
                movem.l d6/a0/a2,-(a7)
                bsr.w   CurBuf
                movea.l a0,a5
                move.l  a5,(CurBufPtr).l
                move.w  (CurS).l,B_S(a5)
                move.w  (CurV).l,B_V(a5)
                move.w  (ScrollBplcon1).l,B_CON(a5)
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
                move.w  #(846<<6)|PF_COLS,$58(a6)
                bra.b   .done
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
.done:          move.l  #$FFFF0000,$44(a6)      ; (as GameFrame leaves them for BOBs)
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
