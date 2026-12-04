;==============================================================================
; R-Type (enhanced): the resident part - the engine's hooks and the settings
;==============================================================================
; Loaded once by stage 2 to RES_ORG ($49D48, files.i), the gap between the
; engine's object table and the level file, which nothing else uses (up to
; RES_LIMIT, $4A2E4: full to a few bytes).  It holds what must stay in memory
; through a game:
;   - the cheats' hooks and the options' settings (CheatFlags is in the
;     engine; StartStage, Weapons, SpriteBullets, BitsShield, Balanced here)
;   - the title's loading (LoadTitle) and the scroller's (LoadDisplay)
;   - the scroller's hooks: each goes to the scroller's jump table (DJ_* in
;     files.i) while DispMode is set, else does what the original did
;   - SpriteHook, the copper interrupt's ship and Bits sprites (the sprite
;     bullets' slots around them in play)
;   - the object pool fix (PoolPopHook, InsertHook)
;   - the arcade-style options: BulletShield (the Bits stop the enemy
;     bullets), ShipMapHook and LaserMapHook (balanced collisions; the
;     Force's is the scroller's ForceMap)
; The title menu itself (menu.s) is only needed on the title, so it is
; loaded with the title file each time (LoadTitle) to the top of memory,
; which is free during play.
;
; Engine symbols below $8000 are reached with short (.w) addresses, and this
; file's own variables PC-relative where the 68000 allows it, to save room.
;
; Assembled after the engine, against its symbols (build/game_syms.i).  The
; engine reaches it through the jump table below (MJ_* in files.i); each
; hook in game.s replaced instructions of the same size.  menu.s is
; assembled after this, against both.
;==============================================================================

                include "files.i"
                include "game_syms.i"

                org     RES_ORG

; the jump table (MJ_* in files.i; MJ_FRAME and MJ_TITLETEXT are menu.s's)
                jmp     (MenuPrintFire).l
                jmp     (CheatNewGame).l
                jmp     (CheatLoseLife).l
                jmp     (CheatShipHit).l
                jmp     (CheatWeapons).l
                jmp     (CheatScore).l
                jmp     (LoadTitle).l
                jmp     (DrawObjClip).l
                jmp     (BlitBobClip).l
                jmp     (DrawMapHook).l
                jmp     (SetBplHook).l
                jmp     (ClearPfHook).l
                jmp     (LoadDisplay).l
                jmp     (SwapHook).l
                jmp     (FrameDoneHook).l
                jmp     (LoopWaitHook).l
                jmp     (PoolPopHook).l
                jmp     (InsertHook).l
                jmp     (SpriteHook).l
                jmp     (BulletShield).l
                jmp     (ShipMapHook).l
                jmp     (LaserMapHook).l

RES_IN_FIRE     equ     4               ; (menu.s: IN_FIRE)

;==============================================================================
; LoadTitle: the engine's LoadShared (jumped to): the title file to $4A300,
; then the title menu to MENU_ORG.  At start-up and whenever the title
; comes back after a game (the levels overwrite both).
;==============================================================================
LoadTitle:
                move.l  #$4A300,d2
                moveq   #FID_SHARED,d0
                moveq   #0,d1
                jsr     (LoadTracksCached).w
                move.l  #MENU_ORG,d2
                moveq   #FID_MENU,d0
                moveq   #0,d1
                jmp     (LoadTracksCached).w

;==============================================================================
; MenuPrintFire: from PrintString, before each character, in place of its
; fire test (which left the title from the middle of the typing).  On the
; title, fire now types the rest of the text at once, and on the credits
; and the high-score table it puts the title's menu up (MJ_TYPEFIRE, which
; doesn't return then).  Returns Z clear.
;==============================================================================
MenuPrintFire:
                tst.b   (MenuInTitle).l
                beq.b   .r
                btst.b  #7,(CIAA_PRA).l
                bne.b   .fast
                bset.b  #RES_IN_FIRE,(MenuHeld).l   ; (not a press for the menu)
                jsr     (MJ_TYPEFIRE).l
                st.b    (MenuFast).l
.fast:
                tst.b   (MenuFast).l
                beq.b   .r
                moveq   #0,d1                   ; no typing delay
.r:
                andi.b  #$FB,ccr
                rts

;==============================================================================
; The cheats, from the engine's hooks
;==============================================================================
; AnyCheat: Z clear if any cheat is on (the stage skip and a start stage
; other than 1 included)
AnyCheat:
                move.l  d0,-(a7)
                move.b  (CheatFlags).w,d0
                or.b    StartStage(pc),d0
                or.b    Weapons(pc),d0
                movem.l (a7)+,d0                ; (keeps the flags)
                rts

; CheatNewGame: NewGame, in place of move.l #LevelTable,LevelTablePtr
; (Level is already 0): start at StartStage; note whether this game counts
CheatNewGame:
                movem.l d0,-(a7)
                clr.b   (MenuInTitle).l
                moveq   #0,d0
                move.b  StartStage(pc),d0
                move.b  d0,(Level).w
                mulu.w  #10,d0
                add.l   #LevelTable,d0
                move.l  d0,(LevelTablePtr).w
                bsr.b   AnyCheat
                sne.b   (CheatUsed).l
                movem.l (a7)+,d0
                rts

; CheatLoseLife: ShipRespawn, in place of subq.w #1,Lives
CheatLoseLife:
                btst.b  #CHEATB_LIVES,(CheatFlags).w
                bne.b   .r
                subq.w  #1,(Lives).w
.r:             rts

; CheatShipHit: the ship's three deaths (an enemy or its bullet touching
; it, a power-up's "anything else", a solid map cell), in place of
; st.b ShipHit
CheatShipHit:
                btst.b  #CHEATB_INVINCIBLE,(CheatFlags).w
                bne.b   .r
                st.b    (ShipHit).w
.r:             rts

; CheatWeapons: the end of ResetShipWeapons (jumped to): its last
; instruction, and when called from SpawnShip (a new ship: level start or
; after a death) with full weapons on, the Force at level 3 flying in with
; the chosen laser, both Bits and the missiles.  (The Force's own start,
; Force_Idle, would set its level back to 0, so this starts it at
; Force_Reset with Force_Idle's other settings.)
CheatWeapons:
                move.l  #Force_Idle,(ForceState).w
                tst.b   (Weapons).l
                beq.b   .r
                cmpi.l  #SpawnShipArmed,(a7)    ; not after a death or in the ending
                bne.b   .r
                move.l  d0,-(a7)
                move.b  Weapons(pc),d0
                subq.b  #1,d0
                move.b  d0,(LaserType).w        ; 0 blue, 1 red, 2 yellow
                move.l  (a7)+,d0
                move.l  #$6A40,(ForceFrame).w
                move.b  #1,(ForceAnimDir).w
                clr.b   (ForceAnimLevel).w
                clr.b   (ForceAnimTimer).w
                move.b  #3,(ForceLevel).w
                st.b    (ForceActive).w
                move.b  #3,(BitsFlags).w
                st.b    (MissilesEnabled).w
                move.l  #Force_Reset,(ForceState).w
.r:             rts

; CheatScore: St_HighScore, in place of move.l Score,d0: after a game with
; cheats, 0 (no place in the table, nothing saved)
CheatScore:
                move.l  (Score).w,d0
                tst.b   (CheatUsed).l
                beq.b   .r
                moveq   #0,d0
.r:             rts

;==============================================================================
; The scroller's hooks (scroller.s, loaded with each level to DISP_ORG).  In
; play (DispMode) they go to it; on the title and the text screens they do
; what the original did.
;==============================================================================
; DrawMapHook: DrawMap (jumped to), in place of its first move
DrawMapHook:
                tst.b   (DispMode).l
                beq.b   .o
                jmp     (DJ_DRAWMAP).l
.o:             move.w  #$32,$66(a6)
                jmp     (DrawMap+6).l

; SetBplHook: SetBitplanes (jumped to), in place of its first move
SetBplHook:
                tst.b   (DispMode).l
                beq.b   .o
                jmp     (DJ_SETBPL).l
.o:             move.w  (ScrollBplcon1).w,(CopBplcon1).w
                jmp     (SetBitplanes+10).l

; ClearPfHook: ClearPlayfield (jumped to).  From StartLevel: a level is
; starting, the scroller takes over (it clears its buffers).  From anywhere
; else: a text screen or the title, the original's layout again.
ClearPfHook:
                tst.b   (DispMode).l            ; in play pictures may still be waiting
                beq.b   .go                     ;  for their flips (LoopWaitHook): shown
                jsr     (DJ_DRAIN).l            ;  first, before the buffers change
.go:            cmpi.l  #StartLevel+4,(a7)
                bne.b   .other
                jmp     (DJ_ENTER).l            ; (it sets DispMode when it's ready)
.other:         tst.b   (DispMode).l
                beq.b   .clear
                clr.b   (DispMode).l
                jsr     (DJ_LEAVE).l
.clear:         lea.l   (REGION_START).l,a0
                jmp     (ClearPlayfield+6).l
REGION_START    equ     $2D1BA

; SwapHook: SwapScreens (jumped to), every frame from the copper interrupt,
; in place of its first subq: in play, the scroller's copper detour reset
SwapHook:
                tst.b   (DispMode).l
                beq.b   .o
                jsr     (DJ_FRAME).l
.o:             subq.w  #$1,(FlipCountdown).w
                jmp     (SwapScreens+6).l

; FrameDoneHook: FrameDone (jumped to), in place of its st.b FrameReady: in
; play the scroller draws the frame (twice, for 50 Hz) and sets it
FrameDoneHook:
                tst.b   (DispMode).l
                beq.b   .o
                jmp     (DJ_FRAMEDONE).l
.o:             st.b    (FrameReady).w
                jmp     (FrameDone+6).l

; PoolPopHook: ObjPoolPop (jumped to): a0 = the next free object, off
; FreeObjects; with none left, PoolSpare, which is never on a list
; (InsertHook leaves it out), so the new object just isn't there.  The
; original left a0 as it was then (the object being updated, in use), and
; the caller set that up again and put it on the active list a second time:
; the list went round for ever.  It takes all 41 objects in use - enemies
; left alive, as with the ship invincible (level 7 at frame 5697 in the
; emulator; very likely the crash at stage 1's boss).
PoolPopHook:
                move.l  d0,-(a7)
                move.l  (FreeObjects).w,d0
                beq.b   .none
                movea.l d0,a0
                move.l  (a0),(FreeObjects).w
                move.l  (a7)+,d0
                rts
.none:          lea.l   PoolSpare(pc),a0
                move.l  (a7)+,d0
                rts

; InsertHook: ObjInsert (jumped to), its first two moves - but not the spare
InsertHook:
                cmpa.l  #PoolSpare,a0
                beq.b   .r
                movem.l d0-d1/a0-a2,-(a7)
                move.l  (ActiveObjects).w,d0
                jmp     (ObjInsertGo).w         ; (its beq on the move's flags)
.r:             rts

PoolSpare:      ds.b    $3E                     ; (an object: $3E bytes)
                even

;==============================================================================
; SpriteHook: CopperInt after UpdateForce (jumped to): the rest of it, as the
; original has it, but at the addresses in SprE4, SprE6 and SprStride: the
; original's ($490A2, $491F2, $A8), or in play with the bullet sprites the
; scroller's, where its bullets' slots are before and after them.  Then in
; play the shown picture's bullets into the sprites (DJ_SPRITES); then the
; interrupt's movem and rte.
;   SprE4: upper Bit, +$34 ship's left half, +$70 lower Bit  (SPR4/5)
;   SprE6: ship's right half                                 (SPR6/7)
; The attached partner of each (SPR5, SPR7) is SprStride bytes further on.
;==============================================================================
SpriteHook:
                movea.l SprE4(pc),a3
                move.w  SprStride(pc),d6
                movea.l a3,a0                       ; upper Bit into SPR4/5 (13 longs)
                movea.l (UpperBitFrame).w,a1
                moveq   #$C,d3
                bsr.w   .copy
                lea.l   $34(a3),a0                  ; ship left half, chained below it
                movea.l (ShipSpriteFrame).w,a1
                moveq   #$E,d3
                bsr.w   .copy
                movea.l SprE6(pc),a0                ; ship right half into SPR6/7
                bsr.w   .copy
                lea.l   $70(a3),a0                  ; lower Bit, chained in SPR4/5
                movea.l (LowerBitFrame).w,a1
                moveq   #$C,d3
                bsr.w   .copy
                move.w  d6,d3                       ; now the positions (SetSprite: the
                movea.l a3,a0                       ;  partner d3 bytes on)
                movem.w (UpperBitPos).w,d0-d1
                moveq   #12,d2
                jsr     (SetSprite).w
                lea.l   $34(a3),a0
                movem.w (ShipX).w,d0-d1
                tst.b   (ShipAlive).w               ; while respawning the ship blinks:
                bne.b   .s
                btst.b  #$1,(VblCountLoByte).w      ; every other 2 VBLs ...
                beq.b   .s
                moveq   #95,d0                      ; ... it is put off-screen
.s:             moveq   #14,d2
                jsr     (SetSprite).w
                add.w   #$10,d0                     ; right half 16 pixels on
                movea.l SprE6(pc),a0
                jsr     (SetSprite).w
                sub.w   #$6F,d0                     ; ship x in game coordinates
                beq.b   .p
                sub.w   #$C,d1
                movem.w d0-d1,(ShipPos).w           ; -> ShipPos for the game and levels
.p:             lea.l   $70(a3),a0
                movem.w (LowerBitPos).w,d0-d1
                moveq   #12,d2
                jsr     (SetSprite).w
                tst.b   (DispMode).l
                beq.b   .o
                jsr     (DJ_SPRITES).l
.o:             movem.l (a7)+,d0-d7/a0-a6
                rte
; (CopySprite's: d3+1 longs for each sprite of the pair, a1 on past each's
; end long; the odd one d6 bytes on)
.copy:          movea.l a0,a2
                move.w  d3,d2
.c1:            move.l  (a1)+,(a2)+
                dbra    d2,.c1
                addq.l  #4,a1
                lea.l   (a0,d6.w),a2
                move.w  d3,d2
.c2:            move.l  (a1)+,(a2)+
                dbra    d2,.c2
                addq.l  #4,a1
                rts

SprE4:          dc.l    $490A2
SprE6:          dc.l    $491F2
SprStride:      dc.w    $A8

; BulletShield: UpdateEnemyBullets (jsr), in place of the Force's bsr BoxTest
; and the movem.l (a7)+,d3-d4/a3 after it: that BoxTest (d0, d1, d5, d6 set:
; the Force), then, if BitsShield, each owned Bit's against the bullet (as
; HitByBits: its hit position, 7 either side), as the arcade's Bits stop the
; enemy bullets (the Amiga original's don't).  Z clear: hit (the bullet
; breaks up, as on the Force).  The movem after.
BulletShield:   jsr     (BoxTest).w
                bne.b   .pop                    ; the Force
                move.b  BitsShield(pc),d0       ; (d0 free here)
                beq.b   .pop
                btst.b  #0,(BitsFlags).w
                beq.b   .lo
                movem.w (UpperBitHitPos).w,d0-d1
                bsr.b   .t
                bne.b   .pop
.lo:            btst.b  #1,(BitsFlags).w
                beq.b   .pop                    ; (Z set: no hit)
                movem.w (LowerBitHitPos).w,d0-d1
                bsr.b   .t
.pop:           movea.l (a7)+,a1                ; (none of these change the flags)
                movem.l (a7)+,d3-d4/a3
                jmp     (a1)
.t:             moveq   #7,d5
                moveq   #7,d6
                jmp     (BoxTest).w

; ShipMapHook: ShipHitsMap (jsr), in place of its addq.w #6,d1 and bsr
; GetMapCell: d0, d1 the ship's x + 18, y.  The original tests one point,
; the nose's line 6 of the ship's 14 (its pixels are on lines 1-12): it can
; go 6 lines into a floor, 5 into a ceiling, its wide underside making the
; floor look worse.  With Balanced, two points on the nose, lines 5 and 8:
; 4 lines either way.  Z clear: in a solid cell.
ShipMapHook:    tst.b   (Balanced).l
                bne.b   .two
                addq.w  #6,d1
                jmp     (GetMapCell).w
.two:           movem.w d0-d1,-(a7)
                addq.w  #5,d1
                jsr     (GetMapCell).w
                movem.w (a7)+,d0-d1             ; (the flags as GetMapCell left them)
                bne.b   .r
                addq.w  #8,d1
                jmp     (GetMapCell).w
.r:             rts

; LaserMapHook: UpdateAntiAirLaser (jsr), in place of its add.w #$E,d1 and
; move.w d6,d0: in play the scroller's LaserMap (its top and bottom against
; the map too, Balanced), else those two.
LaserMapHook:   tst.b   (DispMode).l
                beq.b   .o
                jmp     (DJ_LASER).l
.o:             add.w   #$E,d1
                move.w  d6,d0
                rts

; SpriteBullets: the enemy bullets as hardware sprites in play (the options
; page; on unless it is turned off).  BitsShield: the Bits stop the enemy
; bullets, as in the arcade (on unless it is turned off).
SpriteBullets:  dc.b    $FF
BitsShield:     dc.b    $FF
Balanced:       dc.b    $FF                     ; balanced collisions (the options page):
                                                ;  ShipMapHook's two points, the scroller's
                                                ;  LaserMap and ForceMap
                even

; LoopWaitHook: MainLoop, in place of its tst.b FrameReady (Z set: go on).
; In play the main loop doesn't wait for the last picture to be shown: the
; next game frame's logic runs while it waits for its flip (it is in the
; other buffer, and the logic only changes the pristine buffer, the draw
; lists and the game), and DispFrameDone waits for the flip before it draws.
LoopWaitHook:
                clr.w   (HBS_OK).w              ; (a new game frame: FastHitByShots lists
                tst.b   (DispMode).l            ;  the shots again, FastHitByLasers the
                                                ;  lasers: HBS_OK, HBL_OK)
                beq.b   .o
                cmp.b   d0,d0                   ; (Z set)
                rts
.o:             tst.b   (FrameReady).w
                rts

; LoadDisplay: LoadLevel, after the level's file: the scroller's, loaded
; under the MFM buffer (DISP_LOAD) and copied up to DISP_ORG, which is in
; the MFM buffer's place: nothing more is loaded until the next stage.
LoadDisplay:
                movem.l d0-d7/a0-a6,-(a7)
                moveq   #FID_DISPLAY,d0
                moveq   #0,d1
                move.l  #DISP_LOAD,d2
                jsr     (LoadTracksCached).w
                lea.l   (DISP_LOAD).l,a0
                lea.l   (DISP_ORG).l,a1
                move.w  #(DISP_LIMIT-DISP_ORG)/4-1,d0
.copy:          move.l  (a0)+,(a1)+
                dbra    d0,.copy
                movem.l (a7)+,d0-d7/a0-a6
                rts

;==============================================================================
; Settings and state, kept for the whole session (menu.s sets them)
;==============================================================================
MenuHeld:       dc.b    $FF             ; the input last frame (nothing pressed at first)
MenuFast:       dc.b    0               ; fire while typing: the rest at once
MenuInTitle:    dc.b    0               ; the title is running (not a game)
StartStage:     dc.b    0               ; 0-7
Weapons:        dc.b    0               ; 0 off, 1-3 = LaserType + 1
CheatUsed:      dc.b    0               ; this game had a cheat on
DispMode:       dc.b    0               ; a level is playing: the scroller draws
                even

                include "display.s"             ; the clipped BOB blits
ResEnd:
                ifgt    ResEnd-RES_LIMIT
                fail    "the resident part is over its space (RES_LIMIT)"
                endc
