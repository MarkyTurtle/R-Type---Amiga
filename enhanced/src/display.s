;==============================================================================
; R-Type (enhanced): BOB drawing with clipping
;==============================================================================
; Included in resident.s.  The engine draws every moving thing with one
; cookie-cut blit (minterm $CA: D = A ? B : C, A the mask, B the graphics,
; both shifted by the x position): ObjAnimDraw for the objects, BlitBob for
; shots, bullets, the wave beam, the lasers and the missiles.  The original
; never clips: the screen buffers have a 48-pixel margin left and right and
; 32 lines above and below, wide enough for anything it draws.  These
; routines clip each blit to a window instead, so that the buffers can lose
; their margins (the corkscrew scroller, docs/TODO.md).
;
; The window, in words of a buffer line and in its lines:
;   CLIP_LEFT..CLIP_RIGHT  the words a blit may write.  One word either side
;                          of what is shown: a BOB clipped on the left
;                          starts one word early (the blitter's shift needs
;                          the word before) and one clipped on the right
;                          ends on its masked last word.  Those two words
;                          are never on the screen.
;   the lines shown: CLIP_TOP + FineScrollY, for CLIP_LINES lines.
; For now they describe the original's buffers ($D0 a line, the view 3
; words and 32 lines in), so what is on the screen must stay exactly the
; original's; tools/screen_compare.py checks that.
;==============================================================================

LINE_BYTES      equ     $D0             ; a buffer line: 4 planes
PLANE_BYTES     equ     52              ; one plane's line
CLIP_LEFT       equ     2               ; first word a blit may write
CLIP_RIGHT      equ     23              ; last
CLIP_TOP        equ     32              ; the first line shown (+ FineScrollY)
CLIP_LINES      equ     192             ; lines shown

;------------------------------------------------------------------------------
; DrawObjClip: the end of ObjAnimDraw (jumped to), from its position test on.
; a0 = the object, a1 = its definition: (a1).w BLTSIZE, $10(a1).l the mask's
; offset from the graphics; $E(a0).l the frame's graphics, $A/$C(a0) x/y,
; bit 0 of $23(a0) = draw it white this frame (the mask in place of the
; graphics).  The original's x test stays as it was (it hides an object
; whose x is off the left or right, even if a part of it would show).
;------------------------------------------------------------------------------
DrawObjClip:
                move.w  $A(a0),d0               ; (the two instructions the jmp replaced)
                add.w   (FineScrollX).l,d0
                bmi.b   .r
                cmp.w   #$170,d0
                bhi.b   .r
                move.w  $C(a0),d3
                add.w   (FineScrollY).l,d3
                move.w  (a1),d1
                movea.l $E(a0),a2               ; graphics
                movea.l a2,a3
                adda.l  $10(a1),a3              ; mask
                bclr.b  #$0,$23(a0)             ; white: the mask as the graphics too
                beq.b   .g
                movea.l a3,a2
.g:             tst.b   (DispMode).l
                beq.w   ClipBlit
                move.l  #ObjAnimDraw,(DrawKey).l    ; (in play: to the scroller, which
                move.l  a0,(DrawKey+4).l            ;  draws it later; the object is its
                clr.l   (DrawKey+8).l               ;  key from frame to frame)
                jmp     (DJ_CLIPBLIT).l
.r:             rts

;------------------------------------------------------------------------------
; BlitBobClip: BlitBob (jumped to).  d0,d3 = x,y  a1 = graphics  a2 = mask
; d1 = BLTSIZE.
;------------------------------------------------------------------------------
BlitBobClip:
                movem.l d1-d2/a2-a3,-(a7)       ; (BlitBob kept them)
                tst.b   (DispMode).l
                beq.b   .k
                move.l  16(a7),(DrawKey).l      ; (in play: the key from frame to frame is
                move.l  a0,(DrawKey+4).l        ;  the call and the shot, beam or laser's
                clr.l   (DrawKey+8).l           ;  slot, in a0 - or for an enemy bullet in
                cmpi.l  #UpdateEnemyBullets,16(a7)  ;  a3 (and the others leave a3 as it
                bcs.b   .k                      ;  happens to be: a laser segment's is the
                cmpi.l  #DirectionTo,16(a7)     ;  segment before's bounce)
                bcc.b   .k
                clr.l   (DrawKey+4).l
                move.l  a3,(DrawKey+8).l
.k:             add.w   (FineScrollX).l,d0
                add.w   (FineScrollY).l,d3
                movea.l a2,a3                   ; mask
                movea.l a1,a2                   ; graphics
                tst.b   (DispMode).l
                beq.b   .old
                jsr     (DJ_CLIPBLIT).l         ; (in play: the scroller's buffers)
                bra.b   .done
.old:           bsr.b   ClipBlit
.done:          movem.l (a7)+,d1-d2/a2-a3
                rts

;------------------------------------------------------------------------------
; ClipBlit: d0.w = x, d3.w = y (buffer pixels and lines), d1.w = BLTSIZE
; (height = 4 x lines, width = the graphics' words + 1 for the shift),
; a2 = graphics (B), a3 = mask (A).  BLTAFWM/LWM are $FFFF/$0000 already
; (GameFrame); a5 = the line table (as for the original's blits).  Clips to
; the window, then one cookie-cut blit.  Uses d0-d4/a2-a3 (d5-d7 kept).
;------------------------------------------------------------------------------
ClipBlit:
                movem.l d5-d7,-(a7)
                moveq   #63,d2
                and.w   d1,d2                   ; d2 = blit width (words)
                lsr.w   #8,d1                   ; d1 = lines (BLTSIZE height / 4)
                beq.w   .none                   ; (0: 1024 rows, nothing drawn - an empty
                moveq   #0,d5                   ;  object's size, which the original blits)
                move.w  d2,d5
                subq.w  #1,d5
                add.w   d5,d5                   ; d5 = bytes in a plane-row of the graphics
                ; top
                move.w  (FineScrollY).l,d6
                add.w   #CLIP_TOP,d6            ; d6 = first line shown
                move.w  d6,d7
                sub.w   d3,d7                   ; lines above it
                ble.b   .bottom
                sub.w   d7,d1
                ble.w   .none
                move.w  d6,d3
                mulu.w  d5,d7
                lsl.l   #2,d7                   ; (4 plane-rows a line)
                adda.l  d7,a2
                adda.l  d7,a3
.bottom:        add.w   #CLIP_LINES,d6          ; d6 = the line after the last shown
                sub.w   d3,d6                   ; lines from y to there
                ble.w   .none
                cmp.w   d6,d1
                ble.b   .left
                move.w  d6,d1
.left:          move.w  d0,d4
                and.w   #$F,d4
                ror.w   #4,d4                   ; d4 = shift << 12
                asr.w   #4,d0                   ; d0 = first word
                moveq   #CLIP_LEFT,d7
                sub.w   d0,d7                   ; words left of the window
                ble.b   .right
                sub.w   d7,d2
                ble.b   .none
                moveq   #CLIP_LEFT,d0
                add.w   d7,d7
                adda.w  d7,a2
                adda.w  d7,a3
.right:         move.w  d0,d7
                add.w   d2,d7
                sub.w   #CLIP_RIGHT+1,d7        ; words right of it
                ble.b   .blit
                sub.w   d7,d2
                ble.b   .none
.blit:          add.w   d3,d3
                add.w   d3,d3
                move.l  (a5,d3.w),d3            ; y * LINE_BYTES
                add.w   d0,d0
                ext.l   d0
                add.l   d0,d3
                add.l   (DrawBuffer).l,d3       ; d3 = the first word written
                move.w  d2,d6
                add.w   d6,d6
                sub.w   d6,d5                   ; d5 = graphics modulo
                moveq   #PLANE_BYTES,d7
                sub.w   d6,d7                   ; d7 = screen modulo
                lsl.w   #8,d1                   ; height: 4 plane-rows a line
                or.w    d2,d1                   ; d1 = BLTSIZE
.wait:          btst.b  #$6,$2(a6)
                bne.b   .wait
                move.w  d5,$62(a6)              ; BLTBMOD
                move.w  d5,$64(a6)              ; BLTAMOD
                move.w  d7,$60(a6)              ; BLTCMOD
                move.w  d7,$66(a6)              ; BLTDMOD
                move.w  d4,$42(a6)
                or.w    #$FCA,d4
                move.w  d4,$40(a6)
                move.l  a3,$50(a6)              ; A: mask
                move.l  a2,$4C(a6)              ; B: graphics
                move.l  d3,$48(a6)              ; C: the screen
                move.l  d3,$54(a6)              ; D
                move.w  d1,$58(a6)
.none:          movem.l (a7)+,d5-d7
                rts
