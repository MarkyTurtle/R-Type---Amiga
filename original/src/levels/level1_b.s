;==============================================================================
; R-Type (Amiga) - level 1 data (level part B)
; Loaded to $4D300 ($4D300-$7965A); files/level1_b_4d300.bin, byte for byte.
;
; Data, and the level's music player, which only uses PC-relative addresses: so
; the file is here in labelled pieces (incbin), split at every place level A
; points to.  Level A (level1.s) refers to it by these labels, so A and B can be
; assembled together at any address.  Blocks (docs/levelb_layout.txt):
;
; first written by tools/gen_levelb.py; the source of truth from then on.
;==============================================================================
                ifnd    LEVEL_AB
                org     $4D300
                endc

; $4D300-$5AEFF: tiles 0-439 (used by the map)
LvTiles:
                incbin  "level1_b_4d300.bin",$0,$DC00
; $5AF00-$5CA37: map 268x13
LvMap:
                incbin  "level1_b_4d300.bin",$DC00,$1B38
; $5CA38-$604F7: music player: code, variables, songs, patterns (PC-relative)
; The level's music player: the shared player's code (src/shared.s,
; JinglePlayer: the commands, the rows, the slides and the fade are
; described there) with this level's songs.  d1/d3 start a tune on channels
; 0-1 (MusLevelTune; MusBossTune, looping from MusBossLoop), d4 a jingle on
; all four (MusStageClear, MusGameOver, MusGameStart).  Patterns are 24 rows ($62
; bytes, MusPatterns).
; Written from the incbin by tools/gen_music.py (names and comments lined up
; with the shared player's); the source of truth from then on.
LvMusic:
                movem.l a0-a3,-(a7)     ; save the work registers
                lea.l   MusState(pc),a0 ; song row pointer, pattern row pointer
                movem.l (a0)+,a1-a2     ; a1 = song row, a2 = pattern row (as the last call left them)
                tst.w   d4              ; d4 = n << 8 | $FF: start, played once
                beq.b   Mus_5CAA2       ; (no d4 command: to the d3 commands)
                moveq   #$0,d0          ; d0 = the low byte of d4: $FF = start,
                move.b  d4,d0           ; other values = stop
                lsr.w   #$8,d4          ; d4 = the song number
                cmpi.b  #$ff,d0         ; $FF?
                bne.b   Mus_5CA8A       ; other d4: stop
                cmpi.b  #$2,d4          ; jingle 2 (d4 = 2):
                bne.b   Mus_5CA60
                lea.l   MusGameStart(pc),a0 ; the game-start jingle
                bra.b   Mus_5CA70
Mus_5CA60:
                cmpi.b  #$1,d4          ; jingle 1 (d4 = 1):
                bne.b   Mus_5CA6C       ; (not song 1)
                lea.l   MusStageClear(pc),a0 ; the stage-clear jingle
                bra.b   Mus_5CA70
Mus_5CA6C:
                lea.l   MusGameOver(pc),a0 ; the game-over jingle (also any other number)
Mus_5CA70:
                move.l  a0,d0           ; the song:
                lea.l   MusSongPos(pc),a0 ; its current row
                lea.l   MusSongStart(pc),a1 ; and where a loop restarts
                move.l  d0,(a0)
                move.l  d0,(a1)
                lea.l   MusPlayOnce(pc),a0 ; play once
                move.w  #$1,(a0)        ; (1: play once)
                bra.w   MusStart4Ch     ; start it on four channels
Mus_5CA8A:
                bsr.w   MusStop         ; stop: step the channels off
                moveq   #$0,d4          ; d4 = 0: playing on
                lea.l   MusSongEnded(pc),a0 ; ended:
                cmpi.w  #$1,(a0)        ; (ended?)
                bne.w   MusExit         ; not yet: done
                moveq   #$ff,d4         ; d4 = -1 and silence
                bra.w   MusSilence      ; stop the sound
Mus_5CAA2:
                moveq   #$0,d0          ; (no d3 command: nothing to do,
                tst.b   d3              ; d3 = $FF: start on channels 0-1
                beq.w   MusExit         ;  d0 = 0 back)
                move.w  d3,d0           ; d3: $FF = start on channels 0-1,
                cmpi.b  #$ff,d0         ; 1 or 2 = fade
                bne.b   Mus_5CAEC
                tst.w   d1              ; d1: 0 = the level tune, 1 = the boss tune
                bne.b   Mus_5CAC8       ; (d1 = 1: the other song)
                lea.l   MusLevelTune(pc),a0 ; the level tune
                move.l  a0,d0           ; the song:
                lea.l   MusSongStart(pc),a0 ; where a loop restarts
                move.l  d0,(a0)
                lea.l   MusLevelTune(pc),a0 ; the level tune
                bra.b   Mus_5CAD8
Mus_5CAC8:
                lea.l   MusBossLoop(pc),a0 ; the boss tune's loop point
                move.l  a0,d0
                lea.l   MusSongStart(pc),a0 ; where a loop restarts
                move.l  d0,(a0)
                lea.l   MusBossTune(pc),a0 ; the boss tune (its first rows play once)
Mus_5CAD8:
                move.l  a0,d0
                lea.l   MusSongPos(pc),a0 ; the current row
                move.l  d0,(a0)
                lea.l   MusPlayOnce(pc),a0 ; loop it
                move.w  #$0,(a0)        ; (0: loop)
                bra.w   MusStart2Ch     ; start it on channels 0-1
Mus_5CAEC:
                cmpi.b  #$1,d0          ; d3 = 1 / 2: fade
                beq.b   Mus_5CAFC
                cmpi.b  #$2,d0
                beq.b   Mus_5CB04
                bra.w   MusExit         ; other values: nothing
Mus_5CAFC:
                lea.l   MusFadeCount(pc),a0 ; start fading (FadeCount = $3F marks it)
                move.w  #$3f,(a0)       ; (FadeCount = $3F: fading)
Mus_5CB04:
                bsr.w   MusStop         ; play on
                move.w  MusFadeCount(pc),d0
                cmpi.w  #$3f,d0         ; fading?
                bne.b   MusDone         ; not fading: play on
                lea.l   MusFadeLevel(pc),a0 ; volumes 2 lower every frame,
                cmpi.w  #$3e,(a0)       ; until $3E: silent (31 frames)
                beq.b   MusSilence      ; silent: stop
                addq.w  #$1,(a0)
MusDone:
                moveq   #$4,d0          ; still playing
                moveq   #$0,d4          ; (d4 = 0)
                bra.w   MusExit
MusSilence:
                moveq   #$0,d0          ; finished: d0 = 0
                move.w  #$f,($dff096).l ; audio DMA off on all four channels
MusExit:
                lea.l   MusChannelBit(pc),a0 ; save the song and pattern row pointers
                movem.l a1-a2,-(a0)     ; (JingleState: song row, pattern row)
                movem.l (a7)+,a0-a3
                rts     
MusFadeCount:
                dc.w    $0000
MusFadeLevel:
                dc.w    $0000,$0000
MusStart2Ch:
                lea.l   MusFadeCount(pc),a0 ; no fade
                clr.w   $0(a0)          ; FadeCount,
                clr.w   $2(a0)          ; FadeLevel,
                clr.w   $4(a0)          ; and the word after it
                lea.l   MusRowBytes(pc),a0 ; 2 channels: 4-byte song rows
                move.w  #$4,(a0)
                tst.w   d1              ; d1: 0 = the level tune, 1 = the boss tune
                bne.b   Mus_5CB66       ; (d1 = 1: the other song)
                lea.l   MusLevelTune(pc),a0 ; the level tune
                bra.b   Mus_5CB6A
Mus_5CB66:
                lea.l   MusBossTune(pc),a0 ; the boss tune (its first rows play once)
Mus_5CB6A:
                move.l  a0,d0           ; the song's first row
                lea.l   MusSongPos(pc),a0
                move.l  d0,(a0)
                lea.l   MusChannelsMinus1(pc),a0 ; channels 0-1
                move.w  #$1,(a0)        ; 2 - 1
                lea.l   MusDmaChannels(pc),a0 ; DMA on for them
                move.w  #$8203,(a0)     ; DMACON: set, audio 0 and 1
                bsr.b   MusClearRegs    ; (no commands left in the registers)
                bsr.w   MusStartChannelsA ; first row from SongPos
                bra.b   MusDone
MusStart4Ch:
                lea.l   MusSongEnded(pc),a0 ; not ended
                move.w  #$0,(a0)
                move.w  #$f,($dff096).l ; audio DMA off
                lea.l   MusFadeCount(pc),a0 ; no fade
                clr.w   $0(a0)          ; FadeCount,
                clr.w   $2(a0)          ; FadeLevel,
                clr.w   $4(a0)          ; and the word after it
                lea.l   MusRowBytes(pc),a0 ; 4 channels: 8-byte song rows
                move.w  #$8,(a0)
                lea.l   MusChannelsMinus1(pc),a0 ; channels - 1:
                move.w  #$3,(a0)        ; 4 - 1
                lea.l   MusDmaChannels(pc),a0 ; DMA on for all four
                move.w  #$820f,(a0)     ; DMACON: set, audio 0-3
                bsr.b   MusClearRegs    ; (no commands left in the registers)
                bsr.b   MusStartChannelsB ; first row from SongStart
                bra.w   MusDone
MusClearRegs:
                moveq   #$0,d0          ; all the command registers cleared
                moveq   #$0,d1
                moveq   #$0,d2
                moveq   #$0,d3
                moveq   #$0,d4
                rts     
MusStop:
                bsr.b   MusClearRegs    ; (no commands left in the registers)
                lea.l   MusRowPhase(pc),a0 ; two frames a row:
                cmpi.w  #$0,(a0)        ; first frame:
                bne.b   MusNextRow      ; second frame
                move.w  #$1,(a0)        ; next call: the second frame
                move.w  MusDmaOffMask(pc),d0 ; DMA off on the channels to retrigger
                move.w  d0,($dff096).l  ; (DMACON: clear those bits)
                rts     
MusRowBytes:
                dc.w    $0000
MusSongPos:
                dc.w    $0000,$0000
MusSongStart:
                dc.w    $0000,$0000
MusChannelsMinus1:
                dc.w    $0000
MusDmaChannels:
                dc.w    $0000
MusPlayOnce:
                dc.w    $0000
MusSongEnded:
                dc.w    $0000
MusNextRow:
                clr.w   (a0)            ; second frame: the next row
                addq.w  #$4,a2          ; next pattern row (4 bytes)
                suba.w  MusRowBytes(pc),a1
                cmpi.b  #$ff,(a2)       ; pattern end (pattern 0's terminator)?
                bne.b   MusPlayRowA     ; (more of the pattern)
                lea.l   MusPatterns(pc),a2 ; back to row 0
                adda.w  MusRowBytes(pc),a1 ; and on to the next song row
                cmpi.b  #$ff,(a1)       ; end of the song?
                bne.b   MusPlayRowA     ; (more of the song)
                lea.l   MusSongEnded(pc),a0 ; ended
                move.w  #$1,(a0)
                lea.l   MusPlayOnce(pc),a0 ; looping:
                cmpi.w  #$1,(a0)        ; (once: stop here; the caller sees SongEnded)
                bne.b   MusStartChannelsB ; start again
                rts     
MusStartChannelsA:
                lea.l   MusSongPos(pc),a1 ; from SongPos (a tune's first row)
                bra.b   MusPlayRow
MusStartChannelsB:
                lea.l   MusSongStart(pc),a1 ; from SongStart (the loop point)
MusPlayRow:
                movea.l (a1),a1         ; a1 = that song row
                lea.l   MusPatterns(pc),a2 ; a2 = pattern row 0 (the patterns' row offset)
MusPlayRowA:
                move.w  MusChannelsMinus1(pc),d4 ; channels - 1
                lea.l   MusDmaOffMask(pc),a0 ; no channels to retrigger yet
                clr.w   (a0)
                move.w  #$1,-$2(a0)     ; channel 0's DMA bit
                lea.l   ($dff0a0).l,a3  ; Paula channel 0
Mus_5CC5A:
                move.b  (a1),d0         ; pattern
                move.b  $1(a1),d3       ; transpose
                mulu.w  #$62,d0         ; 98 bytes a pattern (24 rows of 4 + 2)
                move.b  (a2,d0.l),d2    ; row: sample
                move.b  $1(a2,d0.l),d1  ; note
                asl.w   #$3,d2          ; 8 bytes a sample
                lea.l   LvMusicSamples(pc),a0 ; 8 bytes a sample: offset.l, 0.w, length.w
                move.w  $6(a0,d2.l),$4(a3) ; length (words)
                move.l  (a0,d2.l),d2    ; offset into Samples
                lea.l   LvMusicSampleData(pc),a0 ; the sample data
                adda.l  d2,a0           ; + the sample's offset
                move.l  a0,(a3)         ; AUDxLC
                moveq   #$0,d2
                move.w  d1,d2           ; d2 = the note as it is (bit 7: slide)
                add.w   d3,d1           ; note + transpose
                asl.w   #$1,d1          ; 2 bytes a period
                lea.l   LvMusicSamples+$48(pc),a0 ; Amiga period
                move.w  (a0,d1.l),d1    ; d1 = the note's period
                moveq   #$0,d3
                exg.l   d2,d3           ; d3 = the note as it is
                bclr.l  #$7,d3          ; bit 7 of the note: slide
                beq.b   Mus_5CCBC       ; (not a slide: the period as it is)
                lea.l   MusLastPeriods(pc),a0 ; from the channel's last period
                move.w  d4,d2           ; channel number,
                asl.w   #$1,d2          ; x 2:
                move.w  (a0,d2.l),d2    ; d2 = the channel's last period
                btst.b  #$7,$3(a2,d0.l) ; row flags bit 7: up or down
                beq.b   Mus_5CCB6       ; (clear: down)
                add.w   d2,d3           ; up: last period + the step
                bra.b   Mus_5CCBA
Mus_5CCB6:
                sub.w   d3,d2           ; down: last period - the step
                exg.l   d3,d2
Mus_5CCBA:
                move.w  d3,d1           ; d1 = the slid period
Mus_5CCBC:
                lea.l   MusLastPeriods(pc),a0
                move.w  d4,d2           ; channel number,
                asl.w   #$1,d2          ; x 2
                move.w  d1,(a0,d2.l)    ; remember the period
                move.w  d1,$6(a3)       ; AUDxPER
                moveq   #$0,d3
                moveq   #$0,d2
                moveq   #$0,d1
                move.b  $2(a2,d0.l),d2  ; volume
                move.b  $3(a2,d0.l),d1  ; flags
                move.w  MusFadeLevel(pc),d0 ; minus the fade,
                cmp.w   d0,d2           ; volume above the fade?
                bgt.b   Mus_5CCE8       ; yes: volume - fade
                move.w  #$1,d2          ; at least 1
                bra.b   Mus_5CCEA
Mus_5CCE8:
                sub.w   d0,d2
Mus_5CCEA:
                move.w  d2,$8(a3)       ; AUDxVOL
                adda.w  #$10,a3         ; next Paula channel
                addq.w  #$2,a1          ; next song row entry
                move.w  MusChannelBit(pc),d0 ; this channel's DMA bit
                lea.l   MusDmaOffMask(pc),a0
                btst.l  #$0,d1          ; flags bit 0 clear:
                bne.b   Mus_5CD04       ; (set: keep playing)
                add.w   d0,(a0)         ; retrigger this channel next row
Mus_5CD04:
                asl.w   #$1,d0          ; next channel's DMA bit
                move.w  d0,-$2(a0)      ; (ChannelBit)
                dbra    d4,Mus_5CC5A    ; the next channel
                move.w  MusDmaChannels(pc),($dff096).l
                lea.l   ($dff0a0).l,a3  ; a3 back at channel 0
                rts     
MusState:
                dc.b    $00,$00,$00,$00,$00,$00,$00,$00
MusChannelBit:
                dc.b    $00,$00
MusDmaOffMask:
                dc.b    $00,$00
MusRowPhase:
                dc.b    $00,$00
MusLastPeriods:
                dc.b    $00,$00,$00,$00,$00,$00,$00,$00
MusLevelTune:
                dc.b    $2F,$0E,$37,$00
                dc.b    $30,$0E,$38,$00
                dc.b    $2F,$0E,$37,$00
                dc.b    $30,$0E,$38,$00
                dc.b    $2F,$0C,$39,$00
                dc.b    $30,$0C,$3A,$00
                dc.b    $2F,$0C,$39,$00
                dc.b    $30,$0C,$3A,$00
                dc.b    $2F,$0E,$37,$00
                dc.b    $30,$0E,$38,$00
                dc.b    $2F,$0E,$37,$00
                dc.b    $31,$00,$3B,$00
                dc.b    $32,$0C,$3C,$00
                dc.b    $33,$0C,$3D,$00
                dc.b    $2F,$0C,$3C,$02
                dc.b    $34,$0C,$3E,$00
                dc.b    $35,$0C,$3F,$00
                dc.b    $36,$0C,$40,$00
                dc.b    $35,$0C,$3F,$00
                dc.b    $36,$0C,$40,$00
                dc.b    $2F,$0E,$37,$00
                dc.b    $30,$0E,$38,$00
                dc.b    $2F,$0C,$39,$00
                dc.b    $30,$0C,$3A,$00
                dc.b    $55,$0C,$56,$00
                dc.b    $30,$0A,$57,$00
                dc.b    $58,$0C,$5F,$0C
                dc.b    $59,$0C,$60,$0C
                dc.b    $5A,$0C,$61,$00
                dc.b    $5B,$0C,$62,$00
                dc.b    $5A,$0C,$61,$00
                dc.b    $5B,$0C,$62,$00
                dc.b    $5C,$00,$63,$00
                dc.b    $5D,$00,$64,$00
                dc.b    $58,$18,$65,$00
                dc.b    $5E,$18,$66,$00
                dc.b    $FF,$FF
MusBossTune:
                dc.b    $48,$00,$41,$00
                dc.b    $49,$00,$42,$00
                dc.b    $4A,$00,$43,$00
                dc.b    $4B,$00,$44,$00
                dc.b    $4C,$00,$45,$00
                dc.b    $4E,$00,$8B,$25
MusBossLoop:
                dc.b    $4F,$12,$51,$0C
                dc.b    $4F,$11,$52,$0C
                dc.b    $4F,$12,$51,$0C
                dc.b    $4F,$11,$53,$0C
                dc.b    $4F,$12,$51,$0C
                dc.b    $4F,$11,$52,$0C
                dc.b    $4F,$12,$51,$0C
                dc.b    $4F,$11,$53,$0C
                dc.b    $4F,$12,$54,$0C
                dc.b    $4F,$0F,$47,$1B
                dc.b    $4F,$10,$54,$0A
                dc.b    $4F,$0D,$47,$19
                dc.b    $50,$12,$53,$0C
                dc.b    $50,$14,$53,$0F
                dc.b    $50,$16,$53,$12
                dc.b    $50,$18,$53,$15
                dc.b    $FF,$FF
MusGameStart:
                dc.b    $01,$09,$04,$15,$04,$10,$07,$18
                dc.b    $02,$09,$05,$15,$05,$10,$08,$18
                dc.b    $02,$09,$05,$15,$05,$10,$08,$18
                dc.b    $03,$09,$06,$15,$06,$10,$09,$18
                dc.b    $0A,$00,$0A,$00,$0D,$00,$10,$00
                dc.b    $0B,$00,$0B,$00,$0D,$00,$11,$00
                dc.b    $0C,$00,$0C,$00,$0F,$00,$12,$00
                dc.b    $28,$18,$22,$18,$1B,$0C,$13,$0C
                dc.b    $23,$1D,$23,$18,$1C,$0C,$14,$0C
                dc.b    $24,$1F,$24,$1A,$1D,$13,$15,$0C
                dc.b    $25,$1D,$25,$18,$1E,$0C,$16,$0C
                dc.b    $28,$18,$26,$18,$1F,$0C,$13,$0C
                dc.b    $23,$1D,$27,$18,$20,$0C,$14,$0C
                dc.b    $24,$1F,$24,$1A,$21,$0C,$15,$0C
                dc.b    $25,$1D,$25,$18,$21,$0C,$16,$0C
                dc.b    $2D,$11,$2D,$0C,$29,$0C,$17,$0C
                dc.b    $2E,$11,$2E,$0C,$2A,$0C,$18,$0C
                dc.b    $2D,$13,$2D,$0E,$2B,$0C,$19,$0C
                dc.b    $2E,$13,$2E,$0E,$2C,$0C,$1A,$0C
                dc.b    $FF,$FF
MusStageClear:
                dc.b    $67,$00,$6D,$00,$77,$0C,$77,$00
                dc.b    $68,$00,$6E,$00,$77,$0C,$77,$00
                dc.b    $69,$00,$6F,$00,$77,$0E,$77,$02
                dc.b    $6A,$00,$70,$00,$77,$0E,$77,$02
                dc.b    $6B,$00,$71,$00,$78,$0C,$78,$00
                dc.b    $6C,$00,$72,$00,$78,$0C,$78,$00
                dc.b    $75,$00,$73,$00,$79,$0C,$79,$13
                dc.b    $76,$00,$74,$00,$7A,$0C,$7A,$13
                dc.b    $FF,$FF
MusGameOver:
                dc.b    $7B,$0C,$7F,$0C,$83,$0C,$87,$18
                dc.b    $7C,$0C,$80,$0C,$84,$0C,$88,$18
                dc.b    $7D,$0C,$81,$0C,$85,$0C,$89,$18
                dc.b    $7E,$00,$82,$00,$86,$0C,$8A,$18
                dc.b    $FF,$FF,$00,$00,$01,$0C,$00,$00
                dc.b    $00,$00,$00,$00,$02,$0C,$00,$00
                dc.b    $00,$00,$00,$00,$03,$0C,$00,$00
                dc.b    $00,$00,$00,$00,$04,$0C,$00,$00
                dc.b    $00,$00,$00,$00,$05,$0C,$00,$00
                dc.b    $00,$00,$00,$00,$06,$0C,$00,$00
                dc.b    $00,$00,$00,$00,$07,$0C,$00,$00
                dc.b    $00,$00,$00,$00,$08,$0C,$00,$00
                dc.b    $00,$00,$FF,$FF
MusPatterns:
; pattern 0
                dc.b    $00,$00,$00,$00
                dc.b    $00,$00,$00,$00
                dc.b    $00,$00,$00,$00
                dc.b    $00,$00,$00,$00
                dc.b    $00,$00,$00,$00
                dc.b    $00,$00,$00,$00
                dc.b    $00,$00,$00,$00
                dc.b    $00,$00,$00,$00
                dc.b    $00,$00,$00,$00
                dc.b    $00,$00,$00,$00
                dc.b    $00,$00,$00,$00
                dc.b    $00,$00,$00,$00
                dc.b    $00,$00,$00,$00
                dc.b    $00,$00,$00,$00
                dc.b    $00,$00,$00,$00
                dc.b    $00,$00,$00,$00
                dc.b    $00,$00,$00,$00
                dc.b    $00,$00,$00,$00
                dc.b    $00,$00,$00,$00
                dc.b    $00,$00,$00,$00
                dc.b    $00,$00,$00,$00
                dc.b    $00,$00,$00,$00
                dc.b    $00,$00,$00,$00
                dc.b    $00,$00,$00,$00
                dc.b    $FF,$FF
; pattern 1
                dc.b    $01,$09,$04,$01
                dc.b    $02,$09,$08,$01
                dc.b    $02,$09,$0C,$01
                dc.b    $02,$09,$10,$01
                dc.b    $02,$09,$14,$01
                dc.b    $02,$09,$18,$01
                dc.b    $02,$09,$1C,$01
                dc.b    $02,$09,$1E,$01
                dc.b    $02,$09,$20,$01
                dc.b    $02,$09,$22,$01
                dc.b    $02,$09,$24,$01
                dc.b    $02,$09,$26,$01
                dc.b    $02,$09,$28,$01
                dc.b    $02,$09,$2A,$01
                dc.b    $02,$09,$2C,$01
                dc.b    $02,$09,$2E,$01
                dc.b    $02,$09,$30,$01
                dc.b    $02,$09,$32,$01
                dc.b    $02,$09,$34,$01
                dc.b    $02,$09,$36,$01
                dc.b    $02,$09,$38,$01
                dc.b    $02,$09,$3A,$01
                dc.b    $02,$09,$3C,$01
                dc.b    $02,$09,$3E,$01
                dc.b    $FF,$FF
; pattern 2
                dc.b    $02,$09,$40,$01
                dc.b    $02,$09,$40,$01
                dc.b    $02,$09,$40,$01
                dc.b    $02,$09,$40,$01
                dc.b    $02,$09,$40,$01
                dc.b    $02,$09,$40,$01
                dc.b    $02,$09,$40,$01
                dc.b    $02,$09,$40,$01
                dc.b    $02,$09,$40,$01
                dc.b    $02,$09,$40,$01
                dc.b    $02,$09,$40,$01
                dc.b    $02,$09,$40,$01
                dc.b    $02,$09,$40,$01
                dc.b    $02,$09,$40,$01
                dc.b    $02,$09,$40,$01
                dc.b    $02,$09,$40,$01
                dc.b    $02,$09,$40,$01
                dc.b    $02,$09,$40,$01
                dc.b    $02,$09,$40,$01
                dc.b    $02,$09,$40,$01
                dc.b    $02,$09,$40,$01
                dc.b    $02,$09,$40,$01
                dc.b    $02,$09,$40,$01
                dc.b    $02,$09,$40,$01
                dc.b    $FF,$FF
; pattern 3
                dc.b    $02,$09,$3E,$01
                dc.b    $02,$09,$3C,$01
                dc.b    $02,$09,$3A,$01
                dc.b    $02,$09,$38,$01
                dc.b    $02,$09,$36,$01
                dc.b    $02,$09,$34,$01
                dc.b    $02,$09,$32,$01
                dc.b    $02,$09,$30,$01
                dc.b    $02,$09,$2E,$01
                dc.b    $02,$09,$2C,$01
                dc.b    $02,$09,$2A,$01
                dc.b    $02,$09,$28,$01
                dc.b    $02,$09,$26,$01
                dc.b    $02,$09,$24,$01
                dc.b    $02,$09,$22,$01
                dc.b    $02,$09,$20,$01
                dc.b    $02,$09,$1E,$01
                dc.b    $02,$09,$1C,$01
                dc.b    $02,$09,$18,$01
                dc.b    $02,$09,$14,$01
                dc.b    $02,$09,$10,$01
                dc.b    $02,$09,$0C,$01
                dc.b    $02,$09,$08,$01
                dc.b    $02,$09,$04,$00
                dc.b    $FF,$FF
; pattern 4
                dc.b    $07,$09,$04,$01
                dc.b    $07,$09,$08,$01
                dc.b    $07,$09,$0C,$01
                dc.b    $07,$09,$10,$01
                dc.b    $07,$09,$14,$01
                dc.b    $07,$09,$18,$01
                dc.b    $07,$09,$1C,$01
                dc.b    $07,$09,$1E,$01
                dc.b    $07,$09,$20,$01
                dc.b    $07,$09,$22,$01
                dc.b    $07,$09,$24,$01
                dc.b    $07,$09,$26,$01
                dc.b    $07,$09,$28,$01
                dc.b    $07,$09,$2A,$01
                dc.b    $07,$09,$2C,$01
                dc.b    $07,$09,$2E,$01
                dc.b    $07,$09,$30,$01
                dc.b    $07,$09,$32,$01
                dc.b    $07,$09,$34,$01
                dc.b    $07,$09,$36,$01
                dc.b    $07,$09,$38,$01
                dc.b    $07,$09,$3A,$01
                dc.b    $07,$09,$3C,$01
                dc.b    $07,$09,$3E,$01
                dc.b    $FF,$FF
; pattern 5
                dc.b    $07,$09,$40,$01
                dc.b    $07,$09,$40,$01
                dc.b    $07,$09,$40,$01
                dc.b    $07,$09,$40,$01
                dc.b    $07,$09,$40,$01
                dc.b    $07,$09,$40,$01
                dc.b    $07,$09,$40,$01
                dc.b    $07,$09,$40,$01
                dc.b    $07,$09,$40,$01
                dc.b    $07,$09,$40,$01
                dc.b    $07,$09,$40,$01
                dc.b    $07,$09,$40,$01
                dc.b    $07,$09,$40,$01
                dc.b    $07,$09,$40,$01
                dc.b    $07,$09,$40,$01
                dc.b    $07,$09,$40,$01
                dc.b    $07,$09,$40,$01
                dc.b    $07,$09,$40,$01
                dc.b    $07,$09,$40,$01
                dc.b    $07,$09,$40,$01
                dc.b    $07,$09,$40,$01
                dc.b    $07,$09,$40,$01
                dc.b    $07,$09,$40,$01
                dc.b    $07,$09,$40,$01
                dc.b    $FF,$FF
; pattern 6
                dc.b    $07,$09,$3E,$01
                dc.b    $07,$09,$3C,$01
                dc.b    $07,$09,$3A,$01
                dc.b    $07,$09,$38,$01
                dc.b    $07,$09,$36,$01
                dc.b    $07,$09,$34,$01
                dc.b    $07,$09,$32,$01
                dc.b    $07,$09,$30,$01
                dc.b    $07,$09,$2E,$01
                dc.b    $07,$09,$2C,$01
                dc.b    $07,$09,$2A,$01
                dc.b    $07,$09,$28,$01
                dc.b    $07,$09,$26,$01
                dc.b    $07,$09,$24,$01
                dc.b    $07,$09,$22,$01
                dc.b    $07,$09,$20,$01
                dc.b    $07,$09,$1E,$01
                dc.b    $07,$09,$1C,$01
                dc.b    $07,$09,$18,$01
                dc.b    $07,$09,$14,$01
                dc.b    $07,$09,$10,$01
                dc.b    $07,$09,$0C,$01
                dc.b    $07,$09,$08,$01
                dc.b    $07,$09,$04,$00
                dc.b    $FF,$FF
; pattern 7
                dc.b    $05,$09,$04,$01
                dc.b    $05,$09,$08,$01
                dc.b    $05,$09,$0C,$01
                dc.b    $05,$09,$10,$01
                dc.b    $05,$09,$14,$01
                dc.b    $05,$09,$18,$01
                dc.b    $05,$09,$1C,$01
                dc.b    $05,$09,$1E,$01
                dc.b    $05,$09,$20,$01
                dc.b    $05,$09,$22,$01
                dc.b    $05,$09,$24,$01
                dc.b    $05,$09,$26,$01
                dc.b    $05,$09,$28,$01
                dc.b    $05,$09,$2A,$01
                dc.b    $05,$09,$2C,$01
                dc.b    $05,$09,$2E,$01
                dc.b    $05,$09,$30,$01
                dc.b    $05,$09,$32,$01
                dc.b    $05,$09,$34,$01
                dc.b    $05,$09,$36,$01
                dc.b    $05,$09,$38,$01
                dc.b    $05,$09,$3A,$01
                dc.b    $05,$09,$3C,$01
                dc.b    $05,$09,$3E,$01
                dc.b    $FF,$FF
; pattern 8
                dc.b    $05,$09,$40,$01
                dc.b    $05,$09,$40,$01
                dc.b    $05,$09,$40,$01
                dc.b    $05,$09,$40,$01
                dc.b    $05,$09,$40,$01
                dc.b    $05,$09,$40,$01
                dc.b    $05,$09,$40,$01
                dc.b    $05,$09,$40,$01
                dc.b    $05,$09,$40,$01
                dc.b    $05,$09,$40,$01
                dc.b    $05,$09,$40,$01
                dc.b    $05,$09,$40,$01
                dc.b    $05,$09,$40,$01
                dc.b    $05,$09,$40,$01
                dc.b    $05,$09,$40,$01
                dc.b    $05,$09,$40,$01
                dc.b    $05,$09,$40,$01
                dc.b    $05,$09,$40,$01
                dc.b    $05,$09,$40,$01
                dc.b    $05,$09,$40,$01
                dc.b    $05,$09,$40,$01
                dc.b    $05,$09,$40,$01
                dc.b    $05,$09,$40,$01
                dc.b    $05,$09,$40,$01
                dc.b    $FF,$FF
; pattern 9
                dc.b    $05,$09,$3E,$01
                dc.b    $05,$09,$3C,$01
                dc.b    $05,$09,$3A,$01
                dc.b    $05,$09,$38,$01
                dc.b    $05,$09,$36,$01
                dc.b    $05,$09,$34,$01
                dc.b    $05,$09,$32,$01
                dc.b    $05,$09,$30,$01
                dc.b    $05,$09,$2E,$01
                dc.b    $05,$09,$2C,$01
                dc.b    $05,$09,$2A,$01
                dc.b    $05,$09,$28,$01
                dc.b    $05,$09,$26,$01
                dc.b    $05,$09,$24,$01
                dc.b    $05,$09,$22,$01
                dc.b    $05,$09,$20,$01
                dc.b    $05,$09,$1E,$01
                dc.b    $05,$09,$1C,$01
                dc.b    $05,$09,$18,$01
                dc.b    $05,$09,$14,$01
                dc.b    $05,$09,$10,$01
                dc.b    $05,$09,$0C,$01
                dc.b    $05,$09,$08,$01
                dc.b    $05,$09,$04,$00
                dc.b    $FF,$FF
; pattern 10
                dc.b    $04,$0B,$36,$01
                dc.b    $04,$0B,$36,$01
                dc.b    $04,$0B,$36,$01
                dc.b    $04,$0E,$36,$01
                dc.b    $04,$0E,$36,$01
                dc.b    $04,$0E,$36,$01
                dc.b    $04,$12,$36,$01
                dc.b    $04,$12,$36,$01
                dc.b    $04,$12,$36,$01
                dc.b    $04,$0E,$36,$01
                dc.b    $04,$0E,$36,$01
                dc.b    $04,$0E,$36,$01
                dc.b    $04,$12,$36,$01
                dc.b    $04,$12,$36,$01
                dc.b    $04,$12,$36,$01
                dc.b    $04,$17,$36,$01
                dc.b    $04,$17,$36,$01
                dc.b    $04,$17,$36,$01
                dc.b    $04,$12,$36,$01
                dc.b    $04,$12,$36,$01
                dc.b    $04,$12,$36,$01
                dc.b    $04,$17,$36,$01
                dc.b    $04,$17,$36,$01
                dc.b    $04,$17,$36,$01
                dc.b    $FF,$FF
; pattern 11
                dc.b    $04,$1A,$36,$01
                dc.b    $04,$1A,$36,$01
                dc.b    $04,$1A,$36,$01
                dc.b    $04,$17,$36,$01
                dc.b    $04,$17,$36,$01
                dc.b    $04,$17,$36,$01
                dc.b    $04,$1A,$36,$01
                dc.b    $04,$1A,$36,$01
                dc.b    $04,$1A,$36,$01
                dc.b    $04,$1E,$36,$01
                dc.b    $04,$1E,$36,$01
                dc.b    $04,$1E,$36,$01
                dc.b    $04,$1A,$36,$01
                dc.b    $04,$1A,$36,$01
                dc.b    $04,$1A,$36,$01
                dc.b    $04,$1E,$36,$01
                dc.b    $04,$1E,$36,$01
                dc.b    $04,$1E,$36,$01
                dc.b    $04,$23,$36,$01
                dc.b    $04,$23,$36,$01
                dc.b    $04,$23,$36,$01
                dc.b    $04,$1E,$36,$01
                dc.b    $04,$1E,$36,$01
                dc.b    $04,$1E,$36,$01
                dc.b    $FF,$FF
; pattern 12
                dc.b    $04,$23,$36,$01
                dc.b    $04,$23,$36,$01
                dc.b    $04,$23,$36,$01
                dc.b    $04,$26,$36,$01
                dc.b    $04,$26,$36,$01
                dc.b    $04,$26,$36,$01
                dc.b    $04,$23,$36,$01
                dc.b    $04,$23,$36,$01
                dc.b    $04,$23,$36,$01
                dc.b    $04,$26,$36,$01
                dc.b    $04,$26,$36,$01
                dc.b    $04,$26,$36,$01
                dc.b    $07,$1E,$36,$01
                dc.b    $07,$1E,$36,$01
                dc.b    $07,$1E,$36,$01
                dc.b    $07,$1A,$36,$01
                dc.b    $07,$1A,$36,$01
                dc.b    $07,$1A,$36,$01
                dc.b    $07,$1E,$36,$01
                dc.b    $07,$1E,$36,$01
                dc.b    $07,$1E,$36,$01
                dc.b    $07,$23,$36,$01
                dc.b    $07,$23,$36,$01
                dc.b    $07,$23,$36,$00
                dc.b    $FF,$FF
; pattern 13
                dc.b    $03,$0B,$36,$01
                dc.b    $03,$0B,$36,$01
                dc.b    $03,$0B,$36,$01
                dc.b    $03,$0E,$36,$01
                dc.b    $03,$0E,$36,$01
                dc.b    $03,$0E,$36,$01
                dc.b    $03,$12,$36,$01
                dc.b    $03,$12,$36,$01
                dc.b    $03,$12,$36,$01
                dc.b    $03,$0E,$36,$01
                dc.b    $03,$0E,$36,$01
                dc.b    $03,$0E,$36,$01
                dc.b    $03,$12,$36,$01
                dc.b    $03,$12,$36,$01
                dc.b    $03,$12,$36,$01
                dc.b    $03,$17,$36,$01
                dc.b    $03,$17,$36,$01
                dc.b    $03,$17,$36,$01
                dc.b    $03,$12,$36,$01
                dc.b    $03,$12,$36,$01
                dc.b    $03,$12,$36,$01
                dc.b    $03,$17,$36,$01
                dc.b    $03,$17,$36,$01
                dc.b    $03,$17,$36,$01
                dc.b    $FF,$FF
; pattern 14
                dc.b    $03,$1A,$36,$01
                dc.b    $03,$1A,$36,$01
                dc.b    $03,$1A,$36,$01
                dc.b    $03,$17,$36,$01
                dc.b    $03,$17,$36,$01
                dc.b    $03,$17,$36,$01
                dc.b    $03,$1A,$36,$01
                dc.b    $03,$1A,$36,$01
                dc.b    $03,$1A,$36,$01
                dc.b    $06,$12,$36,$01
                dc.b    $06,$12,$36,$01
                dc.b    $06,$12,$36,$01
                dc.b    $03,$1A,$36,$01
                dc.b    $03,$1A,$36,$01
                dc.b    $03,$1A,$36,$01
                dc.b    $06,$12,$36,$01
                dc.b    $06,$12,$36,$01
                dc.b    $06,$12,$36,$01
                dc.b    $06,$17,$36,$01
                dc.b    $06,$17,$36,$01
                dc.b    $06,$17,$36,$01
                dc.b    $06,$12,$36,$01
                dc.b    $06,$12,$36,$01
                dc.b    $06,$12,$36,$01
                dc.b    $FF,$FF
; pattern 15
                dc.b    $06,$17,$36,$01
                dc.b    $06,$17,$36,$01
                dc.b    $06,$17,$36,$01
                dc.b    $06,$1A,$36,$01
                dc.b    $06,$1A,$36,$01
                dc.b    $06,$1A,$36,$01
                dc.b    $06,$17,$36,$01
                dc.b    $06,$17,$36,$01
                dc.b    $06,$17,$36,$01
                dc.b    $06,$1A,$36,$01
                dc.b    $06,$1A,$36,$01
                dc.b    $06,$1A,$36,$01
                dc.b    $06,$1E,$36,$01
                dc.b    $06,$1E,$36,$01
                dc.b    $06,$1E,$36,$01
                dc.b    $06,$1A,$36,$01
                dc.b    $06,$1A,$36,$01
                dc.b    $06,$1A,$36,$01
                dc.b    $06,$1E,$36,$01
                dc.b    $06,$1E,$36,$01
                dc.b    $06,$1E,$36,$01
                dc.b    $06,$23,$36,$01
                dc.b    $06,$23,$36,$01
                dc.b    $06,$23,$36,$00
                dc.b    $FF,$FF
; pattern 16
                dc.b    $02,$0B,$36,$01
                dc.b    $02,$0B,$36,$01
                dc.b    $02,$0B,$36,$01
                dc.b    $02,$0E,$36,$01
                dc.b    $02,$0E,$36,$01
                dc.b    $02,$0E,$36,$01
                dc.b    $02,$12,$36,$01
                dc.b    $02,$12,$36,$01
                dc.b    $02,$12,$36,$01
                dc.b    $02,$0E,$36,$01
                dc.b    $02,$0E,$36,$01
                dc.b    $02,$0E,$36,$01
                dc.b    $02,$12,$36,$01
                dc.b    $02,$12,$36,$01
                dc.b    $02,$12,$36,$01
                dc.b    $02,$17,$36,$01
                dc.b    $02,$17,$36,$01
                dc.b    $02,$17,$36,$01
                dc.b    $02,$12,$36,$01
                dc.b    $02,$12,$36,$01
                dc.b    $02,$12,$36,$01
                dc.b    $02,$17,$36,$01
                dc.b    $02,$17,$36,$01
                dc.b    $02,$17,$36,$01
                dc.b    $FF,$FF
; pattern 17
                dc.b    $02,$1A,$36,$01
                dc.b    $02,$1A,$36,$01
                dc.b    $02,$1A,$36,$01
                dc.b    $02,$17,$36,$01
                dc.b    $02,$17,$36,$01
                dc.b    $02,$17,$36,$01
                dc.b    $02,$1A,$36,$01
                dc.b    $02,$1A,$36,$01
                dc.b    $02,$1A,$36,$01
                dc.b    $02,$1E,$36,$01
                dc.b    $02,$1E,$36,$01
                dc.b    $02,$1E,$36,$01
                dc.b    $02,$1A,$36,$01
                dc.b    $02,$1A,$36,$01
                dc.b    $02,$1A,$36,$01
                dc.b    $02,$1E,$36,$01
                dc.b    $02,$1E,$36,$01
                dc.b    $02,$1E,$36,$01
                dc.b    $02,$23,$36,$01
                dc.b    $02,$23,$36,$01
                dc.b    $02,$23,$36,$01
                dc.b    $02,$1E,$36,$01
                dc.b    $02,$1E,$36,$01
                dc.b    $02,$1E,$36,$01
                dc.b    $FF,$FF
; pattern 18
                dc.b    $02,$23,$36,$01
                dc.b    $02,$23,$36,$01
                dc.b    $02,$23,$36,$01
                dc.b    $02,$26,$36,$01
                dc.b    $02,$26,$36,$01
                dc.b    $02,$26,$36,$01
                dc.b    $02,$23,$36,$01
                dc.b    $02,$23,$36,$01
                dc.b    $02,$23,$36,$01
                dc.b    $02,$26,$36,$01
                dc.b    $02,$26,$36,$01
                dc.b    $02,$26,$36,$01
                dc.b    $02,$1E,$36,$01
                dc.b    $02,$1E,$36,$01
                dc.b    $02,$1E,$36,$01
                dc.b    $02,$1A,$36,$01
                dc.b    $02,$1A,$36,$01
                dc.b    $02,$1A,$36,$01
                dc.b    $02,$1E,$36,$01
                dc.b    $02,$1E,$36,$01
                dc.b    $02,$1E,$36,$01
                dc.b    $02,$23,$36,$01
                dc.b    $02,$23,$36,$01
                dc.b    $02,$23,$36,$00
                dc.b    $FF,$FF
; pattern 19
                dc.b    $01,$0B,$40,$01
                dc.b    $02,$0B,$36,$01
                dc.b    $02,$0B,$36,$00
                dc.b    $01,$12,$40,$01
                dc.b    $02,$12,$36,$01
                dc.b    $02,$12,$36,$00
                dc.b    $01,$17,$40,$01
                dc.b    $02,$17,$36,$01
                dc.b    $02,$17,$36,$00
                dc.b    $01,$0B,$40,$01
                dc.b    $02,$0B,$36,$01
                dc.b    $02,$0B,$36,$00
                dc.b    $01,$12,$40,$01
                dc.b    $02,$12,$36,$01
                dc.b    $02,$12,$36,$00
                dc.b    $01,$17,$40,$01
                dc.b    $02,$17,$36,$01
                dc.b    $02,$17,$36,$00
                dc.b    $01,$0E,$40,$01
                dc.b    $02,$0E,$36,$01
                dc.b    $02,$0E,$36,$00
                dc.b    $01,$15,$40,$01
                dc.b    $02,$15,$36,$01
                dc.b    $02,$15,$36,$00
                dc.b    $FF,$FF
; pattern 20
                dc.b    $01,$1A,$40,$01
                dc.b    $02,$1A,$36,$01
                dc.b    $02,$1A,$36,$00
                dc.b    $01,$0E,$40,$01
                dc.b    $02,$0E,$36,$01
                dc.b    $02,$0E,$36,$00
                dc.b    $01,$15,$40,$01
                dc.b    $02,$15,$36,$01
                dc.b    $02,$15,$36,$00
                dc.b    $01,$1A,$40,$01
                dc.b    $02,$1A,$36,$01
                dc.b    $02,$1A,$36,$00
                dc.b    $01,$10,$40,$01
                dc.b    $02,$10,$36,$01
                dc.b    $02,$10,$36,$00
                dc.b    $01,$17,$40,$01
                dc.b    $02,$17,$36,$01
                dc.b    $02,$17,$36,$00
                dc.b    $01,$1C,$40,$01
                dc.b    $02,$1C,$36,$01
                dc.b    $02,$1C,$36,$00
                dc.b    $01,$10,$40,$01
                dc.b    $02,$10,$36,$01
                dc.b    $02,$10,$36,$00
                dc.b    $FF,$FF
; pattern 21
                dc.b    $01,$17,$40,$01
                dc.b    $02,$17,$36,$01
                dc.b    $02,$17,$36,$00
                dc.b    $01,$1C,$40,$01
                dc.b    $02,$1C,$36,$01
                dc.b    $02,$1C,$36,$00
                dc.b    $01,$10,$40,$01
                dc.b    $02,$10,$36,$01
                dc.b    $02,$10,$36,$00
                dc.b    $01,$17,$40,$01
                dc.b    $02,$17,$36,$01
                dc.b    $02,$17,$36,$00
                dc.b    $01,$1C,$40,$01
                dc.b    $02,$1C,$36,$01
                dc.b    $02,$1C,$36,$00
                dc.b    $01,$10,$40,$01
                dc.b    $02,$10,$36,$01
                dc.b    $02,$10,$36,$00
                dc.b    $01,$17,$40,$01
                dc.b    $02,$17,$36,$01
                dc.b    $02,$17,$36,$00
                dc.b    $01,$1C,$40,$01
                dc.b    $02,$1C,$36,$01
                dc.b    $02,$1C,$36,$00
                dc.b    $FF,$FF
; pattern 22
                dc.b    $01,$10,$40,$01
                dc.b    $02,$10,$36,$01
                dc.b    $02,$10,$36,$00
                dc.b    $01,$17,$40,$01
                dc.b    $02,$17,$36,$01
                dc.b    $02,$17,$36,$00
                dc.b    $01,$1C,$40,$01
                dc.b    $02,$1C,$36,$01
                dc.b    $02,$1C,$36,$00
                dc.b    $01,$10,$40,$01
                dc.b    $02,$10,$36,$01
                dc.b    $02,$10,$36,$00
                dc.b    $01,$0E,$40,$01
                dc.b    $02,$0E,$36,$01
                dc.b    $02,$0E,$36,$00
                dc.b    $01,$15,$40,$01
                dc.b    $02,$15,$36,$01
                dc.b    $02,$15,$36,$00
                dc.b    $01,$1A,$40,$01
                dc.b    $02,$1A,$36,$01
                dc.b    $02,$1A,$36,$00
                dc.b    $01,$0E,$40,$01
                dc.b    $02,$0E,$36,$01
                dc.b    $02,$0E,$36,$00
                dc.b    $FF,$FF
; pattern 23
                dc.b    $01,$0E,$40,$01
                dc.b    $02,$0E,$36,$01
                dc.b    $02,$0E,$36,$00
                dc.b    $01,$15,$40,$01
                dc.b    $02,$15,$36,$01
                dc.b    $02,$15,$36,$00
                dc.b    $01,$1A,$40,$01
                dc.b    $02,$1A,$36,$01
                dc.b    $02,$1A,$36,$00
                dc.b    $01,$0E,$40,$01
                dc.b    $02,$0E,$36,$01
                dc.b    $02,$0E,$36,$00
                dc.b    $01,$15,$40,$01
                dc.b    $02,$15,$36,$01
                dc.b    $02,$15,$36,$00
                dc.b    $01,$1A,$40,$01
                dc.b    $02,$1A,$36,$01
                dc.b    $02,$1A,$36,$00
                dc.b    $01,$10,$40,$01
                dc.b    $02,$10,$36,$01
                dc.b    $02,$10,$36,$00
                dc.b    $01,$15,$40,$01
                dc.b    $02,$15,$36,$01
                dc.b    $02,$15,$36,$00
                dc.b    $FF,$FF
; pattern 24
                dc.b    $01,$1A,$40,$01
                dc.b    $02,$1A,$36,$01
                dc.b    $02,$1A,$36,$00
                dc.b    $01,$0E,$40,$01
                dc.b    $02,$0E,$36,$01
                dc.b    $02,$0E,$36,$00
                dc.b    $01,$15,$40,$01
                dc.b    $02,$15,$36,$01
                dc.b    $02,$15,$36,$00
                dc.b    $01,$1A,$40,$01
                dc.b    $02,$1A,$36,$01
                dc.b    $02,$1A,$36,$00
                dc.b    $01,$0E,$40,$01
                dc.b    $02,$0E,$36,$01
                dc.b    $02,$0E,$36,$00
                dc.b    $01,$1A,$40,$01
                dc.b    $02,$1A,$36,$01
                dc.b    $02,$1A,$36,$00
                dc.b    $01,$0E,$40,$01
                dc.b    $02,$0E,$36,$01
                dc.b    $02,$0E,$36,$00
                dc.b    $01,$1A,$40,$01
                dc.b    $02,$1A,$36,$01
                dc.b    $02,$1A,$36,$00
                dc.b    $FF,$FF
; pattern 25
                dc.b    $01,$10,$40,$01
                dc.b    $02,$10,$36,$01
                dc.b    $02,$10,$36,$00
                dc.b    $01,$17,$40,$01
                dc.b    $02,$17,$36,$01
                dc.b    $02,$17,$36,$00
                dc.b    $01,$1C,$40,$01
                dc.b    $02,$1C,$36,$01
                dc.b    $02,$1C,$36,$00
                dc.b    $01,$10,$40,$01
                dc.b    $02,$10,$36,$01
                dc.b    $02,$10,$36,$00
                dc.b    $01,$17,$40,$01
                dc.b    $02,$17,$36,$01
                dc.b    $02,$17,$36,$00
                dc.b    $01,$1C,$40,$01
                dc.b    $02,$1C,$36,$01
                dc.b    $02,$1C,$36,$00
                dc.b    $01,$10,$40,$01
                dc.b    $02,$10,$36,$01
                dc.b    $02,$10,$36,$00
                dc.b    $01,$17,$40,$01
                dc.b    $02,$17,$36,$01
                dc.b    $02,$17,$36,$00
                dc.b    $FF,$FF
; pattern 26
                dc.b    $01,$1C,$40,$01
                dc.b    $02,$1C,$36,$01
                dc.b    $02,$1C,$36,$00
                dc.b    $01,$10,$40,$01
                dc.b    $02,$10,$36,$01
                dc.b    $02,$10,$36,$00
                dc.b    $01,$17,$40,$01
                dc.b    $02,$17,$36,$01
                dc.b    $02,$17,$36,$00
                dc.b    $01,$1C,$40,$01
                dc.b    $02,$1C,$36,$01
                dc.b    $02,$1C,$36,$00
                dc.b    $01,$10,$40,$01
                dc.b    $02,$10,$36,$01
                dc.b    $02,$10,$36,$00
                dc.b    $01,$1C,$40,$01
                dc.b    $02,$1C,$36,$01
                dc.b    $02,$1C,$36,$00
                dc.b    $01,$10,$40,$01
                dc.b    $02,$10,$36,$01
                dc.b    $02,$10,$36,$00
                dc.b    $01,$1C,$40,$01
                dc.b    $02,$1C,$36,$01
                dc.b    $02,$1C,$36,$00
                dc.b    $FF,$FF
; pattern 27
                dc.b    $03,$0B,$40,$01
                dc.b    $03,$0B,$40,$01
                dc.b    $03,$0B,$40,$01
                dc.b    $03,$0B,$40,$01
                dc.b    $03,$0B,$40,$01
                dc.b    $03,$0B,$40,$01
                dc.b    $03,$0B,$40,$01
                dc.b    $03,$0B,$40,$01
                dc.b    $03,$0B,$40,$01
                dc.b    $03,$0B,$40,$01
                dc.b    $03,$0B,$40,$01
                dc.b    $03,$0B,$40,$01
                dc.b    $03,$0B,$40,$01
                dc.b    $03,$0B,$40,$01
                dc.b    $03,$0B,$40,$01
                dc.b    $03,$0B,$40,$01
                dc.b    $03,$0B,$2C,$01
                dc.b    $03,$0B,$18,$00
                dc.b    $03,$0E,$40,$01
                dc.b    $03,$0E,$40,$01
                dc.b    $03,$0E,$40,$01
                dc.b    $03,$0E,$40,$01
                dc.b    $03,$0E,$2C,$01
                dc.b    $03,$0E,$18,$01
                dc.b    $FF,$FF
; pattern 28
                dc.b    $03,$0E,$40,$01
                dc.b    $03,$0E,$40,$01
                dc.b    $03,$0E,$40,$01
                dc.b    $03,$0E,$40,$01
                dc.b    $03,$0E,$40,$01
                dc.b    $03,$0E,$40,$01
                dc.b    $03,$0E,$40,$01
                dc.b    $03,$0E,$40,$01
                dc.b    $03,$0E,$40,$01
                dc.b    $03,$0E,$40,$01
                dc.b    $03,$0E,$2C,$01
                dc.b    $03,$0E,$18,$00
                dc.b    $03,$10,$40,$01
                dc.b    $03,$10,$2C,$01
                dc.b    $03,$10,$18,$00
                dc.b    $03,$12,$40,$01
                dc.b    $03,$12,$2C,$01
                dc.b    $03,$12,$18,$00
                dc.b    $03,$10,$40,$01
                dc.b    $03,$10,$40,$01
                dc.b    $03,$10,$40,$01
                dc.b    $03,$10,$40,$01
                dc.b    $03,$10,$40,$01
                dc.b    $03,$10,$2C,$01
                dc.b    $FF,$FF
; pattern 29
                dc.b    $03,$09,$40,$01
                dc.b    $03,$09,$40,$01
                dc.b    $03,$09,$40,$01
                dc.b    $03,$09,$40,$01
                dc.b    $03,$09,$40,$01
                dc.b    $03,$09,$40,$01
                dc.b    $03,$09,$40,$01
                dc.b    $03,$09,$40,$01
                dc.b    $03,$09,$40,$01
                dc.b    $03,$09,$40,$01
                dc.b    $03,$09,$40,$01
                dc.b    $03,$09,$40,$01
                dc.b    $03,$09,$40,$01
                dc.b    $03,$09,$40,$01
                dc.b    $03,$09,$40,$01
                dc.b    $03,$09,$40,$01
                dc.b    $03,$09,$40,$01
                dc.b    $03,$09,$40,$01
                dc.b    $03,$09,$40,$01
                dc.b    $03,$09,$40,$01
                dc.b    $03,$09,$40,$01
                dc.b    $03,$09,$40,$01
                dc.b    $03,$09,$2C,$01
                dc.b    $03,$09,$18,$00
                dc.b    $FF,$FF
; pattern 30
                dc.b    $03,$10,$40,$01
                dc.b    $03,$10,$40,$01
                dc.b    $03,$10,$40,$01
                dc.b    $03,$10,$40,$01
                dc.b    $03,$10,$40,$01
                dc.b    $03,$10,$40,$01
                dc.b    $03,$10,$40,$01
                dc.b    $03,$10,$40,$01
                dc.b    $03,$10,$40,$01
                dc.b    $03,$10,$40,$01
                dc.b    $03,$10,$2C,$01
                dc.b    $03,$10,$18,$00
                dc.b    $03,$0E,$40,$01
                dc.b    $03,$0E,$40,$01
                dc.b    $03,$0E,$40,$01
                dc.b    $03,$0E,$40,$01
                dc.b    $03,$0E,$40,$01
                dc.b    $03,$0E,$40,$01
                dc.b    $03,$0E,$40,$01
                dc.b    $03,$0E,$40,$01
                dc.b    $03,$0E,$40,$01
                dc.b    $03,$0E,$40,$01
                dc.b    $03,$0E,$2C,$01
                dc.b    $03,$0E,$18,$00
                dc.b    $FF,$FF
; pattern 31
                dc.b    $03,$15,$40,$01
                dc.b    $03,$15,$40,$00
                dc.b    $03,$17,$40,$01
                dc.b    $03,$17,$40,$01
                dc.b    $03,$17,$40,$01
                dc.b    $03,$17,$40,$01
                dc.b    $03,$17,$40,$01
                dc.b    $03,$17,$40,$01
                dc.b    $03,$17,$40,$01
                dc.b    $03,$17,$40,$01
                dc.b    $03,$17,$2C,$01
                dc.b    $03,$17,$18,$01
                dc.b    $03,$17,$40,$01
                dc.b    $03,$17,$40,$01
                dc.b    $03,$17,$40,$01
                dc.b    $03,$17,$40,$01
                dc.b    $03,$17,$2C,$01
                dc.b    $03,$17,$18,$00
                dc.b    $03,$1A,$40,$01
                dc.b    $03,$1A,$40,$01
                dc.b    $03,$1A,$40,$01
                dc.b    $03,$1A,$40,$01
                dc.b    $03,$1A,$2C,$01
                dc.b    $03,$1A,$18,$01
                dc.b    $FF,$FF
; pattern 32
                dc.b    $03,$1A,$40,$01
                dc.b    $03,$1A,$40,$01
                dc.b    $03,$1A,$40,$01
                dc.b    $03,$1A,$40,$01
                dc.b    $03,$1A,$40,$01
                dc.b    $03,$1A,$40,$01
                dc.b    $03,$1A,$40,$01
                dc.b    $03,$1A,$40,$01
                dc.b    $03,$1A,$40,$01
                dc.b    $03,$1A,$40,$01
                dc.b    $03,$1A,$2C,$01
                dc.b    $03,$1A,$18,$00
                dc.b    $06,$17,$40,$01
                dc.b    $06,$17,$40,$01
                dc.b    $06,$17,$40,$01
                dc.b    $06,$17,$40,$01
                dc.b    $06,$17,$40,$01
                dc.b    $06,$17,$40,$01
                dc.b    $06,$17,$40,$01
                dc.b    $06,$17,$40,$01
                dc.b    $06,$17,$40,$01
                dc.b    $06,$17,$40,$01
                dc.b    $06,$17,$40,$01
                dc.b    $06,$17,$40,$01
                dc.b    $FF,$FF
; pattern 33
                dc.b    $06,$17,$40,$01
                dc.b    $06,$17,$40,$01
                dc.b    $06,$17,$40,$01
                dc.b    $06,$17,$40,$01
                dc.b    $06,$17,$40,$01
                dc.b    $06,$17,$40,$01
                dc.b    $06,$17,$40,$01
                dc.b    $06,$17,$40,$01
                dc.b    $06,$17,$40,$01
                dc.b    $06,$17,$40,$01
                dc.b    $06,$17,$40,$01
                dc.b    $06,$17,$40,$01
                dc.b    $06,$17,$40,$01
                dc.b    $06,$17,$40,$01
                dc.b    $06,$17,$40,$01
                dc.b    $06,$17,$40,$01
                dc.b    $06,$17,$40,$01
                dc.b    $06,$17,$40,$01
                dc.b    $06,$17,$40,$01
                dc.b    $06,$17,$40,$01
                dc.b    $06,$17,$40,$01
                dc.b    $06,$17,$40,$01
                dc.b    $06,$17,$40,$01
                dc.b    $06,$17,$40,$01
                dc.b    $FF,$FF
; pattern 34
                dc.b    $04,$06,$36,$01
                dc.b    $04,$06,$2C,$00
                dc.b    $04,$08,$36,$01
                dc.b    $04,$08,$2C,$01
                dc.b    $04,$08,$2C,$01
                dc.b    $04,$08,$2C,$01
                dc.b    $04,$08,$2C,$01
                dc.b    $04,$08,$2C,$01
                dc.b    $04,$08,$2C,$01
                dc.b    $04,$08,$2C,$01
                dc.b    $04,$08,$22,$01
                dc.b    $04,$08,$18,$01
                dc.b    $04,$08,$36,$01
                dc.b    $04,$08,$2C,$01
                dc.b    $04,$08,$2C,$01
                dc.b    $04,$08,$2C,$01
                dc.b    $04,$08,$22,$01
                dc.b    $04,$08,$18,$00
                dc.b    $04,$09,$2C,$01
                dc.b    $04,$09,$2C,$01
                dc.b    $04,$09,$2C,$01
                dc.b    $04,$09,$2C,$01
                dc.b    $04,$09,$2C,$01
                dc.b    $04,$09,$2C,$01
                dc.b    $FF,$FF
; pattern 35
                dc.b    $04,$09,$36,$01
                dc.b    $04,$09,$2C,$01
                dc.b    $04,$09,$2C,$01
                dc.b    $04,$09,$2C,$01
                dc.b    $04,$09,$2C,$01
                dc.b    $04,$09,$2C,$01
                dc.b    $04,$09,$2C,$01
                dc.b    $04,$09,$2C,$01
                dc.b    $04,$09,$2C,$01
                dc.b    $04,$09,$2C,$01
                dc.b    $04,$09,$22,$01
                dc.b    $04,$09,$22,$00
                dc.b    $04,$0B,$36,$01
                dc.b    $04,$0B,$2C,$01
                dc.b    $04,$0B,$2C,$01
                dc.b    $04,$0B,$2C,$01
                dc.b    $04,$0B,$2C,$01
                dc.b    $04,$0B,$2C,$01
                dc.b    $04,$0B,$2C,$01
                dc.b    $04,$0B,$2C,$01
                dc.b    $04,$0B,$2C,$01
                dc.b    $04,$0B,$2C,$01
                dc.b    $04,$0B,$2C,$01
                dc.b    $04,$0B,$2C,$01
                dc.b    $FF,$FF
; pattern 36
                dc.b    $04,$09,$2C,$01
                dc.b    $04,$09,$2C,$01
                dc.b    $04,$09,$2C,$01
                dc.b    $04,$09,$2C,$01
                dc.b    $04,$09,$2C,$01
                dc.b    $04,$09,$2C,$01
                dc.b    $04,$09,$2C,$01
                dc.b    $04,$09,$2C,$01
                dc.b    $04,$09,$2C,$01
                dc.b    $04,$09,$2C,$01
                dc.b    $04,$09,$2C,$01
                dc.b    $04,$09,$2C,$01
                dc.b    $04,$09,$2C,$01
                dc.b    $04,$09,$2C,$01
                dc.b    $04,$09,$2C,$01
                dc.b    $04,$09,$2C,$01
                dc.b    $04,$09,$2C,$01
                dc.b    $04,$09,$2C,$01
                dc.b    $04,$09,$2C,$01
                dc.b    $04,$09,$2C,$01
                dc.b    $04,$09,$2C,$01
                dc.b    $04,$09,$2C,$01
                dc.b    $04,$09,$2C,$01
                dc.b    $04,$09,$22,$00
                dc.b    $FF,$FF
; pattern 37
                dc.b    $04,$0B,$36,$01
                dc.b    $04,$0B,$2C,$01
                dc.b    $04,$0B,$2C,$01
                dc.b    $04,$0B,$2C,$01
                dc.b    $04,$0B,$2C,$01
                dc.b    $04,$0B,$2C,$01
                dc.b    $04,$0B,$2C,$01
                dc.b    $04,$0B,$2C,$01
                dc.b    $04,$0B,$2C,$01
                dc.b    $04,$0B,$2C,$01
                dc.b    $04,$0B,$2C,$01
                dc.b    $04,$0B,$22,$00
                dc.b    $04,$09,$2C,$01
                dc.b    $04,$09,$2C,$01
                dc.b    $04,$09,$2C,$01
                dc.b    $04,$09,$2C,$01
                dc.b    $04,$09,$2C,$01
                dc.b    $04,$09,$2C,$01
                dc.b    $04,$09,$2C,$01
                dc.b    $04,$09,$2C,$01
                dc.b    $04,$09,$2C,$01
                dc.b    $04,$09,$2C,$01
                dc.b    $04,$09,$2C,$01
                dc.b    $04,$09,$22,$00
                dc.b    $FF,$FF
; pattern 38
                dc.b    $04,$08,$36,$01
                dc.b    $04,$08,$2C,$01
                dc.b    $04,$08,$2C,$01
                dc.b    $04,$08,$2C,$01
                dc.b    $04,$08,$2C,$01
                dc.b    $04,$08,$2C,$01
                dc.b    $04,$08,$2C,$01
                dc.b    $04,$08,$2C,$01
                dc.b    $04,$08,$2C,$01
                dc.b    $04,$08,$2C,$01
                dc.b    $04,$08,$2C,$01
                dc.b    $04,$08,$2C,$01
                dc.b    $04,$08,$2C,$01
                dc.b    $04,$08,$2C,$01
                dc.b    $04,$08,$2C,$01
                dc.b    $04,$08,$2C,$01
                dc.b    $04,$08,$2C,$01
                dc.b    $04,$08,$22,$00
                dc.b    $04,$09,$36,$01
                dc.b    $04,$09,$2C,$01
                dc.b    $04,$09,$2C,$01
                dc.b    $04,$09,$2C,$01
                dc.b    $04,$09,$2C,$01
                dc.b    $04,$09,$2C,$01
                dc.b    $FF,$FF
; pattern 39
                dc.b    $04,$09,$36,$01
                dc.b    $04,$09,$2C,$01
                dc.b    $04,$09,$2C,$01
                dc.b    $04,$09,$2C,$01
                dc.b    $04,$09,$2C,$01
                dc.b    $04,$09,$2C,$01
                dc.b    $04,$09,$36,$01
                dc.b    $04,$09,$2C,$01
                dc.b    $04,$09,$2C,$01
                dc.b    $04,$09,$36,$01
                dc.b    $04,$09,$2C,$01
                dc.b    $04,$09,$22,$00
                dc.b    $04,$0B,$36,$01
                dc.b    $04,$0B,$2C,$01
                dc.b    $04,$0B,$2C,$01
                dc.b    $04,$0B,$2C,$01
                dc.b    $04,$0B,$2C,$01
                dc.b    $04,$0B,$2C,$01
                dc.b    $04,$0B,$36,$01
                dc.b    $04,$0B,$2C,$01
                dc.b    $04,$0B,$2C,$01
                dc.b    $04,$0B,$2C,$01
                dc.b    $04,$0B,$2C,$01
                dc.b    $04,$0B,$2C,$01
                dc.b    $FF,$FF
; pattern 40
                dc.b    $04,$0B,$36,$01
                dc.b    $04,$0B,$2C,$01
                dc.b    $04,$0B,$2C,$01
                dc.b    $04,$0B,$2C,$01
                dc.b    $04,$0B,$2C,$01
                dc.b    $04,$0B,$2C,$01
                dc.b    $04,$0B,$2C,$01
                dc.b    $04,$0B,$2C,$01
                dc.b    $04,$0B,$2C,$01
                dc.b    $04,$0B,$2C,$01
                dc.b    $04,$0B,$2C,$01
                dc.b    $04,$0B,$2C,$01
                dc.b    $04,$0B,$2C,$01
                dc.b    $04,$0B,$2C,$01
                dc.b    $04,$0B,$2C,$01
                dc.b    $04,$0B,$2C,$01
                dc.b    $04,$0B,$2C,$01
                dc.b    $04,$0B,$22,$00
                dc.b    $04,$0E,$36,$01
                dc.b    $04,$0E,$2C,$01
                dc.b    $04,$0E,$2C,$01
                dc.b    $04,$0E,$2C,$01
                dc.b    $04,$0E,$2C,$01
                dc.b    $04,$0E,$2C,$01
                dc.b    $FF,$FF
; pattern 41
                dc.b    $03,$1A,$40,$01
                dc.b    $03,$1A,$2C,$01
                dc.b    $03,$1A,$18,$00
                dc.b    $03,$1A,$40,$01
                dc.b    $03,$1A,$40,$01
                dc.b    $03,$1A,$40,$01
                dc.b    $03,$1A,$40,$01
                dc.b    $03,$1A,$2C,$01
                dc.b    $03,$1A,$18,$00
                dc.b    $03,$19,$40,$01
                dc.b    $03,$19,$2C,$01
                dc.b    $03,$19,$18,$00
                dc.b    $03,$19,$40,$01
                dc.b    $03,$19,$40,$01
                dc.b    $03,$19,$40,$01
                dc.b    $03,$19,$40,$01
                dc.b    $03,$19,$2C,$01
                dc.b    $03,$19,$18,$00
                dc.b    $03,$17,$40,$01
                dc.b    $03,$17,$2C,$01
                dc.b    $03,$17,$18,$00
                dc.b    $03,$17,$40,$01
                dc.b    $03,$17,$40,$01
                dc.b    $03,$17,$40,$01
                dc.b    $FF,$FF
; pattern 42
                dc.b    $03,$17,$40,$01
                dc.b    $03,$17,$2C,$01
                dc.b    $03,$17,$18,$00
                dc.b    $03,$15,$40,$01
                dc.b    $03,$15,$2C,$01
                dc.b    $03,$15,$18,$00
                dc.b    $03,$15,$40,$01
                dc.b    $03,$15,$40,$01
                dc.b    $03,$15,$40,$01
                dc.b    $03,$15,$40,$01
                dc.b    $03,$15,$2C,$01
                dc.b    $03,$15,$18,$00
                dc.b    $03,$14,$40,$01
                dc.b    $03,$14,$40,$01
                dc.b    $03,$14,$40,$01
                dc.b    $03,$14,$40,$01
                dc.b    $03,$14,$2C,$01
                dc.b    $03,$14,$18,$00
                dc.b    $03,$15,$40,$01
                dc.b    $03,$15,$40,$01
                dc.b    $03,$15,$40,$01
                dc.b    $03,$15,$40,$01
                dc.b    $03,$15,$2C,$01
                dc.b    $03,$15,$18,$00
                dc.b    $FF,$FF
; pattern 43
                dc.b    $03,$1C,$40,$01
                dc.b    $03,$1C,$2C,$01
                dc.b    $03,$1C,$18,$00
                dc.b    $03,$1C,$40,$01
                dc.b    $03,$1C,$40,$01
                dc.b    $03,$1C,$40,$01
                dc.b    $03,$1C,$40,$01
                dc.b    $03,$1C,$2C,$01
                dc.b    $03,$1C,$18,$00
                dc.b    $03,$1A,$40,$01
                dc.b    $03,$1A,$2C,$01
                dc.b    $03,$1A,$18,$00
                dc.b    $03,$1A,$40,$01
                dc.b    $03,$1A,$40,$01
                dc.b    $03,$1A,$40,$01
                dc.b    $03,$1A,$40,$01
                dc.b    $03,$1A,$2C,$01
                dc.b    $03,$1A,$18,$00
                dc.b    $03,$19,$40,$01
                dc.b    $03,$19,$2C,$01
                dc.b    $03,$19,$18,$00
                dc.b    $03,$19,$40,$01
                dc.b    $03,$19,$40,$01
                dc.b    $03,$19,$40,$01
                dc.b    $FF,$FF
; pattern 44
                dc.b    $03,$19,$40,$01
                dc.b    $03,$19,$2C,$01
                dc.b    $03,$19,$18,$00
                dc.b    $03,$17,$40,$01
                dc.b    $03,$17,$2C,$01
                dc.b    $03,$17,$18,$00
                dc.b    $03,$17,$40,$01
                dc.b    $03,$17,$40,$01
                dc.b    $03,$17,$40,$01
                dc.b    $03,$17,$40,$01
                dc.b    $03,$17,$2C,$01
                dc.b    $03,$17,$18,$00
                dc.b    $03,$15,$40,$01
                dc.b    $03,$15,$40,$01
                dc.b    $03,$15,$40,$01
                dc.b    $03,$15,$40,$01
                dc.b    $03,$15,$2C,$01
                dc.b    $03,$15,$18,$00
                dc.b    $03,$17,$40,$01
                dc.b    $03,$17,$40,$01
                dc.b    $03,$17,$40,$01
                dc.b    $03,$17,$40,$01
                dc.b    $03,$17,$2C,$01
                dc.b    $03,$17,$18,$00
                dc.b    $FF,$FF
; pattern 45
                dc.b    $04,$15,$36,$01
                dc.b    $04,$15,$2C,$01
                dc.b    $04,$15,$2C,$00
                dc.b    $04,$15,$36,$01
                dc.b    $04,$15,$2C,$01
                dc.b    $04,$15,$2C,$01
                dc.b    $04,$15,$2C,$01
                dc.b    $04,$15,$2C,$01
                dc.b    $04,$15,$2C,$00
                dc.b    $04,$15,$36,$01
                dc.b    $04,$15,$2C,$01
                dc.b    $04,$15,$2C,$00
                dc.b    $04,$15,$36,$01
                dc.b    $04,$15,$2C,$01
                dc.b    $04,$15,$2C,$01
                dc.b    $04,$15,$2C,$01
                dc.b    $04,$15,$2C,$01
                dc.b    $04,$15,$2C,$00
                dc.b    $04,$15,$36,$01
                dc.b    $04,$15,$2C,$01
                dc.b    $04,$15,$2C,$00
                dc.b    $04,$15,$36,$01
                dc.b    $04,$15,$2C,$01
                dc.b    $04,$15,$2C,$01
                dc.b    $FF,$FF
; pattern 46
                dc.b    $04,$15,$2C,$01
                dc.b    $04,$15,$2C,$01
                dc.b    $04,$15,$2C,$00
                dc.b    $04,$15,$36,$01
                dc.b    $04,$15,$2C,$01
                dc.b    $04,$15,$2C,$00
                dc.b    $04,$15,$36,$01
                dc.b    $04,$15,$2C,$01
                dc.b    $04,$15,$2C,$01
                dc.b    $04,$15,$2C,$01
                dc.b    $04,$15,$2C,$01
                dc.b    $04,$15,$2C,$00
                dc.b    $04,$15,$36,$01
                dc.b    $04,$15,$2C,$01
                dc.b    $04,$15,$2C,$00
                dc.b    $04,$15,$2C,$01
                dc.b    $04,$15,$2C,$01
                dc.b    $04,$15,$2C,$00
                dc.b    $04,$15,$36,$01
                dc.b    $04,$15,$2C,$01
                dc.b    $04,$15,$2C,$00
                dc.b    $04,$15,$2C,$01
                dc.b    $04,$15,$2C,$01
                dc.b    $04,$15,$2C,$00
                dc.b    $FF,$FF
; pattern 47
                dc.b    $01,$02,$40,$01
                dc.b    $02,$02,$36,$01
                dc.b    $02,$02,$22,$00
                dc.b    $01,$04,$40,$01
                dc.b    $02,$04,$36,$01
                dc.b    $02,$04,$22,$00
                dc.b    $01,$04,$40,$01
                dc.b    $02,$04,$36,$01
                dc.b    $02,$04,$22,$00
                dc.b    $01,$04,$40,$01
                dc.b    $02,$04,$36,$01
                dc.b    $02,$04,$22,$00
                dc.b    $01,$04,$40,$01
                dc.b    $02,$04,$36,$01
                dc.b    $02,$04,$22,$00
                dc.b    $01,$04,$40,$01
                dc.b    $02,$04,$36,$01
                dc.b    $02,$04,$22,$00
                dc.b    $01,$04,$40,$01
                dc.b    $02,$04,$36,$01
                dc.b    $02,$04,$22,$00
                dc.b    $01,$04,$40,$01
                dc.b    $02,$04,$36,$01
                dc.b    $02,$04,$22,$00
                dc.b    $FF,$FF
; pattern 48
                dc.b    $01,$04,$40,$01
                dc.b    $02,$04,$36,$01
                dc.b    $02,$04,$22,$00
                dc.b    $01,$04,$40,$01
                dc.b    $02,$04,$36,$01
                dc.b    $02,$04,$22,$00
                dc.b    $01,$04,$40,$01
                dc.b    $02,$04,$36,$01
                dc.b    $02,$04,$22,$00
                dc.b    $01,$04,$40,$01
                dc.b    $02,$04,$36,$01
                dc.b    $02,$04,$22,$00
                dc.b    $01,$04,$40,$01
                dc.b    $02,$04,$36,$01
                dc.b    $02,$04,$22,$00
                dc.b    $01,$10,$40,$01
                dc.b    $02,$10,$36,$01
                dc.b    $02,$10,$22,$00
                dc.b    $01,$04,$40,$01
                dc.b    $02,$04,$36,$01
                dc.b    $02,$04,$22,$00
                dc.b    $01,$10,$40,$01
                dc.b    $02,$10,$36,$01
                dc.b    $02,$10,$22,$00
                dc.b    $FF,$FF
; pattern 49
                dc.b    $01,$12,$40,$01
                dc.b    $02,$12,$36,$01
                dc.b    $02,$12,$22,$00
                dc.b    $01,$12,$40,$01
                dc.b    $02,$12,$36,$01
                dc.b    $02,$12,$22,$00
                dc.b    $01,$0B,$40,$01
                dc.b    $02,$0B,$36,$01
                dc.b    $02,$0B,$36,$01
                dc.b    $02,$0B,$40,$01
                dc.b    $02,$0B,$36,$01
                dc.b    $02,$0B,$36,$01
                dc.b    $02,$0B,$40,$01
                dc.b    $02,$0B,$36,$01
                dc.b    $02,$0B,$22,$00
                dc.b    $01,$0C,$40,$01
                dc.b    $02,$0C,$36,$01
                dc.b    $02,$0C,$36,$01
                dc.b    $02,$0C,$40,$01
                dc.b    $02,$0C,$36,$01
                dc.b    $02,$0C,$22,$00
                dc.b    $01,$0D,$40,$01
                dc.b    $02,$0D,$36,$01
                dc.b    $02,$0D,$22,$00
                dc.b    $FF,$FF
; pattern 50
                dc.b    $01,$01,$40,$01
                dc.b    $02,$02,$36,$01
                dc.b    $02,$02,$22,$00
                dc.b    $01,$02,$40,$01
                dc.b    $02,$02,$36,$01
                dc.b    $02,$02,$22,$00
                dc.b    $01,$02,$40,$01
                dc.b    $02,$02,$36,$01
                dc.b    $02,$02,$22,$00
                dc.b    $01,$02,$40,$01
                dc.b    $02,$02,$36,$01
                dc.b    $02,$02,$22,$00
                dc.b    $01,$02,$40,$01
                dc.b    $02,$02,$36,$01
                dc.b    $02,$02,$22,$00
                dc.b    $01,$02,$40,$01
                dc.b    $02,$02,$36,$01
                dc.b    $02,$02,$22,$00
                dc.b    $01,$02,$40,$01
                dc.b    $02,$02,$36,$01
                dc.b    $02,$02,$22,$00
                dc.b    $01,$02,$40,$01
                dc.b    $02,$02,$36,$01
                dc.b    $02,$02,$22,$00
                dc.b    $FF,$FF
; pattern 51
                dc.b    $01,$02,$40,$01
                dc.b    $02,$02,$36,$01
                dc.b    $02,$02,$22,$00
                dc.b    $01,$02,$40,$01
                dc.b    $02,$02,$36,$01
                dc.b    $02,$02,$22,$00
                dc.b    $01,$06,$40,$01
                dc.b    $02,$06,$36,$01
                dc.b    $02,$06,$22,$00
                dc.b    $01,$06,$40,$01
                dc.b    $02,$06,$36,$01
                dc.b    $02,$06,$22,$00
                dc.b    $01,$04,$40,$01
                dc.b    $02,$04,$36,$01
                dc.b    $02,$04,$22,$00
                dc.b    $01,$04,$40,$01
                dc.b    $02,$04,$36,$01
                dc.b    $02,$04,$22,$00
                dc.b    $01,$02,$40,$01
                dc.b    $02,$02,$36,$01
                dc.b    $02,$02,$22,$00
                dc.b    $01,$02,$40,$01
                dc.b    $02,$02,$36,$01
                dc.b    $02,$02,$22,$00
                dc.b    $FF,$FF
; pattern 52
                dc.b    $01,$04,$40,$01
                dc.b    $02,$04,$36,$01
                dc.b    $02,$04,$22,$00
                dc.b    $01,$04,$40,$01
                dc.b    $02,$04,$36,$01
                dc.b    $02,$04,$22,$00
                dc.b    $01,$08,$40,$01
                dc.b    $02,$08,$36,$01
                dc.b    $02,$08,$22,$00
                dc.b    $01,$08,$40,$01
                dc.b    $02,$08,$36,$01
                dc.b    $02,$08,$22,$00
                dc.b    $01,$06,$40,$01
                dc.b    $02,$06,$36,$01
                dc.b    $02,$06,$22,$00
                dc.b    $01,$06,$40,$01
                dc.b    $02,$06,$36,$01
                dc.b    $02,$06,$22,$00
                dc.b    $01,$04,$40,$01
                dc.b    $02,$04,$36,$01
                dc.b    $02,$04,$22,$00
                dc.b    $01,$04,$40,$01
                dc.b    $02,$04,$36,$01
                dc.b    $02,$04,$36,$01
                dc.b    $FF,$FF
; pattern 53
                dc.b    $02,$04,$40,$01
                dc.b    $02,$04,$36,$01
                dc.b    $02,$04,$22,$00
                dc.b    $01,$06,$40,$01
                dc.b    $02,$06,$36,$01
                dc.b    $02,$06,$36,$01
                dc.b    $02,$06,$40,$01
                dc.b    $02,$06,$36,$01
                dc.b    $02,$06,$22,$00
                dc.b    $01,$04,$40,$01
                dc.b    $02,$04,$36,$01
                dc.b    $02,$04,$36,$01
                dc.b    $02,$04,$40,$01
                dc.b    $02,$04,$36,$01
                dc.b    $02,$04,$22,$00
                dc.b    $01,$04,$40,$01
                dc.b    $02,$04,$36,$01
                dc.b    $02,$04,$22,$00
                dc.b    $01,$06,$40,$01
                dc.b    $02,$06,$36,$01
                dc.b    $02,$06,$36,$01
                dc.b    $02,$06,$40,$01
                dc.b    $02,$06,$36,$01
                dc.b    $02,$06,$36,$00
                dc.b    $FF,$FF
; pattern 54
                dc.b    $01,$0D,$40,$01
                dc.b    $02,$0D,$36,$01
                dc.b    $02,$0D,$22,$00
                dc.b    $01,$0C,$40,$01
                dc.b    $02,$0C,$36,$01
                dc.b    $02,$0C,$22,$00
                dc.b    $01,$0B,$40,$01
                dc.b    $02,$0B,$36,$01
                dc.b    $02,$0B,$22,$00
                dc.b    $01,$09,$40,$01
                dc.b    $02,$09,$36,$01
                dc.b    $02,$09,$22,$00
                dc.b    $01,$0B,$40,$01
                dc.b    $02,$0B,$36,$01
                dc.b    $02,$0B,$22,$00
                dc.b    $01,$09,$40,$01
                dc.b    $02,$09,$36,$01
                dc.b    $02,$09,$36,$01
                dc.b    $02,$09,$40,$01
                dc.b    $02,$09,$36,$01
                dc.b    $02,$09,$36,$01
                dc.b    $02,$09,$40,$01
                dc.b    $02,$09,$36,$01
                dc.b    $02,$09,$22,$00
                dc.b    $FF,$FF
; pattern 55
                dc.b    $05,$12,$2C,$01
                dc.b    $05,$12,$22,$01
                dc.b    $05,$12,$18,$00
                dc.b    $08,$1E,$40,$01
                dc.b    $00,$1E,$36,$01
                dc.b    $00,$1E,$2C,$01
                dc.b    $00,$1E,$22,$01
                dc.b    $00,$1E,$18,$01
                dc.b    $00,$1E,$0E,$00
                dc.b    $05,$10,$2C,$01
                dc.b    $05,$10,$22,$01
                dc.b    $05,$10,$18,$01
                dc.b    $05,$10,$2C,$01
                dc.b    $05,$10,$22,$01
                dc.b    $05,$10,$18,$01
                dc.b    $08,$1C,$40,$01
                dc.b    $00,$1C,$36,$01
                dc.b    $00,$1C,$2C,$01
                dc.b    $00,$1C,$22,$01
                dc.b    $00,$1C,$18,$01
                dc.b    $00,$1C,$0E,$00
                dc.b    $05,$12,$2C,$01
                dc.b    $05,$12,$22,$01
                dc.b    $05,$12,$18,$00
                dc.b    $FF,$FF
; pattern 56
                dc.b    $08,$1E,$40,$01
                dc.b    $00,$1E,$36,$01
                dc.b    $00,$1E,$2C,$01
                dc.b    $00,$1E,$22,$01
                dc.b    $00,$1E,$18,$01
                dc.b    $00,$1E,$0E,$01
                dc.b    $00,$1E,$0A,$01
                dc.b    $00,$1E,$0A,$01
                dc.b    $00,$1E,$0A,$00
                dc.b    $05,$12,$2C,$01
                dc.b    $05,$12,$22,$01
                dc.b    $05,$12,$18,$00
                dc.b    $08,$19,$40,$01
                dc.b    $00,$19,$36,$01
                dc.b    $00,$19,$36,$00
                dc.b    $08,$1A,$40,$01
                dc.b    $00,$1A,$36,$01
                dc.b    $00,$1A,$36,$00
                dc.b    $08,$1C,$40,$01
                dc.b    $00,$1C,$36,$01
                dc.b    $00,$1C,$36,$00
                dc.b    $08,$1E,$40,$01
                dc.b    $00,$1E,$36,$01
                dc.b    $00,$1E,$36,$00
                dc.b    $FF,$FF
; pattern 57
                dc.b    $05,$10,$2C,$01
                dc.b    $05,$10,$22,$01
                dc.b    $05,$10,$18,$00
                dc.b    $08,$1C,$40,$01
                dc.b    $00,$1C,$36,$01
                dc.b    $00,$1C,$2C,$01
                dc.b    $00,$1C,$22,$01
                dc.b    $00,$1C,$18,$01
                dc.b    $00,$1C,$0E,$00
                dc.b    $05,$0F,$2C,$01
                dc.b    $05,$0F,$22,$01
                dc.b    $05,$0F,$18,$01
                dc.b    $05,$0F,$18,$01
                dc.b    $05,$0F,$0E,$01
                dc.b    $05,$0F,$04,$01
                dc.b    $08,$1B,$40,$01
                dc.b    $00,$1B,$36,$01
                dc.b    $00,$1B,$2C,$01
                dc.b    $00,$1B,$22,$01
                dc.b    $00,$1B,$18,$01
                dc.b    $00,$1B,$0E,$00
                dc.b    $05,$10,$2C,$01
                dc.b    $05,$10,$22,$01
                dc.b    $05,$10,$18,$00
                dc.b    $FF,$FF
; pattern 58
                dc.b    $08,$1C,$40,$01
                dc.b    $00,$1C,$36,$01
                dc.b    $00,$1C,$2C,$01
                dc.b    $00,$1C,$22,$01
                dc.b    $00,$1C,$18,$01
                dc.b    $00,$1C,$0E,$01
                dc.b    $00,$1C,$0A,$01
                dc.b    $00,$19,$0A,$01
                dc.b    $00,$1C,$0A,$00
                dc.b    $05,$10,$2C,$01
                dc.b    $05,$10,$22,$01
                dc.b    $05,$10,$18,$00
                dc.b    $08,$17,$40,$01
                dc.b    $00,$17,$36,$01
                dc.b    $00,$17,$2C,$00
                dc.b    $08,$19,$40,$01
                dc.b    $00,$19,$36,$01
                dc.b    $00,$19,$2C,$00
                dc.b    $08,$1B,$40,$01
                dc.b    $00,$1B,$36,$01
                dc.b    $00,$1B,$2C,$00
                dc.b    $08,$1C,$40,$01
                dc.b    $00,$1C,$36,$01
                dc.b    $00,$1C,$2C,$00
                dc.b    $FF,$FF
; pattern 59
                dc.b    $08,$1E,$40,$01
                dc.b    $00,$1E,$36,$01
                dc.b    $00,$1E,$2C,$01
                dc.b    $00,$1E,$22,$01
                dc.b    $00,$1E,$18,$01
                dc.b    $00,$1E,$0E,$00
                dc.b    $08,$17,$40,$01
                dc.b    $00,$17,$36,$01
                dc.b    $00,$17,$2C,$01
                dc.b    $00,$17,$22,$01
                dc.b    $00,$17,$18,$01
                dc.b    $00,$17,$0E,$00
                dc.b    $05,$16,$2C,$01
                dc.b    $05,$16,$22,$01
                dc.b    $05,$16,$18,$00
                dc.b    $08,$18,$40,$01
                dc.b    $00,$18,$36,$01
                dc.b    $00,$18,$2C,$01
                dc.b    $00,$18,$22,$01
                dc.b    $00,$18,$18,$01
                dc.b    $00,$18,$0E,$00
                dc.b    $08,$19,$40,$01
                dc.b    $00,$19,$36,$01
                dc.b    $00,$19,$2C,$00
                dc.b    $FF,$FF
; pattern 60
                dc.b    $07,$1A,$2C,$01
                dc.b    $07,$1E,$2C,$01
                dc.b    $07,$1A,$2C,$01
                dc.b    $07,$1E,$2C,$01
                dc.b    $07,$1A,$2C,$01
                dc.b    $07,$1E,$2C,$01
                dc.b    $07,$1A,$2C,$01
                dc.b    $07,$1E,$2C,$01
                dc.b    $07,$1A,$2C,$01
                dc.b    $07,$1E,$2C,$01
                dc.b    $07,$1A,$2C,$01
                dc.b    $07,$1E,$2C,$01
                dc.b    $07,$1A,$2C,$01
                dc.b    $07,$1E,$2C,$01
                dc.b    $07,$1A,$2C,$01
                dc.b    $07,$1E,$2C,$01
                dc.b    $07,$1A,$2C,$01
                dc.b    $07,$1E,$2C,$01
                dc.b    $07,$1A,$2C,$01
                dc.b    $07,$1E,$2C,$01
                dc.b    $07,$1A,$2C,$01
                dc.b    $07,$1E,$2C,$01
                dc.b    $07,$1A,$2C,$01
                dc.b    $07,$1E,$2C,$01
                dc.b    $FF,$FF
; pattern 61
                dc.b    $07,$1E,$2C,$01
                dc.b    $07,$1E,$2C,$01
                dc.b    $07,$1E,$18,$00
                dc.b    $05,$1E,$2C,$01
                dc.b    $05,$1E,$22,$01
                dc.b    $05,$1E,$18,$00
                dc.b    $07,$1F,$2C,$01
                dc.b    $07,$1F,$2C,$01
                dc.b    $07,$1F,$18,$00
                dc.b    $07,$20,$2C,$01
                dc.b    $07,$20,$2C,$01
                dc.b    $07,$20,$18,$00
                dc.b    $07,$21,$2C,$01
                dc.b    $07,$1A,$2C,$01
                dc.b    $07,$21,$2C,$01
                dc.b    $07,$1A,$2C,$01
                dc.b    $07,$21,$2C,$01
                dc.b    $07,$1A,$2C,$01
                dc.b    $07,$21,$2C,$01
                dc.b    $07,$1A,$2C,$01
                dc.b    $07,$21,$2C,$01
                dc.b    $07,$1A,$2C,$01
                dc.b    $07,$21,$2C,$01
                dc.b    $07,$1A,$2C,$01
                dc.b    $FF,$FF
; pattern 62
                dc.b    $07,$1C,$2C,$01
                dc.b    $07,$20,$2C,$01
                dc.b    $07,$1C,$2C,$01
                dc.b    $07,$20,$22,$01
                dc.b    $07,$1C,$22,$01
                dc.b    $07,$20,$22,$01
                dc.b    $07,$1C,$18,$01
                dc.b    $07,$20,$18,$01
                dc.b    $07,$1C,$18,$01
                dc.b    $07,$20,$0E,$01
                dc.b    $07,$1C,$0E,$01
                dc.b    $07,$20,$0E,$00
                dc.b    $07,$1C,$2C,$01
                dc.b    $07,$1C,$2C,$01
                dc.b    $07,$1C,$18,$00
                dc.b    $05,$1E,$2C,$01
                dc.b    $05,$1E,$22,$01
                dc.b    $05,$1E,$18,$00
                dc.b    $07,$1F,$2C,$01
                dc.b    $07,$1F,$2C,$01
                dc.b    $07,$1F,$18,$00
                dc.b    $07,$20,$2C,$01
                dc.b    $07,$20,$2C,$01
                dc.b    $07,$20,$18,$01
                dc.b    $FF,$FF
; pattern 63
                dc.b    $00,$00,$00,$00
                dc.b    $00,$20,$18,$01
                dc.b    $00,$20,$18,$01
                dc.b    $06,$1E,$40,$01
                dc.b    $06,$1E,$36,$01
                dc.b    $06,$1E,$2C,$01
                dc.b    $06,$1E,$22,$01
                dc.b    $06,$1E,$18,$01
                dc.b    $06,$1E,$0E,$00
                dc.b    $06,$1C,$40,$01
                dc.b    $06,$1C,$36,$01
                dc.b    $06,$1C,$2C,$01
                dc.b    $06,$1C,$22,$01
                dc.b    $06,$1C,$18,$01
                dc.b    $06,$1C,$0E,$00
                dc.b    $05,$1C,$2C,$01
                dc.b    $05,$1C,$2C,$01
                dc.b    $05,$1C,$18,$00
                dc.b    $06,$1E,$40,$01
                dc.b    $06,$1E,$36,$01
                dc.b    $06,$1E,$2C,$01
                dc.b    $06,$1E,$22,$01
                dc.b    $06,$1E,$18,$01
                dc.b    $06,$1E,$0E,$00
                dc.b    $FF,$FF
; pattern 64
                dc.b    $05,$21,$2C,$01
                dc.b    $05,$21,$22,$01
                dc.b    $05,$21,$18,$00
                dc.b    $05,$20,$2C,$01
                dc.b    $05,$20,$22,$01
                dc.b    $05,$20,$18,$00
                dc.b    $05,$1E,$2C,$01
                dc.b    $05,$1E,$22,$01
                dc.b    $05,$1E,$18,$00
                dc.b    $05,$1C,$2C,$01
                dc.b    $05,$1C,$22,$01
                dc.b    $05,$1C,$18,$00
                dc.b    $06,$1B,$40,$01
                dc.b    $06,$1B,$36,$01
                dc.b    $06,$1B,$18,$00
                dc.b    $06,$19,$40,$01
                dc.b    $06,$19,$36,$01
                dc.b    $06,$19,$18,$00
                dc.b    $05,$0E,$2C,$01
                dc.b    $05,$0E,$22,$01
                dc.b    $05,$0E,$18,$00
                dc.b    $05,$10,$2C,$01
                dc.b    $05,$10,$22,$01
                dc.b    $05,$10,$18,$00
                dc.b    $FF,$FF
; pattern 65
                dc.b    $07,$06,$36,$01
                dc.b    $07,$06,$2C,$01
                dc.b    $07,$06,$22,$00
                dc.b    $07,$09,$36,$01
                dc.b    $07,$09,$2C,$01
                dc.b    $07,$09,$22,$00
                dc.b    $07,$0B,$36,$01
                dc.b    $07,$0B,$2C,$01
                dc.b    $07,$0B,$22,$00
                dc.b    $07,$09,$36,$01
                dc.b    $07,$09,$2C,$01
                dc.b    $07,$09,$22,$00
                dc.b    $07,$0B,$36,$01
                dc.b    $07,$0B,$2C,$01
                dc.b    $07,$0B,$22,$00
                dc.b    $07,$0D,$36,$01
                dc.b    $07,$0D,$2C,$01
                dc.b    $07,$0D,$22,$00
                dc.b    $07,$0B,$36,$01
                dc.b    $07,$0B,$2C,$01
                dc.b    $07,$0B,$22,$00
                dc.b    $07,$0D,$36,$01
                dc.b    $07,$0D,$2C,$01
                dc.b    $07,$0D,$22,$00
                dc.b    $FF,$FF
; pattern 66
                dc.b    $07,$10,$36,$01
                dc.b    $07,$10,$2C,$01
                dc.b    $07,$10,$22,$00
                dc.b    $07,$0D,$36,$01
                dc.b    $07,$0D,$2C,$01
                dc.b    $07,$0D,$22,$00
                dc.b    $07,$10,$36,$01
                dc.b    $07,$10,$2C,$01
                dc.b    $07,$10,$22,$00
                dc.b    $07,$12,$36,$01
                dc.b    $07,$12,$2C,$01
                dc.b    $07,$12,$22,$00
                dc.b    $07,$10,$36,$01
                dc.b    $07,$10,$2C,$01
                dc.b    $07,$10,$22,$00
                dc.b    $07,$12,$36,$01
                dc.b    $07,$12,$2C,$01
                dc.b    $07,$12,$22,$00
                dc.b    $07,$15,$36,$01
                dc.b    $07,$15,$2C,$01
                dc.b    $07,$15,$22,$00
                dc.b    $07,$12,$36,$01
                dc.b    $07,$12,$2C,$01
                dc.b    $07,$12,$22,$00
                dc.b    $FF,$FF
; pattern 67
                dc.b    $07,$15,$36,$01
                dc.b    $07,$15,$2C,$01
                dc.b    $07,$15,$22,$00
                dc.b    $07,$17,$36,$01
                dc.b    $07,$17,$2C,$01
                dc.b    $07,$17,$22,$00
                dc.b    $07,$15,$36,$01
                dc.b    $07,$15,$2C,$01
                dc.b    $07,$15,$22,$00
                dc.b    $07,$17,$36,$01
                dc.b    $07,$17,$2C,$01
                dc.b    $07,$17,$22,$00
                dc.b    $07,$19,$36,$01
                dc.b    $07,$19,$2C,$01
                dc.b    $07,$19,$22,$00
                dc.b    $07,$17,$36,$01
                dc.b    $07,$17,$2C,$01
                dc.b    $07,$17,$22,$00
                dc.b    $07,$19,$36,$01
                dc.b    $07,$19,$2C,$01
                dc.b    $07,$19,$22,$00
                dc.b    $07,$1C,$36,$01
                dc.b    $07,$1C,$2C,$01
                dc.b    $07,$1C,$22,$00
                dc.b    $FF,$FF
; pattern 68
                dc.b    $07,$19,$36,$01
                dc.b    $07,$19,$2C,$01
                dc.b    $07,$19,$22,$00
                dc.b    $07,$1C,$36,$01
                dc.b    $07,$1C,$2C,$01
                dc.b    $07,$1C,$22,$00
                dc.b    $07,$1E,$36,$01
                dc.b    $07,$1E,$2C,$01
                dc.b    $07,$1E,$22,$00
                dc.b    $07,$1C,$36,$01
                dc.b    $07,$1C,$2C,$01
                dc.b    $07,$1C,$22,$00
                dc.b    $07,$1E,$36,$01
                dc.b    $07,$1E,$2C,$01
                dc.b    $07,$1E,$22,$00
                dc.b    $07,$21,$36,$01
                dc.b    $07,$21,$2C,$01
                dc.b    $07,$21,$22,$00
                dc.b    $07,$1C,$36,$01
                dc.b    $07,$1C,$2C,$01
                dc.b    $07,$1C,$22,$00
                dc.b    $07,$1E,$36,$01
                dc.b    $07,$1E,$2C,$01
                dc.b    $07,$1E,$22,$00
                dc.b    $FF,$FF
; pattern 69
                dc.b    $07,$21,$36,$01
                dc.b    $07,$21,$2C,$01
                dc.b    $07,$21,$22,$00
                dc.b    $07,$1E,$36,$01
                dc.b    $07,$1E,$2C,$01
                dc.b    $07,$1E,$22,$00
                dc.b    $07,$21,$36,$01
                dc.b    $07,$21,$2C,$01
                dc.b    $07,$21,$22,$00
                dc.b    $07,$23,$36,$01
                dc.b    $07,$23,$2C,$01
                dc.b    $07,$23,$22,$00
                dc.b    $07,$25,$36,$01
                dc.b    $07,$25,$2C,$01
                dc.b    $07,$25,$2C,$01
                dc.b    $07,$25,$2C,$01
                dc.b    $07,$25,$2C,$01
                dc.b    $07,$25,$2C,$01
                dc.b    $07,$25,$2C,$01
                dc.b    $07,$25,$2C,$01
                dc.b    $07,$25,$2C,$01
                dc.b    $07,$25,$2C,$01
                dc.b    $07,$25,$2C,$01
                dc.b    $07,$25,$2C,$01
                dc.b    $FF,$FF
; pattern 70
                dc.b    $07,$81,$2C,$01
                dc.b    $07,$81,$2C,$81
                dc.b    $07,$81,$2C,$81
                dc.b    $07,$81,$2C,$01
                dc.b    $07,$81,$2C,$01
                dc.b    $07,$81,$2C,$81
                dc.b    $07,$81,$2C,$81
                dc.b    $07,$81,$2C,$01
                dc.b    $07,$81,$2C,$01
                dc.b    $07,$81,$2C,$81
                dc.b    $07,$81,$2C,$81
                dc.b    $07,$81,$2C,$01
                dc.b    $07,$81,$2C,$01
                dc.b    $07,$81,$2C,$81
                dc.b    $07,$81,$2C,$81
                dc.b    $07,$81,$2C,$01
                dc.b    $07,$81,$2C,$01
                dc.b    $07,$81,$2C,$81
                dc.b    $07,$81,$2C,$81
                dc.b    $07,$81,$2C,$01
                dc.b    $07,$81,$2C,$01
                dc.b    $07,$81,$2C,$81
                dc.b    $07,$81,$2C,$81
                dc.b    $07,$81,$2C,$01
                dc.b    $FF,$FF
; pattern 71
                dc.b    $07,$00,$2C,$01
                dc.b    $07,$81,$2C,$81
                dc.b    $07,$81,$2C,$81
                dc.b    $07,$81,$2C,$01
                dc.b    $07,$81,$2C,$01
                dc.b    $07,$81,$2C,$81
                dc.b    $07,$81,$2C,$81
                dc.b    $07,$81,$2C,$01
                dc.b    $07,$81,$2C,$01
                dc.b    $07,$81,$28,$81
                dc.b    $07,$81,$24,$81
                dc.b    $07,$81,$20,$01
                dc.b    $07,$81,$1C,$01
                dc.b    $07,$81,$18,$81
                dc.b    $07,$81,$14,$81
                dc.b    $07,$81,$10,$01
                dc.b    $07,$81,$0C,$01
                dc.b    $07,$81,$08,$81
                dc.b    $07,$81,$06,$81
                dc.b    $07,$81,$05,$01
                dc.b    $07,$81,$04,$01
                dc.b    $07,$81,$03,$81
                dc.b    $07,$81,$02,$81
                dc.b    $07,$81,$01,$00
                dc.b    $FF,$FF
; pattern 72
                dc.b    $01,$06,$36,$01
                dc.b    $01,$06,$2C,$01
                dc.b    $01,$06,$22,$00
                dc.b    $01,$09,$36,$01
                dc.b    $01,$09,$2C,$01
                dc.b    $01,$09,$22,$00
                dc.b    $01,$0B,$36,$01
                dc.b    $01,$0B,$2C,$01
                dc.b    $01,$0B,$22,$00
                dc.b    $01,$09,$36,$01
                dc.b    $01,$09,$2C,$01
                dc.b    $01,$09,$22,$00
                dc.b    $01,$0B,$36,$01
                dc.b    $01,$0B,$2C,$01
                dc.b    $01,$0B,$22,$00
                dc.b    $01,$0D,$36,$01
                dc.b    $01,$0D,$2C,$01
                dc.b    $01,$0D,$22,$00
                dc.b    $01,$0B,$36,$01
                dc.b    $01,$0B,$2C,$01
                dc.b    $01,$0B,$22,$00
                dc.b    $01,$0D,$36,$01
                dc.b    $01,$0D,$2C,$01
                dc.b    $01,$0D,$22,$00
                dc.b    $FF,$FF
; pattern 73
                dc.b    $01,$10,$36,$01
                dc.b    $02,$10,$2C,$01
                dc.b    $02,$10,$22,$00
                dc.b    $01,$0D,$36,$01
                dc.b    $02,$0D,$2C,$01
                dc.b    $02,$0D,$22,$00
                dc.b    $01,$10,$36,$01
                dc.b    $02,$10,$2C,$01
                dc.b    $02,$10,$22,$00
                dc.b    $01,$12,$36,$01
                dc.b    $02,$12,$2C,$01
                dc.b    $02,$12,$22,$00
                dc.b    $01,$10,$36,$01
                dc.b    $02,$10,$2C,$01
                dc.b    $02,$10,$22,$00
                dc.b    $01,$12,$36,$01
                dc.b    $02,$12,$2C,$01
                dc.b    $02,$12,$22,$00
                dc.b    $01,$15,$36,$01
                dc.b    $02,$15,$2C,$01
                dc.b    $02,$15,$22,$00
                dc.b    $01,$12,$36,$01
                dc.b    $02,$12,$2C,$01
                dc.b    $02,$12,$22,$00
                dc.b    $FF,$FF
; pattern 74
                dc.b    $01,$15,$36,$01
                dc.b    $02,$15,$2C,$01
                dc.b    $02,$15,$22,$00
                dc.b    $01,$17,$36,$01
                dc.b    $02,$17,$2C,$01
                dc.b    $02,$17,$22,$00
                dc.b    $01,$15,$36,$01
                dc.b    $02,$15,$2C,$01
                dc.b    $02,$15,$22,$00
                dc.b    $01,$17,$36,$01
                dc.b    $02,$17,$2C,$01
                dc.b    $02,$17,$22,$00
                dc.b    $01,$19,$36,$01
                dc.b    $02,$19,$2C,$01
                dc.b    $02,$19,$22,$00
                dc.b    $01,$17,$36,$01
                dc.b    $02,$17,$2C,$01
                dc.b    $02,$17,$22,$00
                dc.b    $01,$19,$36,$01
                dc.b    $02,$19,$2C,$01
                dc.b    $02,$19,$22,$00
                dc.b    $01,$1C,$36,$01
                dc.b    $02,$1C,$2C,$01
                dc.b    $02,$1C,$22,$00
                dc.b    $FF,$FF
; pattern 75
                dc.b    $01,$19,$36,$01
                dc.b    $02,$19,$2C,$01
                dc.b    $02,$19,$22,$00
                dc.b    $01,$1C,$36,$01
                dc.b    $02,$1C,$2C,$01
                dc.b    $02,$1C,$22,$00
                dc.b    $01,$1E,$36,$01
                dc.b    $02,$1E,$2C,$01
                dc.b    $02,$1E,$22,$00
                dc.b    $01,$1C,$36,$01
                dc.b    $02,$1C,$2C,$01
                dc.b    $02,$1C,$22,$00
                dc.b    $01,$1E,$36,$01
                dc.b    $02,$1E,$2C,$01
                dc.b    $02,$1E,$22,$00
                dc.b    $01,$21,$36,$01
                dc.b    $02,$21,$2C,$01
                dc.b    $02,$21,$22,$00
                dc.b    $01,$1C,$36,$01
                dc.b    $02,$1C,$2C,$01
                dc.b    $02,$1C,$22,$00
                dc.b    $01,$1E,$36,$01
                dc.b    $02,$1E,$2C,$01
                dc.b    $02,$1E,$22,$00
                dc.b    $FF,$FF
; pattern 76
                dc.b    $01,$21,$36,$01
                dc.b    $02,$21,$2C,$01
                dc.b    $02,$21,$22,$00
                dc.b    $01,$1E,$36,$01
                dc.b    $02,$1E,$2C,$01
                dc.b    $02,$1E,$22,$00
                dc.b    $01,$21,$36,$01
                dc.b    $02,$21,$2C,$01
                dc.b    $02,$21,$22,$00
                dc.b    $01,$23,$36,$01
                dc.b    $02,$23,$2C,$01
                dc.b    $02,$23,$22,$00
                dc.b    $01,$25,$36,$01
                dc.b    $02,$25,$2C,$01
                dc.b    $02,$25,$2C,$01
                dc.b    $02,$25,$2C,$01
                dc.b    $02,$25,$2C,$01
                dc.b    $02,$25,$2C,$01
                dc.b    $02,$25,$2C,$01
                dc.b    $02,$25,$2C,$01
                dc.b    $02,$25,$2C,$01
                dc.b    $02,$25,$2C,$01
                dc.b    $02,$25,$2C,$01
                dc.b    $02,$25,$2C,$01
                dc.b    $FF,$FF
; pattern 77
                dc.b    $02,$25,$2C,$01
                dc.b    $02,$25,$2C,$01
                dc.b    $02,$25,$2C,$01
                dc.b    $02,$25,$2C,$01
                dc.b    $02,$25,$2C,$01
                dc.b    $02,$25,$2C,$01
                dc.b    $02,$25,$2C,$01
                dc.b    $02,$25,$2C,$01
                dc.b    $02,$25,$2C,$01
                dc.b    $02,$25,$2C,$01
                dc.b    $02,$25,$2C,$01
                dc.b    $02,$25,$2C,$01
                dc.b    $02,$25,$2C,$01
                dc.b    $02,$25,$2C,$01
                dc.b    $02,$25,$2C,$01
                dc.b    $02,$25,$2C,$01
                dc.b    $02,$25,$2C,$01
                dc.b    $02,$25,$2C,$01
                dc.b    $02,$25,$2C,$01
                dc.b    $02,$25,$2C,$01
                dc.b    $02,$25,$2C,$01
                dc.b    $02,$25,$2C,$01
                dc.b    $02,$25,$2C,$01
                dc.b    $02,$25,$2C,$01
                dc.b    $FF,$FF
; pattern 78
                dc.b    $02,$25,$2A,$01
                dc.b    $02,$25,$28,$01
                dc.b    $02,$25,$26,$01
                dc.b    $02,$25,$24,$01
                dc.b    $02,$25,$22,$01
                dc.b    $02,$25,$15,$01
                dc.b    $02,$25,$1E,$01
                dc.b    $02,$25,$1C,$01
                dc.b    $02,$25,$1A,$01
                dc.b    $02,$25,$18,$01
                dc.b    $02,$25,$16,$01
                dc.b    $02,$25,$14,$01
                dc.b    $02,$25,$12,$01
                dc.b    $02,$25,$10,$01
                dc.b    $02,$25,$0E,$01
                dc.b    $02,$25,$0C,$01
                dc.b    $02,$25,$0A,$01
                dc.b    $02,$25,$08,$01
                dc.b    $02,$25,$06,$01
                dc.b    $02,$25,$05,$01
                dc.b    $02,$25,$04,$01
                dc.b    $02,$25,$03,$01
                dc.b    $02,$25,$02,$01
                dc.b    $02,$25,$01,$00
                dc.b    $FF,$FF
; pattern 79
                dc.b    $01,$00,$40,$01
                dc.b    $02,$00,$36,$01
                dc.b    $02,$00,$2C,$01
                dc.b    $01,$00,$2C,$01
                dc.b    $02,$00,$22,$01
                dc.b    $02,$00,$18,$00
                dc.b    $01,$00,$40,$01
                dc.b    $02,$00,$36,$01
                dc.b    $02,$00,$2C,$01
                dc.b    $01,$00,$2C,$01
                dc.b    $02,$00,$22,$01
                dc.b    $02,$00,$18,$00
                dc.b    $01,$00,$40,$01
                dc.b    $02,$00,$36,$01
                dc.b    $02,$00,$2C,$01
                dc.b    $01,$00,$2C,$01
                dc.b    $02,$00,$22,$01
                dc.b    $02,$00,$18,$00
                dc.b    $01,$00,$40,$01
                dc.b    $02,$00,$36,$01
                dc.b    $02,$00,$2C,$01
                dc.b    $01,$00,$2C,$01
                dc.b    $02,$00,$22,$01
                dc.b    $02,$00,$18,$00
                dc.b    $FF,$FF
; pattern 80
                dc.b    $01,$00,$40,$01
                dc.b    $02,$00,$36,$01
                dc.b    $02,$00,$2C,$00
                dc.b    $01,$00,$40,$01
                dc.b    $02,$00,$36,$01
                dc.b    $02,$00,$2C,$00
                dc.b    $01,$00,$40,$01
                dc.b    $02,$00,$36,$01
                dc.b    $02,$00,$2C,$00
                dc.b    $01,$00,$40,$01
                dc.b    $02,$00,$36,$01
                dc.b    $02,$00,$2C,$00
                dc.b    $01,$01,$40,$01
                dc.b    $02,$01,$36,$01
                dc.b    $02,$01,$2C,$00
                dc.b    $01,$01,$40,$01
                dc.b    $02,$01,$36,$01
                dc.b    $02,$01,$2C,$00
                dc.b    $01,$01,$40,$01
                dc.b    $02,$01,$36,$01
                dc.b    $02,$01,$2C,$00
                dc.b    $01,$01,$40,$01
                dc.b    $02,$01,$36,$01
                dc.b    $02,$01,$2C,$00
                dc.b    $FF,$FF
; pattern 81
                dc.b    $07,$12,$40,$01
                dc.b    $07,$12,$36,$01
                dc.b    $07,$12,$2C,$01
                dc.b    $07,$12,$2C,$01
                dc.b    $07,$12,$2C,$01
                dc.b    $07,$12,$2C,$01
                dc.b    $07,$12,$2C,$01
                dc.b    $07,$12,$22,$01
                dc.b    $07,$12,$18,$00
                dc.b    $07,$11,$40,$01
                dc.b    $07,$11,$36,$01
                dc.b    $07,$11,$2C,$01
                dc.b    $07,$11,$2C,$01
                dc.b    $07,$11,$2C,$01
                dc.b    $07,$11,$2C,$01
                dc.b    $07,$11,$2C,$01
                dc.b    $07,$11,$22,$01
                dc.b    $07,$11,$18,$00
                dc.b    $07,$12,$40,$01
                dc.b    $07,$12,$36,$01
                dc.b    $07,$12,$2C,$01
                dc.b    $07,$12,$2C,$01
                dc.b    $07,$12,$22,$01
                dc.b    $07,$12,$18,$00
                dc.b    $FF,$FF
; pattern 82
                dc.b    $07,$15,$40,$01
                dc.b    $07,$15,$36,$01
                dc.b    $07,$15,$2C,$01
                dc.b    $07,$15,$2C,$01
                dc.b    $07,$15,$2C,$01
                dc.b    $07,$15,$2C,$01
                dc.b    $07,$15,$2C,$01
                dc.b    $07,$15,$22,$01
                dc.b    $07,$15,$18,$00
                dc.b    $07,$14,$40,$01
                dc.b    $07,$14,$36,$01
                dc.b    $07,$14,$2C,$01
                dc.b    $07,$14,$2C,$01
                dc.b    $07,$14,$2C,$01
                dc.b    $07,$14,$2C,$01
                dc.b    $07,$14,$2C,$01
                dc.b    $07,$14,$22,$01
                dc.b    $07,$14,$18,$00
                dc.b    $07,$11,$40,$01
                dc.b    $07,$11,$36,$01
                dc.b    $07,$11,$2C,$01
                dc.b    $07,$11,$2C,$01
                dc.b    $07,$11,$22,$01
                dc.b    $07,$11,$18,$00
                dc.b    $FF,$FF
; pattern 83
                dc.b    $07,$0B,$40,$01
                dc.b    $07,$0B,$36,$01
                dc.b    $07,$0B,$2C,$01
                dc.b    $07,$0B,$2C,$01
                dc.b    $07,$0B,$2C,$01
                dc.b    $07,$0B,$2C,$01
                dc.b    $07,$0B,$2C,$01
                dc.b    $07,$0B,$22,$01
                dc.b    $07,$0B,$18,$00
                dc.b    $07,$0C,$40,$01
                dc.b    $07,$0C,$36,$01
                dc.b    $07,$0C,$2C,$01
                dc.b    $07,$0C,$2C,$01
                dc.b    $07,$0C,$2C,$01
                dc.b    $07,$0C,$2C,$01
                dc.b    $07,$0C,$2C,$01
                dc.b    $07,$0C,$22,$01
                dc.b    $07,$0C,$18,$00
                dc.b    $07,$0D,$40,$01
                dc.b    $07,$0D,$36,$01
                dc.b    $07,$0D,$2C,$01
                dc.b    $07,$0D,$2C,$01
                dc.b    $07,$0D,$22,$01
                dc.b    $07,$0D,$18,$00
                dc.b    $FF,$FF
; pattern 84
                dc.b    $07,$12,$40,$01
                dc.b    $07,$12,$36,$01
                dc.b    $07,$12,$2C,$01
                dc.b    $07,$12,$2C,$01
                dc.b    $07,$12,$2C,$01
                dc.b    $07,$12,$2C,$01
                dc.b    $07,$12,$2C,$01
                dc.b    $07,$12,$22,$01
                dc.b    $07,$12,$18,$00
                dc.b    $07,$11,$40,$01
                dc.b    $07,$11,$36,$01
                dc.b    $07,$11,$2C,$01
                dc.b    $07,$11,$2C,$01
                dc.b    $07,$11,$2C,$01
                dc.b    $07,$11,$2C,$01
                dc.b    $07,$11,$2C,$01
                dc.b    $07,$11,$22,$01
                dc.b    $07,$11,$18,$00
                dc.b    $07,$10,$40,$01
                dc.b    $07,$10,$36,$01
                dc.b    $07,$10,$2C,$01
                dc.b    $07,$10,$2C,$01
                dc.b    $07,$10,$22,$01
                dc.b    $07,$10,$18,$00
                dc.b    $FF,$FF
; pattern 85
                dc.b    $01,$01,$40,$01
                dc.b    $02,$01,$36,$01
                dc.b    $02,$01,$22,$00
                dc.b    $01,$02,$40,$01
                dc.b    $02,$02,$36,$01
                dc.b    $02,$02,$22,$00
                dc.b    $01,$02,$40,$01
                dc.b    $02,$02,$36,$01
                dc.b    $02,$02,$22,$00
                dc.b    $01,$02,$40,$01
                dc.b    $02,$02,$36,$01
                dc.b    $02,$02,$22,$00
                dc.b    $01,$02,$40,$01
                dc.b    $02,$02,$36,$01
                dc.b    $02,$02,$22,$00
                dc.b    $01,$02,$40,$01
                dc.b    $02,$02,$36,$01
                dc.b    $02,$02,$22,$00
                dc.b    $01,$02,$40,$01
                dc.b    $02,$02,$36,$01
                dc.b    $02,$02,$22,$00
                dc.b    $01,$02,$40,$01
                dc.b    $02,$02,$36,$01
                dc.b    $02,$02,$22,$00
                dc.b    $FF,$FF
; pattern 86
                dc.b    $05,$0E,$2C,$01
                dc.b    $05,$0E,$22,$01
                dc.b    $05,$0E,$18,$00
                dc.b    $08,$1A,$40,$01
                dc.b    $00,$1A,$36,$01
                dc.b    $00,$1A,$2C,$01
                dc.b    $00,$1A,$22,$01
                dc.b    $00,$1A,$18,$01
                dc.b    $00,$1A,$0E,$01
                dc.b    $00,$1A,$0E,$01
                dc.b    $00,$1A,$0E,$01
                dc.b    $00,$1A,$0E,$00
                dc.b    $05,$0D,$18,$01
                dc.b    $05,$0D,$0E,$01
                dc.b    $05,$0D,$04,$01
                dc.b    $08,$19,$40,$01
                dc.b    $00,$19,$36,$01
                dc.b    $00,$19,$2C,$01
                dc.b    $00,$19,$22,$01
                dc.b    $00,$19,$18,$01
                dc.b    $00,$19,$0E,$00
                dc.b    $05,$0D,$2C,$01
                dc.b    $05,$0D,$22,$01
                dc.b    $05,$0D,$18,$00
                dc.b    $FF,$FF
; pattern 87
                dc.b    $08,$1A,$40,$01
                dc.b    $00,$1A,$36,$01
                dc.b    $00,$1A,$2C,$01
                dc.b    $00,$1A,$22,$01
                dc.b    $00,$1A,$18,$01
                dc.b    $00,$1A,$0E,$01
                dc.b    $00,$1A,$0A,$01
                dc.b    $00,$1A,$0A,$01
                dc.b    $00,$1A,$0A,$00
                dc.b    $05,$0D,$2C,$01
                dc.b    $05,$0D,$22,$01
                dc.b    $05,$0D,$18,$00
                dc.b    $08,$15,$40,$01
                dc.b    $00,$15,$36,$01
                dc.b    $00,$15,$2C,$00
                dc.b    $08,$17,$40,$01
                dc.b    $00,$17,$36,$01
                dc.b    $00,$17,$2C,$00
                dc.b    $08,$19,$40,$01
                dc.b    $00,$19,$36,$01
                dc.b    $00,$19,$2C,$00
                dc.b    $08,$1A,$40,$01
                dc.b    $00,$1A,$36,$01
                dc.b    $00,$1A,$2C,$00
                dc.b    $FF,$FF
; pattern 88
                dc.b    $01,$01,$40,$01
                dc.b    $02,$01,$36,$01
                dc.b    $02,$01,$2C,$00
                dc.b    $01,$01,$40,$01
                dc.b    $02,$01,$36,$01
                dc.b    $02,$01,$2C,$01
                dc.b    $02,$01,$22,$01
                dc.b    $02,$01,$18,$01
                dc.b    $02,$01,$0E,$00
                dc.b    $01,$01,$40,$01
                dc.b    $02,$01,$36,$01
                dc.b    $02,$01,$2C,$00
                dc.b    $01,$01,$40,$01
                dc.b    $02,$01,$36,$01
                dc.b    $02,$01,$2C,$01
                dc.b    $02,$01,$22,$01
                dc.b    $02,$01,$18,$01
                dc.b    $02,$01,$0E,$00
                dc.b    $01,$01,$40,$01
                dc.b    $02,$01,$36,$01
                dc.b    $02,$01,$2C,$00
                dc.b    $01,$01,$40,$01
                dc.b    $02,$01,$36,$01
                dc.b    $02,$01,$2C,$01
                dc.b    $FF,$FF
; pattern 89
                dc.b    $02,$01,$22,$01
                dc.b    $02,$01,$18,$01
                dc.b    $02,$01,$0E,$00
                dc.b    $01,$01,$40,$01
                dc.b    $02,$01,$36,$01
                dc.b    $02,$01,$2C,$00
                dc.b    $01,$01,$40,$01
                dc.b    $02,$01,$36,$01
                dc.b    $02,$01,$2C,$01
                dc.b    $02,$01,$22,$01
                dc.b    $02,$01,$18,$01
                dc.b    $02,$01,$0E,$00
                dc.b    $01,$01,$40,$01
                dc.b    $02,$01,$36,$01
                dc.b    $02,$01,$2C,$00
                dc.b    $01,$01,$40,$01
                dc.b    $02,$01,$36,$01
                dc.b    $02,$01,$2C,$01
                dc.b    $02,$01,$22,$01
                dc.b    $02,$01,$18,$01
                dc.b    $02,$01,$0E,$00
                dc.b    $01,$01,$40,$01
                dc.b    $02,$01,$36,$01
                dc.b    $02,$01,$2C,$00
                dc.b    $FF,$FF
; pattern 90
                dc.b    $01,$0E,$40,$01
                dc.b    $02,$0E,$36,$01
                dc.b    $02,$0E,$2C,$00
                dc.b    $01,$0E,$40,$01
                dc.b    $02,$0E,$36,$01
                dc.b    $02,$0E,$2C,$00
                dc.b    $01,$0E,$40,$01
                dc.b    $02,$0E,$36,$01
                dc.b    $02,$0E,$2C,$00
                dc.b    $01,$0D,$40,$01
                dc.b    $02,$0D,$36,$01
                dc.b    $02,$0D,$2C,$00
                dc.b    $01,$0D,$40,$01
                dc.b    $02,$0D,$36,$01
                dc.b    $02,$0D,$2C,$00
                dc.b    $01,$0D,$40,$01
                dc.b    $02,$0D,$36,$01
                dc.b    $02,$0D,$2C,$00
                dc.b    $01,$0B,$40,$01
                dc.b    $02,$0B,$36,$01
                dc.b    $02,$0B,$2C,$00
                dc.b    $01,$0B,$40,$01
                dc.b    $02,$0B,$36,$01
                dc.b    $02,$0B,$2C,$00
                dc.b    $FF,$FF
; pattern 91
                dc.b    $01,$0B,$40,$01
                dc.b    $02,$0B,$36,$01
                dc.b    $02,$0B,$2C,$00
                dc.b    $01,$09,$40,$01
                dc.b    $02,$09,$36,$01
                dc.b    $02,$09,$2C,$00
                dc.b    $01,$09,$40,$01
                dc.b    $02,$09,$36,$01
                dc.b    $02,$09,$2C,$00
                dc.b    $01,$09,$40,$01
                dc.b    $02,$09,$36,$01
                dc.b    $02,$09,$2C,$00
                dc.b    $01,$08,$40,$01
                dc.b    $02,$08,$36,$01
                dc.b    $02,$08,$2C,$00
                dc.b    $01,$08,$40,$01
                dc.b    $02,$08,$36,$01
                dc.b    $02,$08,$2C,$00
                dc.b    $01,$09,$40,$01
                dc.b    $02,$09,$36,$01
                dc.b    $02,$09,$2C,$00
                dc.b    $01,$09,$40,$01
                dc.b    $02,$09,$36,$01
                dc.b    $02,$09,$2C,$00
                dc.b    $FF,$FF
; pattern 92
                dc.b    $01,$0B,$40,$01
                dc.b    $02,$0B,$36,$01
                dc.b    $02,$0B,$2C,$00
                dc.b    $01,$0B,$40,$01
                dc.b    $02,$0B,$36,$01
                dc.b    $02,$0B,$2C,$00
                dc.b    $01,$23,$40,$01
                dc.b    $02,$23,$36,$01
                dc.b    $02,$23,$2C,$00
                dc.b    $01,$0B,$40,$01
                dc.b    $02,$0B,$36,$01
                dc.b    $02,$0B,$2C,$00
                dc.b    $01,$0B,$40,$01
                dc.b    $02,$0B,$36,$01
                dc.b    $02,$0B,$2C,$00
                dc.b    $01,$23,$40,$01
                dc.b    $02,$23,$36,$01
                dc.b    $02,$23,$2C,$00
                dc.b    $01,$0B,$40,$01
                dc.b    $02,$0B,$36,$01
                dc.b    $02,$0B,$2C,$00
                dc.b    $01,$0B,$40,$01
                dc.b    $02,$0B,$36,$01
                dc.b    $02,$0B,$2C,$00
                dc.b    $FF,$FF
; pattern 93
                dc.b    $01,$23,$40,$01
                dc.b    $02,$23,$36,$01
                dc.b    $02,$23,$2C,$00
                dc.b    $01,$0B,$40,$01
                dc.b    $02,$0B,$36,$01
                dc.b    $02,$0B,$2C,$00
                dc.b    $01,$0B,$40,$01
                dc.b    $02,$0B,$36,$01
                dc.b    $02,$0B,$2C,$00
                dc.b    $01,$23,$40,$01
                dc.b    $02,$23,$36,$01
                dc.b    $02,$23,$2C,$00
                dc.b    $01,$17,$40,$01
                dc.b    $02,$17,$36,$01
                dc.b    $02,$17,$2C,$00
                dc.b    $01,$17,$40,$01
                dc.b    $02,$17,$36,$01
                dc.b    $02,$17,$2C,$00
                dc.b    $01,$17,$40,$01
                dc.b    $02,$17,$36,$01
                dc.b    $02,$17,$2C,$00
                dc.b    $01,$17,$40,$01
                dc.b    $02,$17,$36,$01
                dc.b    $02,$17,$2C,$00
                dc.b    $FF,$FF
; pattern 94
                dc.b    $02,$01,$22,$01
                dc.b    $02,$01,$18,$01
                dc.b    $02,$01,$0E,$00
                dc.b    $01,$01,$40,$01
                dc.b    $02,$01,$36,$01
                dc.b    $02,$01,$2C,$00
                dc.b    $01,$01,$40,$01
                dc.b    $02,$01,$36,$01
                dc.b    $02,$01,$2C,$01
                dc.b    $02,$01,$22,$01
                dc.b    $02,$01,$18,$01
                dc.b    $02,$01,$0E,$00
                dc.b    $01,$01,$40,$01
                dc.b    $02,$01,$36,$01
                dc.b    $02,$01,$2C,$01
                dc.b    $02,$01,$22,$01
                dc.b    $02,$01,$22,$01
                dc.b    $02,$01,$18,$01
                dc.b    $02,$01,$18,$01
                dc.b    $02,$01,$18,$01
                dc.b    $02,$01,$0E,$01
                dc.b    $02,$01,$0E,$01
                dc.b    $02,$01,$04,$01
                dc.b    $02,$01,$04,$00
                dc.b    $FF,$FF
; pattern 95
                dc.b    $07,$0D,$36,$01
                dc.b    $07,$08,$2C,$01
                dc.b    $07,$0D,$22,$01
                dc.b    $07,$08,$18,$01
                dc.b    $07,$0D,$18,$01
                dc.b    $07,$08,$0E,$01
                dc.b    $07,$0D,$0E,$01
                dc.b    $07,$08,$04,$01
                dc.b    $07,$0D,$04,$00
                dc.b    $07,$0F,$36,$01
                dc.b    $07,$0D,$2C,$01
                dc.b    $07,$0F,$22,$01
                dc.b    $07,$0D,$18,$01
                dc.b    $07,$0F,$18,$01
                dc.b    $07,$0D,$0E,$01
                dc.b    $07,$0F,$0E,$01
                dc.b    $07,$0D,$04,$01
                dc.b    $07,$0F,$04,$00
                dc.b    $07,$14,$36,$01
                dc.b    $07,$11,$2C,$01
                dc.b    $07,$14,$22,$01
                dc.b    $07,$11,$18,$01
                dc.b    $07,$14,$18,$01
                dc.b    $07,$11,$0E,$01
                dc.b    $FF,$FF
; pattern 96
                dc.b    $07,$14,$0E,$01
                dc.b    $07,$11,$04,$01
                dc.b    $07,$14,$04,$00
                dc.b    $07,$17,$36,$01
                dc.b    $07,$11,$2C,$01
                dc.b    $07,$17,$22,$01
                dc.b    $07,$11,$18,$01
                dc.b    $07,$17,$18,$01
                dc.b    $07,$11,$0E,$01
                dc.b    $07,$17,$0E,$01
                dc.b    $07,$11,$04,$01
                dc.b    $07,$17,$04,$00
                dc.b    $07,$19,$36,$01
                dc.b    $07,$11,$2C,$01
                dc.b    $07,$19,$22,$01
                dc.b    $07,$11,$18,$01
                dc.b    $07,$19,$18,$01
                dc.b    $07,$11,$0E,$01
                dc.b    $07,$19,$0E,$01
                dc.b    $07,$11,$0E,$01
                dc.b    $07,$19,$0E,$01
                dc.b    $07,$11,$0E,$01
                dc.b    $07,$19,$04,$01
                dc.b    $07,$11,$04,$00
                dc.b    $FF,$FF
; pattern 97
                dc.b    $06,$1A,$40,$01
                dc.b    $06,$15,$36,$01
                dc.b    $06,$1A,$2C,$00
                dc.b    $06,$1A,$40,$01
                dc.b    $06,$15,$36,$01
                dc.b    $06,$1A,$2C,$01
                dc.b    $06,$15,$22,$01
                dc.b    $06,$1A,$18,$01
                dc.b    $06,$15,$0E,$00
                dc.b    $06,$19,$40,$01
                dc.b    $06,$14,$36,$01
                dc.b    $06,$19,$2C,$00
                dc.b    $06,$19,$40,$01
                dc.b    $06,$14,$36,$01
                dc.b    $06,$19,$2C,$01
                dc.b    $06,$14,$22,$01
                dc.b    $06,$19,$18,$01
                dc.b    $06,$14,$0E,$00
                dc.b    $06,$17,$40,$01
                dc.b    $06,$12,$36,$01
                dc.b    $06,$17,$2C,$00
                dc.b    $06,$17,$40,$01
                dc.b    $06,$12,$36,$01
                dc.b    $06,$17,$2C,$01
                dc.b    $FF,$FF
; pattern 98
                dc.b    $06,$12,$22,$01
                dc.b    $06,$17,$18,$01
                dc.b    $06,$12,$0E,$00
                dc.b    $06,$15,$40,$01
                dc.b    $06,$10,$36,$01
                dc.b    $06,$15,$2C,$00
                dc.b    $06,$15,$40,$01
                dc.b    $06,$10,$36,$01
                dc.b    $06,$15,$2C,$01
                dc.b    $06,$10,$22,$01
                dc.b    $06,$15,$18,$01
                dc.b    $06,$10,$0E,$00
                dc.b    $06,$14,$40,$01
                dc.b    $06,$0F,$36,$01
                dc.b    $06,$14,$2C,$01
                dc.b    $06,$0F,$22,$01
                dc.b    $06,$14,$18,$01
                dc.b    $06,$0F,$0E,$00
                dc.b    $06,$15,$40,$01
                dc.b    $06,$10,$36,$01
                dc.b    $06,$15,$2C,$01
                dc.b    $06,$10,$22,$01
                dc.b    $06,$15,$18,$01
                dc.b    $06,$10,$0E,$00
                dc.b    $FF,$FF
; pattern 99
                dc.b    $06,$17,$40,$01
                dc.b    $06,$12,$36,$01
                dc.b    $06,$17,$2C,$01
                dc.b    $06,$12,$2C,$01
                dc.b    $06,$17,$2C,$01
                dc.b    $06,$12,$2C,$01
                dc.b    $06,$17,$2C,$01
                dc.b    $06,$12,$2C,$01
                dc.b    $06,$17,$2C,$01
                dc.b    $06,$12,$2C,$01
                dc.b    $06,$17,$2C,$01
                dc.b    $06,$12,$2C,$01
                dc.b    $06,$17,$2C,$01
                dc.b    $06,$12,$2C,$01
                dc.b    $06,$17,$2C,$01
                dc.b    $06,$12,$2C,$01
                dc.b    $06,$17,$2C,$01
                dc.b    $06,$12,$2C,$01
                dc.b    $06,$17,$2C,$01
                dc.b    $06,$12,$2C,$01
                dc.b    $06,$17,$2C,$01
                dc.b    $06,$12,$2C,$01
                dc.b    $06,$17,$2C,$01
                dc.b    $06,$12,$2C,$01
                dc.b    $FF,$FF
; pattern 100
                dc.b    $06,$17,$2C,$01
                dc.b    $06,$12,$2C,$01
                dc.b    $06,$17,$2C,$01
                dc.b    $06,$12,$2C,$01
                dc.b    $06,$17,$22,$01
                dc.b    $06,$12,$22,$01
                dc.b    $06,$17,$18,$01
                dc.b    $06,$12,$18,$01
                dc.b    $06,$17,$0E,$01
                dc.b    $06,$12,$0E,$01
                dc.b    $06,$17,$04,$01
                dc.b    $06,$12,$04,$00
                dc.b    $06,$1A,$40,$01
                dc.b    $06,$1A,$36,$01
                dc.b    $06,$1A,$2C,$00
                dc.b    $06,$1C,$40,$01
                dc.b    $06,$1C,$36,$01
                dc.b    $06,$1C,$2C,$00
                dc.b    $06,$1E,$40,$01
                dc.b    $06,$1E,$36,$01
                dc.b    $06,$1E,$2C,$00
                dc.b    $06,$20,$40,$01
                dc.b    $06,$20,$36,$01
                dc.b    $06,$20,$2C,$00
                dc.b    $FF,$FF
; pattern 101
                dc.b    $06,$1C,$40,$01
                dc.b    $06,$17,$36,$01
                dc.b    $06,$1C,$2C,$00
                dc.b    $06,$1C,$40,$01
                dc.b    $06,$17,$36,$01
                dc.b    $06,$1C,$2C,$01
                dc.b    $06,$17,$22,$01
                dc.b    $06,$1C,$18,$01
                dc.b    $06,$17,$0E,$00
                dc.b    $06,$1C,$40,$01
                dc.b    $06,$17,$36,$01
                dc.b    $06,$1C,$2C,$00
                dc.b    $06,$1C,$40,$01
                dc.b    $06,$17,$36,$01
                dc.b    $06,$1C,$2C,$01
                dc.b    $06,$17,$22,$01
                dc.b    $06,$1C,$18,$01
                dc.b    $06,$17,$0E,$00
                dc.b    $06,$1C,$40,$01
                dc.b    $06,$17,$36,$01
                dc.b    $06,$1C,$2C,$00
                dc.b    $06,$17,$40,$01
                dc.b    $06,$1C,$36,$01
                dc.b    $06,$17,$2C,$01
                dc.b    $FF,$FF
; pattern 102
                dc.b    $06,$1C,$22,$01
                dc.b    $06,$17,$18,$01
                dc.b    $06,$1C,$0E,$00
                dc.b    $06,$1C,$40,$01
                dc.b    $06,$17,$36,$01
                dc.b    $06,$1C,$2C,$00
                dc.b    $06,$1C,$40,$01
                dc.b    $06,$17,$36,$01
                dc.b    $06,$1C,$2C,$01
                dc.b    $06,$17,$22,$01
                dc.b    $06,$1C,$18,$01
                dc.b    $06,$17,$0E,$00
                dc.b    $06,$19,$40,$01
                dc.b    $06,$17,$36,$01
                dc.b    $06,$19,$2C,$01
                dc.b    $06,$17,$22,$01
                dc.b    $06,$19,$18,$01
                dc.b    $06,$17,$18,$01
                dc.b    $06,$19,$18,$01
                dc.b    $06,$17,$0E,$01
                dc.b    $06,$19,$0E,$01
                dc.b    $06,$17,$0E,$01
                dc.b    $06,$19,$04,$01
                dc.b    $06,$17,$04,$00
                dc.b    $FF,$FF
; pattern 103
                dc.b    $04,$0E,$36,$01
                dc.b    $04,$0E,$36,$01
                dc.b    $04,$0E,$36,$01
                dc.b    $04,$0E,$36,$01
                dc.b    $04,$0E,$36,$01
                dc.b    $04,$0E,$36,$01
                dc.b    $04,$0E,$36,$01
                dc.b    $04,$0E,$36,$01
                dc.b    $04,$0E,$36,$01
                dc.b    $04,$0E,$36,$01
                dc.b    $04,$0E,$36,$01
                dc.b    $04,$0E,$36,$01
                dc.b    $04,$0E,$36,$01
                dc.b    $04,$0E,$2C,$01
                dc.b    $04,$0E,$22,$01
                dc.b    $04,$0E,$18,$01
                dc.b    $04,$0E,$0E,$01
                dc.b    $04,$0E,$04,$00
                dc.b    $04,$12,$36,$01
                dc.b    $04,$12,$2C,$01
                dc.b    $04,$12,$22,$01
                dc.b    $04,$12,$18,$01
                dc.b    $04,$12,$0E,$01
                dc.b    $04,$12,$04,$00
                dc.b    $FF,$FF
; pattern 104
                dc.b    $04,$15,$36,$01
                dc.b    $04,$15,$2C,$01
                dc.b    $04,$15,$22,$01
                dc.b    $04,$15,$18,$01
                dc.b    $04,$15,$0E,$01
                dc.b    $04,$15,$04,$00
                dc.b    $04,$13,$36,$01
                dc.b    $04,$13,$36,$01
                dc.b    $04,$13,$36,$01
                dc.b    $04,$13,$36,$01
                dc.b    $04,$13,$36,$01
                dc.b    $04,$13,$36,$01
                dc.b    $04,$13,$36,$01
                dc.b    $04,$13,$2C,$01
                dc.b    $04,$13,$22,$01
                dc.b    $04,$13,$18,$01
                dc.b    $04,$13,$0E,$01
                dc.b    $04,$13,$04,$00
                dc.b    $04,$12,$36,$01
                dc.b    $04,$12,$2C,$01
                dc.b    $04,$12,$22,$01
                dc.b    $04,$12,$18,$01
                dc.b    $04,$12,$0E,$01
                dc.b    $04,$12,$04,$00
                dc.b    $FF,$FF
; pattern 105
                dc.b    $04,$10,$36,$01
                dc.b    $04,$10,$36,$01
                dc.b    $04,$10,$36,$01
                dc.b    $04,$10,$36,$01
                dc.b    $04,$10,$36,$01
                dc.b    $04,$10,$36,$01
                dc.b    $04,$10,$36,$01
                dc.b    $04,$10,$36,$01
                dc.b    $04,$10,$36,$01
                dc.b    $04,$10,$36,$01
                dc.b    $04,$10,$36,$01
                dc.b    $04,$10,$36,$01
                dc.b    $04,$10,$36,$01
                dc.b    $04,$10,$2C,$01
                dc.b    $04,$10,$22,$01
                dc.b    $04,$10,$18,$01
                dc.b    $04,$10,$0E,$01
                dc.b    $04,$10,$04,$00
                dc.b    $04,$14,$36,$01
                dc.b    $04,$14,$2C,$01
                dc.b    $04,$14,$22,$01
                dc.b    $04,$14,$18,$01
                dc.b    $04,$14,$0E,$01
                dc.b    $04,$14,$04,$00
                dc.b    $FF,$FF
; pattern 106
                dc.b    $04,$17,$36,$01
                dc.b    $04,$17,$2C,$01
                dc.b    $04,$17,$22,$01
                dc.b    $04,$17,$18,$01
                dc.b    $04,$17,$0E,$01
                dc.b    $04,$17,$04,$00
                dc.b    $04,$15,$36,$01
                dc.b    $04,$15,$36,$01
                dc.b    $04,$15,$36,$01
                dc.b    $04,$15,$36,$01
                dc.b    $04,$15,$36,$01
                dc.b    $04,$15,$36,$01
                dc.b    $04,$15,$36,$01
                dc.b    $04,$15,$2C,$01
                dc.b    $04,$15,$22,$01
                dc.b    $04,$15,$18,$01
                dc.b    $04,$15,$0E,$01
                dc.b    $04,$15,$04,$00
                dc.b    $04,$14,$36,$01
                dc.b    $04,$14,$2C,$01
                dc.b    $04,$14,$22,$01
                dc.b    $04,$14,$18,$01
                dc.b    $04,$14,$0E,$01
                dc.b    $04,$14,$04,$00
                dc.b    $FF,$FF
; pattern 107
                dc.b    $04,$12,$36,$01
                dc.b    $04,$12,$36,$01
                dc.b    $04,$12,$36,$01
                dc.b    $04,$12,$36,$01
                dc.b    $04,$12,$36,$01
                dc.b    $04,$12,$36,$01
                dc.b    $04,$12,$36,$01
                dc.b    $04,$12,$36,$01
                dc.b    $04,$12,$36,$01
                dc.b    $04,$12,$36,$01
                dc.b    $04,$12,$36,$01
                dc.b    $04,$12,$36,$01
                dc.b    $04,$12,$36,$01
                dc.b    $04,$12,$2C,$01
                dc.b    $04,$12,$22,$01
                dc.b    $04,$12,$18,$01
                dc.b    $04,$12,$0E,$01
                dc.b    $04,$12,$04,$00
                dc.b    $04,$16,$36,$01
                dc.b    $04,$16,$2C,$01
                dc.b    $04,$16,$22,$01
                dc.b    $04,$16,$18,$01
                dc.b    $04,$16,$0E,$01
                dc.b    $04,$16,$04,$00
                dc.b    $FF,$FF
; pattern 108
                dc.b    $04,$19,$36,$01
                dc.b    $04,$19,$2C,$01
                dc.b    $04,$19,$22,$01
                dc.b    $04,$19,$18,$01
                dc.b    $04,$19,$0E,$01
                dc.b    $04,$19,$04,$00
                dc.b    $04,$1E,$36,$01
                dc.b    $04,$1E,$36,$01
                dc.b    $04,$1E,$36,$01
                dc.b    $04,$1E,$36,$01
                dc.b    $04,$1E,$36,$01
                dc.b    $04,$1E,$36,$01
                dc.b    $04,$1E,$36,$01
                dc.b    $04,$1E,$2C,$01
                dc.b    $04,$1E,$22,$01
                dc.b    $04,$1E,$18,$01
                dc.b    $04,$1E,$0E,$01
                dc.b    $04,$1E,$04,$00
                dc.b    $04,$20,$36,$01
                dc.b    $04,$20,$2C,$01
                dc.b    $04,$20,$22,$01
                dc.b    $04,$20,$18,$01
                dc.b    $04,$20,$0E,$01
                dc.b    $04,$20,$04,$00
                dc.b    $FF,$FF
; pattern 109
                dc.b    $06,$0E,$36,$01
                dc.b    $06,$0E,$36,$01
                dc.b    $06,$0E,$36,$01
                dc.b    $06,$0E,$36,$01
                dc.b    $06,$0E,$36,$01
                dc.b    $06,$0E,$36,$01
                dc.b    $06,$0E,$36,$01
                dc.b    $06,$0E,$36,$01
                dc.b    $06,$0E,$36,$01
                dc.b    $06,$0E,$36,$01
                dc.b    $06,$0E,$36,$01
                dc.b    $06,$0E,$36,$01
                dc.b    $06,$0E,$36,$01
                dc.b    $06,$0E,$2C,$01
                dc.b    $06,$0E,$22,$01
                dc.b    $06,$0E,$18,$01
                dc.b    $06,$0E,$0E,$01
                dc.b    $06,$0E,$04,$00
                dc.b    $06,$12,$36,$01
                dc.b    $06,$12,$2C,$01
                dc.b    $06,$12,$22,$01
                dc.b    $06,$12,$18,$01
                dc.b    $06,$12,$0E,$01
                dc.b    $06,$12,$04,$00
                dc.b    $FF,$FF
; pattern 110
                dc.b    $06,$15,$36,$01
                dc.b    $06,$15,$2C,$01
                dc.b    $06,$15,$22,$01
                dc.b    $06,$15,$18,$01
                dc.b    $06,$15,$0E,$01
                dc.b    $06,$15,$04,$00
                dc.b    $06,$13,$36,$01
                dc.b    $06,$13,$36,$01
                dc.b    $06,$13,$36,$01
                dc.b    $06,$13,$36,$01
                dc.b    $06,$13,$36,$01
                dc.b    $06,$13,$36,$01
                dc.b    $06,$13,$36,$01
                dc.b    $06,$13,$2C,$01
                dc.b    $06,$13,$22,$01
                dc.b    $06,$13,$18,$01
                dc.b    $06,$13,$0E,$01
                dc.b    $06,$13,$04,$00
                dc.b    $06,$12,$36,$01
                dc.b    $06,$12,$2C,$01
                dc.b    $06,$12,$22,$01
                dc.b    $06,$12,$18,$01
                dc.b    $06,$12,$0E,$01
                dc.b    $06,$12,$04,$00
                dc.b    $FF,$FF
; pattern 111
                dc.b    $06,$10,$36,$01
                dc.b    $06,$10,$36,$01
                dc.b    $06,$10,$36,$01
                dc.b    $06,$10,$36,$01
                dc.b    $06,$10,$36,$01
                dc.b    $06,$10,$36,$01
                dc.b    $06,$10,$36,$01
                dc.b    $06,$10,$36,$01
                dc.b    $06,$10,$36,$01
                dc.b    $06,$10,$36,$01
                dc.b    $06,$10,$36,$01
                dc.b    $06,$10,$36,$01
                dc.b    $06,$10,$36,$01
                dc.b    $06,$10,$2C,$01
                dc.b    $06,$10,$22,$01
                dc.b    $06,$10,$18,$01
                dc.b    $06,$10,$0E,$01
                dc.b    $06,$10,$04,$00
                dc.b    $06,$14,$36,$01
                dc.b    $06,$14,$2C,$01
                dc.b    $06,$14,$22,$01
                dc.b    $06,$14,$18,$01
                dc.b    $06,$14,$0E,$01
                dc.b    $06,$14,$04,$00
                dc.b    $FF,$FF
; pattern 112
                dc.b    $06,$17,$36,$01
                dc.b    $06,$17,$2C,$01
                dc.b    $06,$17,$22,$01
                dc.b    $06,$17,$18,$01
                dc.b    $06,$17,$0E,$01
                dc.b    $06,$17,$04,$00
                dc.b    $06,$15,$36,$01
                dc.b    $06,$15,$36,$01
                dc.b    $06,$15,$36,$01
                dc.b    $06,$15,$36,$01
                dc.b    $06,$15,$36,$01
                dc.b    $06,$15,$36,$01
                dc.b    $06,$15,$36,$01
                dc.b    $06,$15,$2C,$01
                dc.b    $06,$15,$22,$01
                dc.b    $06,$15,$18,$01
                dc.b    $06,$15,$0E,$01
                dc.b    $06,$15,$04,$00
                dc.b    $06,$14,$36,$01
                dc.b    $06,$14,$2C,$01
                dc.b    $06,$14,$22,$01
                dc.b    $06,$14,$18,$01
                dc.b    $06,$14,$0E,$01
                dc.b    $06,$14,$04,$00
                dc.b    $FF,$FF
; pattern 113
                dc.b    $06,$12,$36,$01
                dc.b    $06,$12,$36,$01
                dc.b    $06,$12,$36,$01
                dc.b    $06,$12,$36,$01
                dc.b    $06,$12,$36,$01
                dc.b    $06,$12,$36,$01
                dc.b    $06,$12,$36,$01
                dc.b    $06,$12,$36,$01
                dc.b    $06,$12,$36,$01
                dc.b    $06,$12,$36,$01
                dc.b    $06,$12,$36,$01
                dc.b    $06,$12,$36,$01
                dc.b    $06,$12,$36,$01
                dc.b    $06,$12,$2C,$01
                dc.b    $06,$12,$22,$01
                dc.b    $06,$12,$18,$01
                dc.b    $06,$12,$0E,$01
                dc.b    $06,$12,$04,$00
                dc.b    $06,$16,$36,$01
                dc.b    $06,$16,$2C,$01
                dc.b    $06,$16,$22,$01
                dc.b    $06,$16,$18,$01
                dc.b    $06,$16,$0E,$01
                dc.b    $06,$16,$04,$00
                dc.b    $FF,$FF
; pattern 114
                dc.b    $06,$19,$36,$01
                dc.b    $06,$19,$2C,$01
                dc.b    $06,$19,$22,$01
                dc.b    $06,$19,$18,$01
                dc.b    $06,$19,$0E,$01
                dc.b    $06,$19,$04,$00
                dc.b    $06,$1E,$36,$01
                dc.b    $06,$1E,$36,$01
                dc.b    $06,$1E,$36,$01
                dc.b    $06,$1E,$36,$01
                dc.b    $06,$1E,$36,$01
                dc.b    $06,$1E,$36,$01
                dc.b    $06,$1E,$36,$01
                dc.b    $06,$1E,$2C,$01
                dc.b    $06,$1E,$22,$01
                dc.b    $06,$1E,$18,$01
                dc.b    $06,$1E,$0E,$01
                dc.b    $06,$1E,$04,$00
                dc.b    $06,$20,$36,$01
                dc.b    $06,$20,$2C,$01
                dc.b    $06,$20,$22,$01
                dc.b    $06,$20,$18,$01
                dc.b    $06,$20,$0E,$01
                dc.b    $06,$20,$04,$00
                dc.b    $FF,$FF
; pattern 115
                dc.b    $06,$22,$36,$01
                dc.b    $06,$22,$36,$01
                dc.b    $06,$22,$36,$01
                dc.b    $06,$22,$36,$01
                dc.b    $06,$22,$36,$01
                dc.b    $06,$22,$36,$01
                dc.b    $06,$22,$36,$01
                dc.b    $06,$22,$36,$01
                dc.b    $06,$22,$36,$01
                dc.b    $06,$22,$36,$01
                dc.b    $06,$22,$36,$01
                dc.b    $06,$22,$36,$01
                dc.b    $06,$22,$36,$01
                dc.b    $06,$22,$36,$01
                dc.b    $06,$22,$36,$01
                dc.b    $06,$22,$36,$01
                dc.b    $06,$22,$36,$01
                dc.b    $06,$22,$36,$01
                dc.b    $06,$22,$36,$01
                dc.b    $06,$22,$36,$01
                dc.b    $06,$22,$36,$01
                dc.b    $06,$22,$36,$01
                dc.b    $06,$22,$36,$01
                dc.b    $06,$22,$36,$01
                dc.b    $FF,$FF
; pattern 116
                dc.b    $06,$81,$36,$01
                dc.b    $06,$81,$36,$81
                dc.b    $06,$81,$36,$81
                dc.b    $06,$81,$36,$01
                dc.b    $06,$81,$36,$01
                dc.b    $06,$81,$36,$81
                dc.b    $06,$81,$36,$81
                dc.b    $06,$81,$36,$01
                dc.b    $06,$81,$36,$01
                dc.b    $06,$81,$36,$81
                dc.b    $06,$81,$36,$81
                dc.b    $06,$81,$36,$01
                dc.b    $06,$81,$36,$01
                dc.b    $06,$81,$36,$81
                dc.b    $06,$81,$2C,$81
                dc.b    $06,$81,$2C,$01
                dc.b    $06,$81,$22,$01
                dc.b    $06,$81,$22,$81
                dc.b    $06,$81,$18,$81
                dc.b    $06,$81,$18,$01
                dc.b    $06,$81,$0E,$01
                dc.b    $06,$81,$0E,$81
                dc.b    $06,$81,$04,$81
                dc.b    $06,$81,$04,$00
                dc.b    $FF,$FF
; pattern 117
                dc.b    $04,$22,$36,$01
                dc.b    $04,$22,$36,$01
                dc.b    $04,$22,$36,$01
                dc.b    $04,$22,$36,$01
                dc.b    $04,$22,$36,$01
                dc.b    $04,$22,$36,$01
                dc.b    $04,$22,$36,$01
                dc.b    $04,$22,$36,$01
                dc.b    $04,$22,$36,$01
                dc.b    $04,$22,$36,$01
                dc.b    $04,$22,$36,$01
                dc.b    $04,$22,$36,$01
                dc.b    $04,$22,$36,$01
                dc.b    $04,$22,$36,$01
                dc.b    $04,$22,$36,$01
                dc.b    $04,$22,$36,$01
                dc.b    $04,$22,$36,$01
                dc.b    $04,$22,$36,$01
                dc.b    $04,$22,$36,$01
                dc.b    $04,$22,$36,$01
                dc.b    $04,$22,$36,$01
                dc.b    $04,$22,$36,$01
                dc.b    $04,$22,$36,$01
                dc.b    $04,$22,$36,$01
                dc.b    $FF,$FF
; pattern 118
                dc.b    $04,$22,$36,$01
                dc.b    $04,$22,$36,$01
                dc.b    $04,$22,$36,$01
                dc.b    $04,$22,$36,$01
                dc.b    $04,$22,$36,$01
                dc.b    $04,$22,$36,$01
                dc.b    $04,$22,$36,$01
                dc.b    $04,$22,$36,$01
                dc.b    $04,$22,$36,$01
                dc.b    $04,$22,$36,$01
                dc.b    $04,$22,$36,$01
                dc.b    $04,$22,$36,$01
                dc.b    $04,$22,$36,$01
                dc.b    $04,$22,$36,$01
                dc.b    $04,$22,$36,$01
                dc.b    $04,$22,$36,$01
                dc.b    $04,$22,$36,$01
                dc.b    $04,$22,$36,$01
                dc.b    $04,$22,$2C,$01
                dc.b    $04,$22,$22,$01
                dc.b    $04,$22,$18,$01
                dc.b    $04,$22,$0E,$01
                dc.b    $04,$22,$04,$01
                dc.b    $04,$22,$04,$00
                dc.b    $FF,$FF
; pattern 119
                dc.b    $01,$0E,$40,$01
                dc.b    $02,$0E,$36,$01
                dc.b    $02,$0E,$36,$01
                dc.b    $02,$0E,$36,$01
                dc.b    $02,$0E,$36,$01
                dc.b    $02,$0E,$36,$01
                dc.b    $02,$0E,$36,$01
                dc.b    $02,$0E,$2C,$01
                dc.b    $02,$0E,$22,$01
                dc.b    $02,$0E,$18,$01
                dc.b    $02,$0E,$0E,$01
                dc.b    $02,$0E,$04,$00
                dc.b    $01,$09,$40,$01
                dc.b    $02,$09,$36,$01
                dc.b    $02,$09,$36,$01
                dc.b    $02,$09,$36,$01
                dc.b    $02,$09,$36,$01
                dc.b    $02,$09,$36,$01
                dc.b    $02,$09,$36,$01
                dc.b    $02,$09,$2C,$01
                dc.b    $02,$09,$22,$01
                dc.b    $02,$09,$18,$01
                dc.b    $02,$09,$0E,$01
                dc.b    $02,$09,$04,$00
                dc.b    $0F,$FF
; pattern 120
                dc.b    $01,$12,$40,$01
                dc.b    $02,$12,$36,$01
                dc.b    $02,$12,$2C,$01
                dc.b    $02,$12,$22,$01
                dc.b    $02,$12,$18,$01
                dc.b    $02,$12,$0E,$00
                dc.b    $01,$0D,$40,$01
                dc.b    $02,$0D,$36,$01
                dc.b    $02,$0D,$2C,$01
                dc.b    $02,$0D,$22,$01
                dc.b    $02,$0D,$18,$01
                dc.b    $02,$0D,$0E,$00
                dc.b    $01,$12,$40,$01
                dc.b    $02,$12,$36,$01
                dc.b    $02,$12,$2C,$01
                dc.b    $02,$12,$22,$01
                dc.b    $02,$12,$18,$01
                dc.b    $02,$12,$0E,$00
                dc.b    $01,$0D,$40,$01
                dc.b    $02,$0D,$36,$01
                dc.b    $02,$0D,$2C,$01
                dc.b    $02,$0D,$22,$01
                dc.b    $02,$0D,$18,$01
                dc.b    $02,$0D,$0E,$00
                dc.b    $FF,$FF
; pattern 121
                dc.b    $01,$12,$40,$01
                dc.b    $02,$12,$36,$01
                dc.b    $02,$12,$36,$01
                dc.b    $02,$12,$36,$01
                dc.b    $02,$12,$36,$01
                dc.b    $02,$12,$36,$01
                dc.b    $02,$12,$36,$01
                dc.b    $02,$12,$36,$01
                dc.b    $02,$12,$36,$01
                dc.b    $02,$12,$36,$01
                dc.b    $02,$12,$36,$01
                dc.b    $02,$12,$36,$01
                dc.b    $02,$12,$36,$01
                dc.b    $02,$12,$36,$01
                dc.b    $02,$12,$36,$01
                dc.b    $02,$12,$36,$01
                dc.b    $02,$12,$36,$01
                dc.b    $02,$12,$36,$01
                dc.b    $02,$12,$36,$01
                dc.b    $02,$12,$36,$01
                dc.b    $02,$12,$36,$01
                dc.b    $02,$12,$36,$01
                dc.b    $02,$12,$36,$01
                dc.b    $02,$12,$36,$01
                dc.b    $FF,$FF
; pattern 122
                dc.b    $02,$12,$36,$01
                dc.b    $02,$12,$36,$01
                dc.b    $02,$12,$36,$01
                dc.b    $02,$12,$36,$01
                dc.b    $02,$12,$36,$01
                dc.b    $02,$12,$36,$01
                dc.b    $02,$12,$36,$01
                dc.b    $02,$12,$36,$01
                dc.b    $02,$12,$36,$01
                dc.b    $02,$12,$36,$01
                dc.b    $02,$12,$36,$01
                dc.b    $02,$12,$36,$01
                dc.b    $02,$12,$36,$01
                dc.b    $02,$12,$36,$01
                dc.b    $02,$12,$36,$01
                dc.b    $02,$12,$36,$01
                dc.b    $02,$12,$36,$01
                dc.b    $02,$12,$36,$01
                dc.b    $02,$12,$36,$01
                dc.b    $02,$12,$2C,$01
                dc.b    $02,$12,$22,$01
                dc.b    $02,$12,$18,$01
                dc.b    $02,$12,$0E,$01
                dc.b    $02,$12,$04,$00
                dc.b    $FF,$FF
; pattern 123
                dc.b    $07,$11,$36,$01
                dc.b    $07,$12,$36,$01
                dc.b    $07,$12,$36,$01
                dc.b    $07,$12,$36,$01
                dc.b    $07,$12,$36,$01
                dc.b    $07,$12,$36,$01
                dc.b    $07,$12,$36,$01
                dc.b    $07,$12,$36,$01
                dc.b    $07,$12,$36,$01
                dc.b    $07,$12,$36,$01
                dc.b    $07,$12,$36,$01
                dc.b    $07,$12,$36,$01
                dc.b    $07,$12,$36,$01
                dc.b    $07,$12,$36,$01
                dc.b    $07,$12,$36,$01
                dc.b    $07,$12,$36,$01
                dc.b    $07,$12,$36,$01
                dc.b    $07,$12,$36,$01
                dc.b    $07,$12,$36,$01
                dc.b    $07,$12,$2C,$01
                dc.b    $07,$12,$22,$01
                dc.b    $07,$12,$18,$01
                dc.b    $07,$12,$0E,$01
                dc.b    $07,$12,$04,$00
                dc.b    $FF,$FF
; pattern 124
                dc.b    $07,$12,$36,$01
                dc.b    $07,$12,$22,$01
                dc.b    $07,$12,$18,$00
                dc.b    $07,$10,$36,$01
                dc.b    $07,$10,$22,$01
                dc.b    $07,$10,$18,$00
                dc.b    $07,$0D,$36,$01
                dc.b    $07,$0D,$22,$01
                dc.b    $07,$0D,$18,$00
                dc.b    $07,$0B,$36,$01
                dc.b    $07,$0B,$22,$01
                dc.b    $07,$0B,$18,$00
                dc.b    $07,$0D,$36,$01
                dc.b    $07,$0D,$22,$01
                dc.b    $07,$0D,$18,$00
                dc.b    $07,$0B,$36,$01
                dc.b    $07,$0B,$22,$01
                dc.b    $07,$0B,$18,$00
                dc.b    $07,$09,$36,$01
                dc.b    $07,$09,$22,$01
                dc.b    $07,$09,$18,$00
                dc.b    $07,$06,$36,$01
                dc.b    $07,$06,$22,$01
                dc.b    $07,$06,$18,$00
                dc.b    $FF,$FF
; pattern 125
                dc.b    $07,$09,$36,$01
                dc.b    $07,$09,$22,$01
                dc.b    $07,$09,$18,$00
                dc.b    $07,$06,$36,$01
                dc.b    $07,$06,$22,$01
                dc.b    $07,$06,$18,$00
                dc.b    $07,$04,$36,$01
                dc.b    $07,$04,$22,$01
                dc.b    $07,$04,$18,$00
                dc.b    $07,$01,$36,$01
                dc.b    $07,$01,$22,$01
                dc.b    $07,$01,$18,$00
                dc.b    $07,$04,$36,$01
                dc.b    $07,$04,$36,$01
                dc.b    $07,$04,$22,$00
                dc.b    $07,$06,$36,$01
                dc.b    $07,$06,$36,$01
                dc.b    $07,$06,$36,$01
                dc.b    $07,$06,$36,$01
                dc.b    $07,$06,$36,$01
                dc.b    $07,$06,$36,$01
                dc.b    $07,$06,$36,$01
                dc.b    $07,$06,$36,$01
                dc.b    $07,$06,$36,$01
                dc.b    $FF,$FF
; pattern 126
                dc.b    $07,$81,$36,$01
                dc.b    $07,$81,$36,$81
                dc.b    $07,$81,$36,$81
                dc.b    $07,$81,$36,$01
                dc.b    $07,$81,$36,$01
                dc.b    $07,$81,$36,$81
                dc.b    $07,$81,$36,$81
                dc.b    $07,$81,$36,$01
                dc.b    $07,$81,$36,$01
                dc.b    $07,$81,$36,$81
                dc.b    $07,$81,$36,$81
                dc.b    $07,$81,$36,$01
                dc.b    $07,$81,$36,$01
                dc.b    $07,$81,$36,$81
                dc.b    $07,$81,$2C,$81
                dc.b    $07,$81,$2C,$01
                dc.b    $07,$81,$22,$01
                dc.b    $07,$81,$22,$81
                dc.b    $07,$81,$18,$81
                dc.b    $07,$81,$18,$01
                dc.b    $07,$81,$0E,$01
                dc.b    $07,$81,$0E,$81
                dc.b    $07,$81,$04,$81
                dc.b    $07,$81,$04,$00
                dc.b    $FF,$FF
; pattern 127
                dc.b    $06,$12,$36,$01
                dc.b    $06,$12,$36,$01
                dc.b    $06,$12,$36,$01
                dc.b    $06,$12,$36,$01
                dc.b    $06,$12,$36,$01
                dc.b    $06,$12,$36,$01
                dc.b    $06,$12,$36,$01
                dc.b    $06,$12,$36,$01
                dc.b    $06,$12,$36,$01
                dc.b    $06,$12,$36,$01
                dc.b    $06,$12,$36,$01
                dc.b    $06,$12,$36,$01
                dc.b    $06,$12,$36,$01
                dc.b    $06,$12,$36,$01
                dc.b    $06,$12,$36,$01
                dc.b    $06,$12,$36,$01
                dc.b    $06,$12,$36,$01
                dc.b    $06,$12,$36,$01
                dc.b    $06,$12,$36,$01
                dc.b    $06,$12,$2C,$01
                dc.b    $06,$12,$22,$01
                dc.b    $06,$12,$18,$01
                dc.b    $06,$12,$0E,$01
                dc.b    $06,$12,$04,$00
                dc.b    $FF,$FF
; pattern 128
                dc.b    $06,$12,$36,$01
                dc.b    $06,$12,$22,$01
                dc.b    $06,$12,$18,$00
                dc.b    $06,$10,$36,$01
                dc.b    $06,$10,$22,$01
                dc.b    $06,$10,$18,$00
                dc.b    $06,$0D,$36,$01
                dc.b    $06,$0D,$22,$01
                dc.b    $06,$0D,$18,$00
                dc.b    $06,$0B,$36,$01
                dc.b    $06,$0B,$22,$01
                dc.b    $06,$0B,$18,$00
                dc.b    $06,$0D,$36,$01
                dc.b    $06,$0D,$22,$01
                dc.b    $06,$0D,$18,$00
                dc.b    $06,$0B,$36,$01
                dc.b    $06,$0B,$22,$01
                dc.b    $06,$0B,$18,$00
                dc.b    $06,$09,$36,$01
                dc.b    $06,$09,$22,$01
                dc.b    $06,$09,$18,$00
                dc.b    $06,$06,$36,$01
                dc.b    $06,$06,$22,$01
                dc.b    $06,$06,$18,$00
                dc.b    $FF,$FF
; pattern 129
                dc.b    $06,$09,$36,$01
                dc.b    $06,$09,$22,$01
                dc.b    $06,$09,$18,$00
                dc.b    $06,$06,$36,$01
                dc.b    $06,$06,$22,$01
                dc.b    $06,$06,$18,$00
                dc.b    $06,$04,$36,$01
                dc.b    $06,$04,$22,$01
                dc.b    $06,$04,$18,$00
                dc.b    $06,$01,$36,$01
                dc.b    $06,$01,$22,$01
                dc.b    $06,$01,$18,$00
                dc.b    $06,$04,$36,$01
                dc.b    $06,$04,$36,$01
                dc.b    $06,$04,$36,$01
                dc.b    $06,$06,$36,$01
                dc.b    $06,$06,$36,$01
                dc.b    $06,$06,$36,$01
                dc.b    $06,$06,$36,$01
                dc.b    $06,$06,$36,$01
                dc.b    $06,$06,$36,$01
                dc.b    $06,$06,$36,$01
                dc.b    $06,$06,$36,$01
                dc.b    $06,$06,$36,$01
                dc.b    $FF,$FF
; pattern 130
                dc.b    $06,$81,$36,$01
                dc.b    $06,$81,$36,$81
                dc.b    $06,$81,$36,$81
                dc.b    $06,$81,$36,$01
                dc.b    $06,$81,$36,$01
                dc.b    $06,$81,$36,$81
                dc.b    $06,$81,$36,$81
                dc.b    $06,$81,$36,$01
                dc.b    $06,$81,$36,$01
                dc.b    $06,$81,$36,$81
                dc.b    $06,$81,$36,$81
                dc.b    $06,$81,$36,$01
                dc.b    $06,$81,$36,$01
                dc.b    $06,$81,$36,$81
                dc.b    $06,$81,$2C,$81
                dc.b    $06,$81,$2C,$01
                dc.b    $06,$81,$22,$01
                dc.b    $06,$81,$22,$81
                dc.b    $06,$81,$18,$81
                dc.b    $06,$81,$18,$01
                dc.b    $06,$81,$0E,$01
                dc.b    $06,$81,$0E,$81
                dc.b    $06,$81,$04,$81
                dc.b    $06,$81,$04,$00
                dc.b    $FF,$FF
; pattern 131
                dc.b    $01,$06,$40,$01
                dc.b    $02,$06,$36,$01
                dc.b    $02,$06,$36,$01
                dc.b    $02,$06,$36,$01
                dc.b    $02,$06,$36,$01
                dc.b    $02,$06,$36,$01
                dc.b    $02,$06,$36,$01
                dc.b    $02,$06,$36,$01
                dc.b    $02,$06,$36,$01
                dc.b    $02,$06,$36,$01
                dc.b    $02,$06,$36,$01
                dc.b    $02,$06,$36,$01
                dc.b    $02,$06,$36,$01
                dc.b    $02,$06,$36,$01
                dc.b    $02,$06,$36,$01
                dc.b    $02,$06,$36,$01
                dc.b    $02,$06,$36,$01
                dc.b    $02,$06,$36,$01
                dc.b    $02,$06,$36,$01
                dc.b    $02,$06,$2C,$01
                dc.b    $02,$06,$22,$01
                dc.b    $02,$06,$18,$01
                dc.b    $02,$06,$0E,$01
                dc.b    $02,$06,$04,$00
                dc.b    $FF,$FF
; pattern 132
                dc.b    $01,$09,$36,$01
                dc.b    $02,$09,$36,$01
                dc.b    $02,$09,$36,$01
                dc.b    $02,$09,$36,$01
                dc.b    $02,$09,$36,$01
                dc.b    $02,$09,$36,$01
                dc.b    $02,$09,$36,$01
                dc.b    $02,$09,$2C,$01
                dc.b    $02,$09,$22,$01
                dc.b    $02,$09,$18,$01
                dc.b    $02,$09,$0E,$01
                dc.b    $02,$09,$04,$00
                dc.b    $01,$0B,$36,$01
                dc.b    $02,$0B,$36,$01
                dc.b    $02,$0B,$36,$01
                dc.b    $02,$0B,$36,$01
                dc.b    $02,$0B,$36,$01
                dc.b    $02,$0B,$36,$01
                dc.b    $02,$0B,$36,$01
                dc.b    $02,$0B,$2C,$01
                dc.b    $02,$0B,$22,$01
                dc.b    $02,$0B,$18,$01
                dc.b    $02,$0B,$0E,$01
                dc.b    $02,$0B,$04,$00
                dc.b    $FF,$FF
; pattern 133
                dc.b    $01,$0D,$36,$01
                dc.b    $02,$0D,$36,$01
                dc.b    $02,$0D,$36,$01
                dc.b    $02,$0D,$36,$01
                dc.b    $02,$0D,$36,$01
                dc.b    $02,$0D,$36,$01
                dc.b    $02,$0D,$36,$01
                dc.b    $02,$0D,$2C,$01
                dc.b    $02,$0D,$22,$01
                dc.b    $02,$0D,$18,$01
                dc.b    $02,$0D,$0E,$01
                dc.b    $02,$0D,$04,$00
                dc.b    $01,$10,$36,$01
                dc.b    $02,$10,$36,$01
                dc.b    $02,$11,$36,$01
                dc.b    $02,$12,$36,$01
                dc.b    $02,$12,$36,$01
                dc.b    $02,$12,$36,$01
                dc.b    $02,$12,$36,$01
                dc.b    $02,$12,$36,$01
                dc.b    $02,$12,$36,$01
                dc.b    $02,$12,$36,$01
                dc.b    $02,$12,$36,$01
                dc.b    $02,$12,$36,$01
                dc.b    $FF,$FF
; pattern 134
                dc.b    $02,$12,$36,$01
                dc.b    $02,$12,$36,$01
                dc.b    $02,$12,$36,$01
                dc.b    $02,$12,$36,$01
                dc.b    $02,$12,$36,$01
                dc.b    $02,$12,$36,$01
                dc.b    $02,$12,$36,$01
                dc.b    $02,$12,$36,$01
                dc.b    $02,$12,$36,$01
                dc.b    $02,$12,$36,$01
                dc.b    $02,$12,$36,$01
                dc.b    $02,$12,$36,$01
                dc.b    $02,$12,$36,$01
                dc.b    $02,$12,$36,$01
                dc.b    $02,$12,$36,$01
                dc.b    $02,$12,$36,$01
                dc.b    $02,$12,$36,$01
                dc.b    $02,$12,$36,$01
                dc.b    $02,$12,$36,$01
                dc.b    $02,$12,$2C,$01
                dc.b    $02,$12,$22,$01
                dc.b    $02,$12,$18,$01
                dc.b    $02,$12,$0E,$01
                dc.b    $02,$12,$04,$00
                dc.b    $FF,$FF
; pattern 135
                dc.b    $01,$0D,$40,$01
                dc.b    $02,$0D,$36,$01
                dc.b    $02,$0D,$36,$01
                dc.b    $02,$0D,$36,$01
                dc.b    $02,$0D,$36,$01
                dc.b    $02,$0D,$36,$01
                dc.b    $02,$0D,$36,$01
                dc.b    $02,$0D,$36,$01
                dc.b    $02,$0D,$36,$01
                dc.b    $02,$0D,$36,$01
                dc.b    $02,$0D,$36,$01
                dc.b    $02,$0D,$36,$01
                dc.b    $02,$0D,$36,$01
                dc.b    $02,$0D,$36,$01
                dc.b    $02,$0D,$36,$01
                dc.b    $02,$0D,$36,$01
                dc.b    $02,$0D,$36,$01
                dc.b    $02,$0D,$36,$01
                dc.b    $02,$0D,$36,$01
                dc.b    $02,$0D,$2C,$01
                dc.b    $02,$0D,$22,$01
                dc.b    $02,$0D,$18,$01
                dc.b    $02,$0D,$0E,$01
                dc.b    $02,$0D,$04,$00
                dc.b    $FF,$FF
; pattern 136
                dc.b    $01,$0D,$36,$01
                dc.b    $02,$0D,$36,$01
                dc.b    $02,$0D,$36,$01
                dc.b    $02,$0D,$36,$01
                dc.b    $02,$0D,$36,$01
                dc.b    $02,$0D,$36,$01
                dc.b    $02,$0D,$36,$01
                dc.b    $02,$0D,$2C,$01
                dc.b    $02,$0D,$22,$01
                dc.b    $02,$0D,$18,$01
                dc.b    $02,$0D,$0E,$01
                dc.b    $02,$0D,$04,$00
                dc.b    $01,$10,$36,$01
                dc.b    $02,$10,$36,$01
                dc.b    $02,$10,$36,$01
                dc.b    $02,$10,$36,$01
                dc.b    $02,$10,$36,$01
                dc.b    $02,$10,$36,$01
                dc.b    $02,$10,$36,$01
                dc.b    $02,$10,$2C,$01
                dc.b    $02,$10,$22,$01
                dc.b    $02,$10,$18,$01
                dc.b    $02,$10,$0E,$01
                dc.b    $02,$10,$04,$00
                dc.b    $FF,$FF
; pattern 137
                dc.b    $01,$0D,$36,$01
                dc.b    $02,$0D,$36,$01
                dc.b    $02,$0D,$36,$01
                dc.b    $02,$0D,$36,$01
                dc.b    $02,$0D,$36,$01
                dc.b    $02,$0D,$36,$01
                dc.b    $02,$0D,$36,$01
                dc.b    $02,$0D,$2C,$01
                dc.b    $02,$0D,$22,$01
                dc.b    $02,$0D,$18,$01
                dc.b    $02,$0D,$0E,$01
                dc.b    $02,$0D,$04,$00
                dc.b    $01,$0D,$36,$01
                dc.b    $02,$0D,$36,$01
                dc.b    $02,$0D,$36,$01
                dc.b    $02,$0D,$36,$01
                dc.b    $02,$0D,$36,$01
                dc.b    $02,$0D,$36,$01
                dc.b    $02,$0D,$36,$01
                dc.b    $02,$0D,$36,$01
                dc.b    $02,$0D,$36,$01
                dc.b    $02,$0D,$36,$01
                dc.b    $02,$0D,$36,$01
                dc.b    $02,$0D,$36,$01
                dc.b    $FF,$FF
; pattern 138
                dc.b    $02,$0D,$36,$01
                dc.b    $02,$0D,$36,$01
                dc.b    $02,$0D,$36,$01
                dc.b    $02,$0D,$36,$01
                dc.b    $02,$0D,$36,$01
                dc.b    $02,$0D,$36,$01
                dc.b    $02,$0D,$36,$01
                dc.b    $02,$0D,$36,$01
                dc.b    $02,$0D,$36,$01
                dc.b    $02,$0D,$36,$01
                dc.b    $02,$0D,$36,$01
                dc.b    $02,$0D,$36,$01
                dc.b    $02,$0D,$36,$01
                dc.b    $02,$0D,$36,$01
                dc.b    $02,$0D,$36,$01
                dc.b    $02,$0D,$36,$01
                dc.b    $02,$0D,$36,$01
                dc.b    $02,$0D,$36,$01
                dc.b    $02,$0D,$36,$01
                dc.b    $02,$0D,$2C,$01
                dc.b    $02,$0D,$22,$01
                dc.b    $02,$0D,$18,$01
                dc.b    $02,$0D,$0E,$01
                dc.b    $02,$0D,$04,$00
                dc.b    $FF,$FF
; pattern 139
                dc.b    $07,$81,$2C,$01
                dc.b    $07,$81,$2C,$81
                dc.b    $07,$81,$2C,$81
                dc.b    $07,$81,$2C,$01
                dc.b    $07,$81,$2C,$01
                dc.b    $07,$81,$2C,$81
                dc.b    $07,$81,$2C,$81
                dc.b    $07,$81,$2C,$01
                dc.b    $07,$81,$2C,$01
                dc.b    $07,$81,$28,$81
                dc.b    $07,$81,$24,$81
                dc.b    $07,$81,$20,$01
                dc.b    $07,$81,$1C,$01
                dc.b    $07,$81,$18,$81
                dc.b    $07,$81,$14,$81
                dc.b    $07,$81,$10,$01
                dc.b    $07,$81,$0C,$01
                dc.b    $07,$81,$08,$81
                dc.b    $07,$81,$06,$81
                dc.b    $07,$81,$05,$01
                dc.b    $07,$81,$04,$01
                dc.b    $07,$81,$03,$81
                dc.b    $07,$81,$02,$81
                dc.b    $07,$81,$01,$00
                dc.b    $FF,$FF
; $604F8-$60593: sample table (9), period table
LvMusicSamples:
                incbin  "level1_b_4d300.bin",$131F8,$9C
; $60594-$62D95: 9 samples
LvMusicSampleData:
                incbin  "level1_b_4d300.bin",$13294,$2802
; $62D96-$62DA7: (not used by the code that is known)
                incbin  "level1_b_4d300.bin",$15A96,$12
; $62DA8-$640A7: BOB graphics: 8 frames of 608 bytes (Def_PataPata)
Gfx_PataPata:
                incbin  "level1_b_4d300.bin",$15AA8,$1300
; $640A8-$655A7: BOB graphics: 8 frames of 672 bytes (Def_Bug)
Gfx_Bug:
                incbin  "level1_b_4d300.bin",$16DA8,$1500
; $655A8-$67017: BOB graphics: 3 frames of 2256 bytes (Def_Scant)
Gfx_Scant:
                incbin  "level1_b_4d300.bin",$182A8,$1A70
; $67018-$67617: BOB graphics: 2 frames of 768 bytes (Def_ScantBeam)
Gfx_ScantBeam:
                incbin  "level1_b_4d300.bin",$19D18,$600
; $67618-$6A6D7: BOB graphics: 15 frames of 832 bytes (Def_PStaff)
Gfx_PStaff:
                incbin  "level1_b_4d300.bin",$1A318,$30C0
; $6A6D8-$6B3D7: BOB graphics: 16 frames of 208 bytes (Def_PStaffMissile)
Gfx_PStaffMissile:
                incbin  "level1_b_4d300.bin",$1D3D8,$D00
; $6B3D8-$6DAD7: BOB graphics: 12 frames of 832 bytes (Def_Bink)
Gfx_Bink:
                incbin  "level1_b_4d300.bin",$1E0D8,$2700
; $6DAD8-$6EE57: BOB graphics: 6 frames of 832 bytes (Def_Cancer)
Gfx_Cancer:
                incbin  "level1_b_4d300.bin",$207D8,$1380
; $6EE58-$727B7: BOB graphics: 17 frames of 864 bytes (Def_Shell)
Gfx_Shell:
                incbin  "level1_b_4d300.bin",$21B58,$3960
; $727B8-$76027: BOB graphics: 7 frames of 2064 bytes (Def_Tabrok)
Gfx_Tabrok:
                incbin  "level1_b_4d300.bin",$254B8,$3870
; $76028-$760B7: BOB graphics: 1 frames of 144 bytes (Def_TabrokMissile)
Gfx_TabrokMissile:
                incbin  "level1_b_4d300.bin",$28D28,$90
; $760B8-$76FB7: BOB graphics: 16 frames of 240 bytes (Def_TabrokHomer)
Gfx_TabrokHomer:
                incbin  "level1_b_4d300.bin",$28DB8,$F00
; $76FB8-$784B7: BOB graphics: 8 frames of 672 bytes (Def_DobkeratopsShot)
Gfx_DobkeratopsShot:
                incbin  "level1_b_4d300.bin",$29CB8,$1500
; $784B8-$78AB7: BOB graphics: 6 frames of 256 bytes (Def_DobkeratopsTail)
Gfx_DobkeratopsTail:
                incbin  "level1_b_4d300.bin",$2B1B8,$600
; $78AB8-$78FD7: table read by the level code
Tbl_78AB8:
                incbin  "level1_b_4d300.bin",$2B7B8,$520
; $78FD8-$78FFA: table read by the level code
Tbl_78FD8:
                incbin  "level1_b_4d300.bin",$2BCD8,$23
; $78FFB-$79041: table read by the level code
Tbl_78FFB:
                incbin  "level1_b_4d300.bin",$2BCFB,$47
; $79042-$79088: table read by the level code
Tbl_79042:
                incbin  "level1_b_4d300.bin",$2BD42,$47
; $79089-$790CF: table read by the level code
Tbl_79089:
                incbin  "level1_b_4d300.bin",$2BD89,$47
; $790D0-$7912D: table read by the level code
Tbl_790D0:
                incbin  "level1_b_4d300.bin",$2BDD0,$5E
; $7912E-$7918B: table read by the level code
Tbl_7912E:
                incbin  "level1_b_4d300.bin",$2BE2E,$5E
; $7918C-$791E9: table read by the level code
Tbl_7918C:
                incbin  "level1_b_4d300.bin",$2BE8C,$5E
; $791EA-$79236: table read by the level code
Tbl_791EA:
                incbin  "level1_b_4d300.bin",$2BEEA,$4D
; $79237-$79283: table read by the level code
Tbl_79237:
                incbin  "level1_b_4d300.bin",$2BF37,$4D
; $79284-$792D0: table read by the level code
Tbl_79284:
                incbin  "level1_b_4d300.bin",$2BF84,$4D
; $792D1-$79524: table read by the level code
Tbl_792D1:
                incbin  "level1_b_4d300.bin",$2BFD1,$254
; $79525-$79571: table read by the level code
Tbl_79525:
                incbin  "level1_b_4d300.bin",$2C225,$4D
; $79572-$795BE: table read by the level code
Tbl_79572:
                incbin  "level1_b_4d300.bin",$2C272,$4D
; $795BF-$79606: table read by the level code
Tbl_795BF:
                incbin  "level1_b_4d300.bin",$2C2BF,$48
; $79607-$7965A: table read by the level code
Tbl_79607:
                incbin  "level1_b_4d300.bin",$2C307,$54
LvEnd:
