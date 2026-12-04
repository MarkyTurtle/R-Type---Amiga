;==============================================================================
; R-Type (Amiga) - level 4 data (level part B)
; Loaded to $4D300 ($4D300-$6EA69); files/level4_b_4d300.bin, byte for byte.
;
; Data, and the level's music player, which only uses PC-relative addresses: so
; the file is here in labelled pieces (incbin), split at every place level A
; points to.  Level A (level4.s) refers to it by these labels, so A and B can be
; assembled together at any address.  Blocks (docs/levelb_layout.txt):
;
; first written by tools/gen_levelb.py; the source of truth from then on.
;==============================================================================
                ifnd    LEVEL_AB
                org     $4D300
                endc

; $4D300-$50EFF: tiles 0-119 (used by the map)
LvTiles:
                incbin  "level4_b_4d300.bin",$0,$3C00
; $50F00-$52077: map 172x13
LvMap:
                incbin  "level4_b_4d300.bin",$3C00,$1178
; $52078-$53FB5: music player: code, variables, songs, patterns (PC-relative)
; The level's music player: the shared player's code (src/shared.s,
; JinglePlayer: the commands, the rows, the slides and the fade are
; described there) with this level's songs.  d1/d3 start a tune on channels
; 0-1 (MusLevelTune; MusBossTune, looping from MusBossLoop), d4 a jingle on
; all four (MusStageClear, MusGameOver).  Patterns are 24 rows ($62
; bytes, MusPatterns).
; Written from the incbin by tools/gen_music.py (names and comments lined up
; with the shared player's); the source of truth from then on.
LvMusic:
                movem.l a0-a3,-(a7)     ; save the work registers
                lea.l   MusState(pc),a0 ; song row pointer, pattern row pointer
                movem.l (a0)+,a1-a2     ; a1 = song row, a2 = pattern row (as the last call left them)
                tst.w   d4              ; d4 = n << 8 | $FF: start, played once
                beq.b   Mus_520D6       ; (no d4 command: to the d3 commands)
                moveq   #$0,d0          ; d0 = the low byte of d4: $FF = start,
                move.b  d4,d0           ; other values = stop
                lsr.w   #$8,d4          ; d4 = the song number
                cmpi.b  #$ff,d0         ; $FF?
                bne.b   Mus_520BE       ; other d4: stop
                cmpi.b  #$1,d4          ; jingle 1 (d4 = 1):
                bne.b   Mus_520A0       ; (not song 1)
                lea.l   MusStageClear(pc),a0 ; the stage-clear jingle
                bra.b   Mus_520A4
Mus_520A0:
                lea.l   MusGameOver(pc),a0 ; the game-over jingle (also any other number)
Mus_520A4:
                move.l  a0,d0           ; the song:
                lea.l   MusSongPos(pc),a0 ; its current row
                lea.l   MusSongStart(pc),a1 ; and where a loop restarts
                move.l  d0,(a0)
                move.l  d0,(a1)
                lea.l   MusPlayOnce(pc),a0 ; play once
                move.w  #$1,(a0)        ; (1: play once)
                bra.w   MusStart4Ch     ; start it on four channels
Mus_520BE:
                bsr.w   MusStop         ; stop: step the channels off
                moveq   #$0,d4          ; d4 = 0: playing on
                lea.l   MusSongEnded(pc),a0 ; ended:
                cmpi.w  #$1,(a0)        ; (ended?)
                bne.w   MusExit         ; not yet: done
                moveq   #$ff,d4         ; d4 = -1 and silence
                bra.w   MusSilence      ; stop the sound
Mus_520D6:
                moveq   #$0,d0          ; (no d3 command: nothing to do,
                tst.b   d3              ; d3 = $FF: start on channels 0-1
                beq.w   MusExit         ;  d0 = 0 back)
                move.w  d3,d0           ; d3: $FF = start on channels 0-1,
                cmpi.b  #$ff,d0         ; 1 or 2 = fade
                bne.b   Mus_52120
                tst.w   d1              ; d1: 0 = the level tune, 1 = the boss tune
                bne.b   Mus_520FC       ; (d1 = 1: the other song)
                lea.l   MusLevelTune(pc),a0 ; the level tune
                move.l  a0,d0           ; the song:
                lea.l   MusSongStart(pc),a0 ; where a loop restarts
                move.l  d0,(a0)
                lea.l   MusLevelTune(pc),a0 ; the level tune
                bra.b   Mus_5210C
Mus_520FC:
                lea.l   MusBossLoop(pc),a0 ; the boss tune's loop point
                move.l  a0,d0
                lea.l   MusSongStart(pc),a0 ; where a loop restarts
                move.l  d0,(a0)
                lea.l   MusBossTune(pc),a0 ; the boss tune (its first rows play once)
Mus_5210C:
                move.l  a0,d0
                lea.l   MusSongPos(pc),a0 ; the current row
                move.l  d0,(a0)
                lea.l   MusPlayOnce(pc),a0 ; loop it
                move.w  #$0,(a0)        ; (0: loop)
                bra.w   MusStart2Ch     ; start it on channels 0-1
Mus_52120:
                cmpi.b  #$1,d0          ; d3 = 1 / 2: fade
                beq.b   Mus_52130
                cmpi.b  #$2,d0
                beq.b   Mus_52138
                bra.w   MusExit         ; other values: nothing
Mus_52130:
                lea.l   MusFadeCount(pc),a0 ; start fading (FadeCount = $3F marks it)
                move.w  #$3f,(a0)       ; (FadeCount = $3F: fading)
Mus_52138:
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
                bne.b   Mus_5219A       ; (d1 = 1: the other song)
                lea.l   MusLevelTune(pc),a0 ; the level tune
                bra.b   Mus_5219E
Mus_5219A:
                lea.l   MusBossTune(pc),a0 ; the boss tune (its first rows play once)
Mus_5219E:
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
Mus_5228E:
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
                lea.l   LvMusicSamples+$40(pc),a0 ; Amiga period
                move.w  (a0,d1.l),d1    ; d1 = the note's period
                moveq   #$0,d3
                exg.l   d2,d3           ; d3 = the note as it is
                bclr.l  #$7,d3          ; bit 7 of the note: slide
                beq.b   Mus_522F0       ; (not a slide: the period as it is)
                lea.l   MusLastPeriods(pc),a0 ; from the channel's last period
                move.w  d4,d2           ; channel number,
                asl.w   #$1,d2          ; x 2:
                move.w  (a0,d2.l),d2    ; d2 = the channel's last period
                btst.b  #$7,$3(a2,d0.l) ; row flags bit 7: up or down
                beq.b   Mus_522EA       ; (clear: down)
                add.w   d2,d3           ; up: last period + the step
                bra.b   Mus_522EE
Mus_522EA:
                sub.w   d3,d2           ; down: last period - the step
                exg.l   d3,d2
Mus_522EE:
                move.w  d3,d1           ; d1 = the slid period
Mus_522F0:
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
                bgt.b   Mus_5231C       ; yes: volume - fade
                move.w  #$1,d2          ; at least 1
                bra.b   Mus_5231E
Mus_5231C:
                sub.w   d0,d2
Mus_5231E:
                move.w  d2,$8(a3)       ; AUDxVOL
                adda.w  #$10,a3         ; next Paula channel
                addq.w  #$2,a1          ; next song row entry
                move.w  MusChannelBit(pc),d0 ; this channel's DMA bit
                lea.l   MusDmaOffMask(pc),a0
                btst.l  #$0,d1          ; flags bit 0 clear:
                bne.b   Mus_52338       ; (set: keep playing)
                add.w   d0,(a0)         ; retrigger this channel next row
Mus_52338:
                asl.w   #$1,d0          ; next channel's DMA bit
                move.w  d0,-$2(a0)      ; (ChannelBit)
                dbra    d4,Mus_5228E    ; the next channel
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
                dc.b    $3A,$14,$42,$19
                dc.b    $3D,$14,$43,$19
                dc.b    $3B,$0C,$42,$15
                dc.b    $3C,$1C,$43,$17
                dc.b    $40,$13,$42,$19
                dc.b    $3F,$17,$43,$19
                dc.b    $3C,$17,$42,$1C
                dc.b    $3E,$00,$43,$1B
                dc.b    $3A,$14,$42,$19
                dc.b    $3D,$14,$43,$19
                dc.b    $3B,$0C,$42,$15
                dc.b    $3C,$1C,$43,$17
                dc.b    $40,$13,$42,$19
                dc.b    $3F,$17,$43,$19
                dc.b    $3C,$17,$42,$1C
                dc.b    $3E,$00,$43,$1B
                dc.b    $41,$0C,$44,$0C
                dc.b    $46,$17,$45,$0C
                dc.b    $41,$0C,$44,$0C
                dc.b    $46,$17,$45,$0C
                dc.b    $3C,$10,$42,$15
                dc.b    $3C,$12,$43,$17
                dc.b    $3A,$19,$42,$19
                dc.b    $3D,$19,$43,$19
                dc.b    $FF,$FF
MusBossTune:
                dc.b    $08,$00,$01,$00
                dc.b    $09,$00,$02,$00
                dc.b    $0A,$00,$03,$00
                dc.b    $0B,$00,$04,$00
                dc.b    $0C,$00,$05,$00
                dc.b    $0E,$00,$15,$25
MusBossLoop:
                dc.b    $0F,$12,$11,$0C
                dc.b    $0F,$11,$12,$0C
                dc.b    $0F,$12,$11,$0C
                dc.b    $0F,$11,$13,$0C
                dc.b    $0F,$12,$11,$0C
                dc.b    $0F,$11,$12,$0C
                dc.b    $0F,$12,$11,$0C
                dc.b    $0F,$11,$13,$0C
                dc.b    $0F,$12,$14,$0C
                dc.b    $0F,$0F,$07,$1B
                dc.b    $0F,$10,$14,$0A
                dc.b    $0F,$0D,$07,$19
                dc.b    $10,$12,$13,$0C
                dc.b    $10,$14,$13,$0F
                dc.b    $10,$16,$13,$12
                dc.b    $10,$18,$13,$15
                dc.b    $FF,$FF
MusStageClear:
                dc.b    $16,$00,$1C,$00,$26,$0C,$26,$00
                dc.b    $17,$00,$1D,$00,$26,$0C,$26,$00
                dc.b    $18,$00,$1E,$00,$26,$0E,$26,$02
                dc.b    $19,$00,$1F,$00,$26,$0E,$26,$02
                dc.b    $1A,$00,$20,$00,$27,$0C,$27,$00
                dc.b    $1B,$00,$21,$00,$27,$0C,$27,$00
                dc.b    $24,$00,$22,$00,$28,$0C,$28,$13
                dc.b    $25,$00,$23,$00,$29,$0C,$29,$13
                dc.b    $FF,$FF
MusGameOver:
                dc.b    $2A,$0C,$2E,$0C,$32,$0C,$36,$18
                dc.b    $2B,$0C,$2F,$0C,$33,$0C,$37,$18
                dc.b    $2C,$0C,$30,$0C,$34,$0C,$38,$18
                dc.b    $2D,$00,$31,$00,$35,$0C,$39,$18
                dc.b    $FF,$FF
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
; pattern 2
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
; pattern 3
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
; pattern 4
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
; pattern 5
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
; pattern 6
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
; pattern 7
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
; pattern 8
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
; pattern 9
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
; pattern 10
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
; pattern 11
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
; pattern 12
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
; pattern 13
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
; pattern 14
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
; pattern 15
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
; pattern 16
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
; pattern 17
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
; pattern 18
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
; pattern 19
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
; pattern 20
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
; pattern 21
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
; pattern 22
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
; pattern 23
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
; pattern 24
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
; pattern 25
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
; pattern 26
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
; pattern 27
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
; pattern 28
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
; pattern 29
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
; pattern 30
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
; pattern 31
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
; pattern 32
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
; pattern 33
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
; pattern 34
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
; pattern 35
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
; pattern 36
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
; pattern 37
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
; pattern 38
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
; pattern 39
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
; pattern 40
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
; pattern 41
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
; pattern 42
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
; pattern 43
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
; pattern 44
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
; pattern 45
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
; pattern 46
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
; pattern 47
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
; pattern 48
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
; pattern 49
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
; pattern 50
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
; pattern 51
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
; pattern 52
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
; pattern 53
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
; pattern 54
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
; pattern 55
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
; pattern 56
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
; pattern 57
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
; pattern 58
                dc.b    $06,$00,$2C,$01
                dc.b    $06,$00,$2C,$01
                dc.b    $06,$00,$2C,$01
                dc.b    $06,$00,$2C,$01
                dc.b    $06,$00,$2C,$01
                dc.b    $06,$00,$2C,$01
                dc.b    $06,$00,$2C,$01
                dc.b    $06,$00,$2C,$01
                dc.b    $06,$00,$2C,$01
                dc.b    $06,$00,$2C,$01
                dc.b    $06,$00,$2C,$01
                dc.b    $06,$00,$2C,$01
                dc.b    $06,$00,$2C,$01
                dc.b    $06,$00,$2C,$01
                dc.b    $06,$00,$2C,$01
                dc.b    $06,$81,$2C,$01
                dc.b    $06,$81,$2C,$81
                dc.b    $06,$81,$2C,$81
                dc.b    $06,$81,$2C,$01
                dc.b    $06,$81,$2C,$01
                dc.b    $06,$81,$2C,$81
                dc.b    $06,$81,$2C,$81
                dc.b    $06,$81,$2C,$01
                dc.b    $06,$81,$2C,$01
                dc.b    $FF,$FF
; pattern 59
                dc.b    $06,$0B,$2C,$01
                dc.b    $06,$0B,$22,$01
                dc.b    $06,$0B,$18,$01
                dc.b    $06,$0D,$2C,$01
                dc.b    $06,$0D,$2C,$01
                dc.b    $06,$0D,$2C,$01
                dc.b    $06,$0D,$2C,$01
                dc.b    $06,$0D,$2C,$01
                dc.b    $06,$0D,$2C,$01
                dc.b    $06,$0D,$2C,$01
                dc.b    $06,$0D,$2C,$01
                dc.b    $06,$0D,$2C,$01
                dc.b    $06,$0D,$2C,$01
                dc.b    $06,$0D,$2C,$01
                dc.b    $06,$0D,$2C,$01
                dc.b    $06,$81,$2C,$01
                dc.b    $06,$81,$2C,$81
                dc.b    $06,$81,$2C,$81
                dc.b    $06,$81,$2C,$01
                dc.b    $06,$81,$2C,$01
                dc.b    $06,$81,$2C,$81
                dc.b    $06,$81,$2C,$81
                dc.b    $06,$81,$22,$01
                dc.b    $06,$81,$18,$01
                dc.b    $FF,$FF
; pattern 60
                dc.b    $06,$00,$2C,$01
                dc.b    $06,$00,$2C,$01
                dc.b    $06,$00,$2C,$01
                dc.b    $06,$81,$2C,$01
                dc.b    $06,$81,$2C,$81
                dc.b    $06,$81,$2C,$81
                dc.b    $06,$81,$2C,$01
                dc.b    $06,$81,$2C,$01
                dc.b    $06,$81,$2C,$81
                dc.b    $06,$81,$2C,$81
                dc.b    $06,$81,$2C,$01
                dc.b    $06,$81,$2C,$01
                dc.b    $06,$81,$2C,$81
                dc.b    $06,$81,$2C,$81
                dc.b    $06,$81,$2C,$01
                dc.b    $06,$81,$2C,$01
                dc.b    $06,$81,$2C,$81
                dc.b    $06,$81,$2C,$81
                dc.b    $06,$81,$2C,$01
                dc.b    $06,$81,$2C,$01
                dc.b    $06,$81,$2C,$81
                dc.b    $06,$81,$22,$81
                dc.b    $06,$81,$18,$01
                dc.b    $06,$81,$0E,$01
                dc.b    $FF,$FF
; pattern 61
                dc.b    $06,$81,$2C,$81
                dc.b    $06,$81,$2C,$81
                dc.b    $06,$81,$2C,$01
                dc.b    $06,$81,$2C,$01
                dc.b    $06,$81,$2A,$81
                dc.b    $06,$81,$28,$81
                dc.b    $06,$81,$26,$01
                dc.b    $06,$81,$24,$01
                dc.b    $06,$81,$22,$81
                dc.b    $06,$81,$20,$81
                dc.b    $06,$81,$1E,$01
                dc.b    $06,$81,$1C,$01
                dc.b    $06,$81,$1A,$81
                dc.b    $06,$81,$18,$81
                dc.b    $06,$81,$16,$01
                dc.b    $06,$81,$14,$01
                dc.b    $06,$81,$12,$81
                dc.b    $06,$81,$10,$81
                dc.b    $06,$81,$0E,$01
                dc.b    $06,$81,$0C,$01
                dc.b    $06,$81,$0A,$81
                dc.b    $06,$81,$08,$81
                dc.b    $06,$81,$06,$01
                dc.b    $06,$81,$04,$01
                dc.b    $FF,$FF
; pattern 62
                dc.b    $06,$16,$2C,$01
                dc.b    $06,$16,$2C,$01
                dc.b    $06,$16,$2C,$01
                dc.b    $06,$16,$2C,$01
                dc.b    $06,$16,$2C,$01
                dc.b    $06,$16,$2C,$01
                dc.b    $06,$16,$2C,$01
                dc.b    $06,$16,$2C,$01
                dc.b    $06,$16,$2C,$01
                dc.b    $06,$16,$2C,$01
                dc.b    $06,$16,$22,$01
                dc.b    $06,$16,$18,$01
                dc.b    $06,$15,$2C,$01
                dc.b    $06,$15,$2C,$01
                dc.b    $06,$15,$2C,$01
                dc.b    $06,$15,$2C,$01
                dc.b    $06,$15,$2C,$01
                dc.b    $06,$15,$2C,$01
                dc.b    $06,$15,$2C,$01
                dc.b    $06,$15,$2C,$01
                dc.b    $06,$15,$2C,$01
                dc.b    $06,$15,$2C,$01
                dc.b    $06,$15,$22,$01
                dc.b    $06,$15,$18,$01
                dc.b    $FF,$FF
; pattern 63
                dc.b    $06,$81,$2C,$81
                dc.b    $06,$81,$2C,$81
                dc.b    $06,$81,$2C,$01
                dc.b    $06,$81,$2C,$01
                dc.b    $06,$81,$2A,$81
                dc.b    $06,$81,$28,$81
                dc.b    $06,$81,$26,$01
                dc.b    $06,$81,$24,$01
                dc.b    $06,$81,$22,$81
                dc.b    $06,$81,$20,$81
                dc.b    $06,$81,$1E,$01
                dc.b    $06,$81,$1C,$01
                dc.b    $06,$81,$1A,$81
                dc.b    $06,$81,$18,$81
                dc.b    $06,$81,$16,$01
                dc.b    $06,$81,$14,$01
                dc.b    $06,$81,$12,$81
                dc.b    $06,$81,$10,$81
                dc.b    $06,$81,$0E,$01
                dc.b    $06,$81,$0C,$01
                dc.b    $06,$81,$0A,$81
                dc.b    $06,$81,$08,$81
                dc.b    $06,$81,$06,$01
                dc.b    $06,$81,$04,$01
                dc.b    $FF,$FF
; pattern 64
                dc.b    $06,$0B,$2C,$01
                dc.b    $06,$0B,$22,$01
                dc.b    $06,$0B,$18,$01
                dc.b    $06,$0D,$2C,$01
                dc.b    $06,$0D,$2C,$01
                dc.b    $06,$0D,$2C,$01
                dc.b    $06,$0D,$2C,$01
                dc.b    $06,$0D,$2C,$01
                dc.b    $06,$0D,$2C,$01
                dc.b    $06,$0D,$2C,$01
                dc.b    $06,$0D,$2C,$01
                dc.b    $06,$0D,$2C,$01
                dc.b    $06,$0D,$2C,$01
                dc.b    $06,$0D,$2C,$01
                dc.b    $06,$0D,$2C,$01
                dc.b    $06,$81,$2C,$01
                dc.b    $06,$81,$2C,$81
                dc.b    $06,$81,$2C,$81
                dc.b    $06,$81,$2C,$01
                dc.b    $06,$81,$2C,$01
                dc.b    $06,$81,$2C,$81
                dc.b    $06,$81,$2C,$81
                dc.b    $06,$81,$2C,$01
                dc.b    $06,$81,$2C,$01
                dc.b    $FF,$FF
; pattern 65
                dc.b    $06,$0D,$2C,$01
                dc.b    $06,$0D,$22,$01
                dc.b    $06,$0D,$18,$01
                dc.b    $06,$0D,$2C,$01
                dc.b    $06,$0D,$22,$01
                dc.b    $06,$0D,$18,$01
                dc.b    $06,$0B,$2C,$01
                dc.b    $06,$0B,$22,$01
                dc.b    $06,$0B,$18,$01
                dc.b    $06,$0B,$0E,$01
                dc.b    $06,$0B,$04,$01
                dc.b    $06,$0B,$04,$01
                dc.b    $06,$0B,$04,$01
                dc.b    $06,$0B,$04,$01
                dc.b    $06,$0B,$04,$01
                dc.b    $06,$0B,$04,$01
                dc.b    $06,$0B,$04,$01
                dc.b    $06,$0B,$04,$01
                dc.b    $06,$0D,$2C,$01
                dc.b    $06,$0D,$22,$01
                dc.b    $06,$0D,$18,$01
                dc.b    $06,$0D,$2C,$01
                dc.b    $06,$0D,$22,$01
                dc.b    $06,$0D,$18,$01
                dc.b    $FF,$FF
; pattern 66
                dc.b    $01,$00,$36,$01
                dc.b    $02,$00,$2C,$01
                dc.b    $02,$00,$2C,$01
                dc.b    $02,$00,$2C,$01
                dc.b    $02,$00,$22,$01
                dc.b    $02,$00,$18,$00
                dc.b    $01,$00,$36,$01
                dc.b    $02,$00,$2C,$01
                dc.b    $02,$00,$2C,$01
                dc.b    $02,$00,$2C,$01
                dc.b    $02,$00,$22,$01
                dc.b    $02,$00,$18,$00
                dc.b    $01,$00,$36,$01
                dc.b    $02,$00,$2C,$01
                dc.b    $02,$00,$2C,$01
                dc.b    $02,$00,$2C,$01
                dc.b    $02,$00,$22,$01
                dc.b    $02,$00,$18,$00
                dc.b    $01,$00,$36,$01
                dc.b    $02,$00,$22,$01
                dc.b    $02,$00,$18,$00
                dc.b    $01,$00,$36,$01
                dc.b    $02,$00,$22,$01
                dc.b    $02,$00,$18,$00
                dc.b    $FF,$FF
; pattern 67
                dc.b    $01,$00,$36,$01
                dc.b    $02,$00,$22,$01
                dc.b    $02,$00,$18,$00
                dc.b    $01,$00,$36,$01
                dc.b    $02,$00,$22,$01
                dc.b    $02,$00,$18,$00
                dc.b    $01,$00,$36,$01
                dc.b    $02,$00,$2C,$01
                dc.b    $02,$00,$2C,$01
                dc.b    $02,$00,$2C,$01
                dc.b    $02,$00,$22,$01
                dc.b    $02,$00,$18,$00
                dc.b    $01,$00,$36,$01
                dc.b    $02,$00,$2C,$01
                dc.b    $02,$00,$2C,$01
                dc.b    $02,$00,$2C,$01
                dc.b    $02,$00,$22,$01
                dc.b    $02,$00,$18,$00
                dc.b    $01,$00,$36,$01
                dc.b    $02,$00,$2C,$01
                dc.b    $02,$00,$2C,$01
                dc.b    $02,$00,$2C,$01
                dc.b    $02,$00,$22,$01
                dc.b    $02,$00,$18,$00
                dc.b    $FF,$FF
; pattern 68
                dc.b    $01,$19,$36,$01
                dc.b    $02,$19,$22,$01
                dc.b    $02,$19,$18,$00
                dc.b    $01,$17,$36,$01
                dc.b    $02,$17,$22,$01
                dc.b    $02,$17,$18,$00
                dc.b    $01,$14,$36,$01
                dc.b    $02,$14,$22,$01
                dc.b    $02,$14,$18,$00
                dc.b    $01,$12,$36,$01
                dc.b    $02,$12,$22,$01
                dc.b    $02,$12,$18,$00
                dc.b    $01,$17,$36,$01
                dc.b    $02,$17,$22,$01
                dc.b    $02,$17,$18,$00
                dc.b    $01,$14,$36,$01
                dc.b    $02,$14,$22,$01
                dc.b    $02,$14,$18,$00
                dc.b    $01,$10,$36,$01
                dc.b    $02,$10,$22,$01
                dc.b    $02,$10,$18,$00
                dc.b    $01,$0D,$36,$01
                dc.b    $02,$0D,$22,$01
                dc.b    $02,$0D,$18,$00
                dc.b    $FF,$FF
; pattern 69
                dc.b    $01,$14,$36,$01
                dc.b    $02,$14,$22,$01
                dc.b    $02,$14,$18,$00
                dc.b    $01,$10,$36,$01
                dc.b    $02,$10,$22,$01
                dc.b    $02,$10,$18,$00
                dc.b    $01,$0D,$36,$01
                dc.b    $02,$0D,$22,$01
                dc.b    $02,$0D,$18,$00
                dc.b    $01,$0B,$36,$01
                dc.b    $02,$0B,$22,$01
                dc.b    $02,$0B,$18,$00
                dc.b    $01,$14,$36,$01
                dc.b    $02,$14,$22,$01
                dc.b    $02,$14,$18,$00
                dc.b    $01,$0B,$36,$01
                dc.b    $02,$0B,$22,$01
                dc.b    $02,$0B,$18,$00
                dc.b    $01,$0C,$36,$01
                dc.b    $02,$0C,$22,$01
                dc.b    $02,$0C,$18,$00
                dc.b    $01,$0D,$36,$01
                dc.b    $02,$0D,$22,$01
                dc.b    $02,$0D,$18,$00
                dc.b    $FF,$FF
; pattern 70
                dc.b    $06,$00,$2C,$01
                dc.b    $06,$00,$2C,$01
                dc.b    $06,$00,$2C,$01
                dc.b    $06,$81,$2C,$01
                dc.b    $06,$81,$2C,$81
                dc.b    $06,$81,$2C,$81
                dc.b    $06,$81,$2C,$01
                dc.b    $06,$81,$2C,$01
                dc.b    $06,$81,$2C,$81
                dc.b    $06,$81,$2C,$81
                dc.b    $06,$81,$2C,$01
                dc.b    $06,$81,$2C,$01
                dc.b    $06,$81,$22,$81
                dc.b    $06,$81,$18,$81
                dc.b    $06,$81,$0E,$01
                dc.b    $06,$81,$04,$01
                dc.b    $06,$81,$04,$81
                dc.b    $06,$81,$04,$81
                dc.b    $06,$81,$04,$01
                dc.b    $06,$81,$04,$01
                dc.b    $06,$81,$04,$81
                dc.b    $06,$81,$04,$81
                dc.b    $06,$81,$04,$01
                dc.b    $06,$81,$04,$01
                dc.b    $FF,$FF
; $53FB6-$5404B: sample table (8), period table
LvMusicSamples:
                incbin  "level4_b_4d300.bin",$6CB6,$96
; $5404C-$55377: 8 samples
LvMusicSampleData:
                incbin  "level4_b_4d300.bin",$6D4C,$132C
; $55378-$56677: BOB graphics: 8 frames of 608 bytes (Def_PataPata)
Gfx_PataPata:
                incbin  "level4_b_4d300.bin",$8078,$1300
; $56678-$57B77: BOB graphics: 8 frames of 672 bytes (Def_Bug)
Gfx_Bug:
                incbin  "level4_b_4d300.bin",$9378,$1500
; $57B78-$5AC37: BOB graphics: 15 frames of 832 bytes (Def_PStaff)
Gfx_PStaff:
                incbin  "level4_b_4d300.bin",$A878,$30C0
; $5AC38-$5B937: BOB graphics: 16 frames of 208 bytes (Def_PStaffMissile)
Gfx_PStaffMissile:
                incbin  "level4_b_4d300.bin",$D938,$D00
; $5B938-$5E037: BOB graphics: 12 frames of 832 bytes (Def_Bink)
Gfx_Bink:
                incbin  "level4_b_4d300.bin",$E638,$2700
; $5E038-$5F3B7: BOB graphics: 6 frames of 832 bytes (Def_Cancer)
Gfx_Cancer:
                incbin  "level4_b_4d300.bin",$10D38,$1380
; $5F3B8-$625B7: BOB graphics: 16 frames of 800 bytes (Def_Cytron)
Gfx_Cytron:
                incbin  "level4_b_4d300.bin",$120B8,$3200
; $625B8-$665B7: BOB graphics: 16 frames of 1024 bytes (Def_Geld)
Gfx_Geld:
                incbin  "level4_b_4d300.bin",$152B8,$4000
; $665B8-$68417: BOB graphics: 1 frames of 7776 bytes (Def_CompilerA)
Gfx_CompilerA:
                incbin  "level4_b_4d300.bin",$192B8,$1E60
; $68418-$69D77: BOB graphics: 1 frames of 6496 bytes (Def_CompilerB)
Gfx_CompilerB:
                incbin  "level4_b_4d300.bin",$1B118,$1960
; $69D78-$6B6F7: BOB graphics: 1 frames of 6528 bytes (Def_CompilerC)
Gfx_CompilerC:
                incbin  "level4_b_4d300.bin",$1CA78,$1980
; $6B6F8-$6C697: BOB graphics: 5 frames of 800 bytes (Def_CompilerGun)
Gfx_CompilerGun:
                incbin  "level4_b_4d300.bin",$1E3F8,$FA0
; $6C698-$6C817: BOB graphics: 4 frames of 96 bytes (Def_CompilerLaser)
Gfx_CompilerLaser:
                incbin  "level4_b_4d300.bin",$1F398,$180
; $6C818-$6C83A: table read by the level code
Tbl_6C818:
                incbin  "level4_b_4d300.bin",$1F518,$23
; $6C83B-$6C898: table read by the level code
Tbl_6C83B:
                incbin  "level4_b_4d300.bin",$1F53B,$5E
; $6C899-$6C8F6: table read by the level code
Tbl_6C899:
                incbin  "level4_b_4d300.bin",$1F599,$5E
; $6C8F7-$6C95C: table read by the level code
Tbl_6C8F7:
                incbin  "level4_b_4d300.bin",$1F5F7,$66
; $6C95D-$6C9A9: table read by the level code
Tbl_6C95D:
                incbin  "level4_b_4d300.bin",$1F65D,$4D
; $6C9AA-$6C9F6: table read by the level code
Tbl_6C9AA:
                incbin  "level4_b_4d300.bin",$1F6AA,$4D
; $6C9F7-$6CA3B: table read by the level code
Tbl_6C9F7:
                incbin  "level4_b_4d300.bin",$1F6F7,$45
; $6CA3C-$6CA87: table read by the level code
Tbl_6CA3C:
                incbin  "level4_b_4d300.bin",$1F73C,$4C
; $6CA88-$6CAD3: table read by the level code
Tbl_6CA88:
                incbin  "level4_b_4d300.bin",$1F788,$4C
; $6CAD4-$6CB1F: table read by the level code
Tbl_6CAD4:
                incbin  "level4_b_4d300.bin",$1F7D4,$4C
; $6CB20-$6CB6C: table read by the level code
Tbl_6CB20:
                incbin  "level4_b_4d300.bin",$1F820,$4D
; $6CB6D-$6CBB9: table read by the level code
Tbl_6CB6D:
                incbin  "level4_b_4d300.bin",$1F86D,$4D
; $6CBBA-$6CC06: table read by the level code
Tbl_6CBBA:
                incbin  "level4_b_4d300.bin",$1F8BA,$4D
; $6CC07-$6CC56: table read by the level code
Tbl_6CC07:
                incbin  "level4_b_4d300.bin",$1F907,$50
; $6CC57-$6CCA6: table read by the level code
Tbl_6CC57:
                incbin  "level4_b_4d300.bin",$1F957,$50
; $6CCA7-$6CCF6: table read by the level code
Tbl_6CCA7:
                incbin  "level4_b_4d300.bin",$1F9A7,$50
; $6CCF7-$6CD25: table read by the level code
Tbl_6CCF7:
                incbin  "level4_b_4d300.bin",$1F9F7,$2F
; $6CD26-$6CD54: table read by the level code
Tbl_6CD26:
                incbin  "level4_b_4d300.bin",$1FA26,$2F
; $6CD55-$6CD83: table read by the level code
Tbl_6CD55:
                incbin  "level4_b_4d300.bin",$1FA55,$2F
; $6CD84-$6CDD8: table read by the level code
Tbl_6CD84:
                incbin  "level4_b_4d300.bin",$1FA84,$55
; $6CDD9-$6CE2D: table read by the level code
Tbl_6CDD9:
                incbin  "level4_b_4d300.bin",$1FAD9,$55
; $6CE2E-$6CE82: table read by the level code
Tbl_6CE2E:
                incbin  "level4_b_4d300.bin",$1FB2E,$55
; $6CE83-$6CEB4: table read by the level code
Tbl_6CE83:
                incbin  "level4_b_4d300.bin",$1FB83,$32
; $6CEB5-$6CEE6: table read by the level code
Tbl_6CEB5:
                incbin  "level4_b_4d300.bin",$1FBB5,$32
; $6CEE7-$6CF18: table read by the level code
Tbl_6CEE7:
                incbin  "level4_b_4d300.bin",$1FBE7,$32
; $6CF19-$6CF4B: table read by the level code
Tbl_6CF19:
                incbin  "level4_b_4d300.bin",$1FC19,$33
; $6CF4C-$6CF7E: table read by the level code
Tbl_6CF4C:
                incbin  "level4_b_4d300.bin",$1FC4C,$33
; $6CF7F-$6CFB1: table read by the level code
Tbl_6CF7F:
                incbin  "level4_b_4d300.bin",$1FC7F,$33
; $6CFB2-$6EA69: table read by the level code
Tbl_6CFB2:
                incbin  "level4_b_4d300.bin",$1FCB2,$1AB8
LvEnd:                                  ; LevelInit copies the map here
