;==============================================================================
; R-Type (Amiga) - level 7 data (level part B)
; Loaded to $4D300 ($4D300-$7108E); files/level7_b_4d300.bin, byte for byte.
;
; Data, and the level's music player, which only uses PC-relative addresses: so
; the file is here in labelled pieces (incbin), split at every place level A
; points to.  Level A (level7.s) refers to it by these labels, so A and B can be
; assembled together at any address.  Blocks (docs/levelb_layout.txt):
;
; first written by tools/gen_levelb.py; the source of truth from then on.
;==============================================================================
                ifnd    LEVEL_AB
                org     $4D300
                endc

; $4D300-$56FFF: tiles 0-313 (used by the map)
LvTiles:
                incbin  "level7_b_4d300.bin",$0,$9D00
; $57000-$572FF: tiles 314-319, never shown: the map uses tiles up to 313; the chute and Collapse blocks up to 291
                ifnd    LEVEL_TRIM              ; (the enhanced build leaves them out)
                incbin  "level7_b_4d300.bin",$9D00,$300
                endc
; $57300-$582A3: map 154x13
LvMap:
                incbin  "level7_b_4d300.bin",$A000,$FA4
; $582A4-$5A913: music player: code, variables, songs, patterns (PC-relative)
; The level's music player: the shared player's code (src/shared.s,
; JinglePlayer: the commands, the rows, the slides and the fade are
; described there) with a pattern table and size for each song
; (MusPatternBase, MusPatternSize): the level tune's patterns are 16 rows
; ($42 bytes, MusTunePatterns), the boss tune's and the jingles' 24 rows
; ($62, MusPatterns).  d1/d3 start a tune on channels 0-1 (MusLevelTune;
; MusBossTune, looping from MusBossLoop), d4 a jingle on all four
; (MusStageClear, MusGameOver).
; Written from the incbin by tools/gen_music.py (names and comments lined up
; with the shared player's); the source of truth from then on.
LvMusic:
                movem.l a0-a3,-(a7)     ; save the work registers
                lea.l   MusState(pc),a0 ; song row pointer, pattern row pointer
                movem.l (a0)+,a1-a2     ; a1 = song row, a2 = pattern row (as the last call left them)
                tst.w   d4
                beq.b   Mus_58316
                lea.l   MusPatterns(pc),a0 ; the 24-row patterns (the boss tune, the jingles)
                move.l  a0,d0
                lea.l   MusPatternBase(pc),a0 ; the song's pattern table
                move.l  d0,(a0)
                lea.l   MusPatternSize(pc),a0 ; the size of a pattern in this song:
                move.w  #$62,(a0)       ; 24 rows: $62 bytes
                moveq   #$0,d0          ; d0 = the low byte of d4: $FF = start,
                move.b  d4,d0           ; other values = stop
                lsr.w   #$8,d4          ; d4 = the song number
                cmpi.b  #$ff,d0         ; $FF?
                bne.b   Mus_582FE       ; other d4: stop
                cmpi.b  #$1,d4          ; jingle 1 (d4 = 1):
                bne.b   Mus_582E0       ; (not song 1)
                lea.l   MusStageClear(pc),a0 ; the stage-clear jingle
                bra.b   Mus_582E4
Mus_582E0:
                lea.l   MusGameOver(pc),a0 ; the game-over jingle (also any other number)
Mus_582E4:
                move.l  a0,d0           ; the song:
                lea.l   MusSongPos(pc),a0 ; its current row
                lea.l   MusSongStart(pc),a1 ; and where a loop restarts
                move.l  d0,(a0)
                move.l  d0,(a1)
                lea.l   MusPlayOnce(pc),a0 ; play once
                move.w  #$1,(a0)        ; (1: play once)
                bra.w   MusStart4Ch     ; start it on four channels
Mus_582FE:
                bsr.w   MusStop         ; stop: step the channels off
                moveq   #$0,d4          ; d4 = 0: playing on
                lea.l   MusSongEnded(pc),a0 ; ended:
                cmpi.w  #$1,(a0)        ; (ended?)
                bne.w   MusExit         ; not yet: done
                moveq   #$ff,d4         ; d4 = -1 and silence
                bra.w   MusSilence      ; stop the sound
Mus_58316:
                moveq   #$0,d0          ; (no d3 command: nothing to do,
                tst.b   d3              ; d3 = $FF: start on channels 0-1
                beq.w   MusExit         ;  d0 = 0 back)
                move.w  d3,d0           ; d3: $FF = start on channels 0-1,
                cmpi.b  #$ff,d0         ; 1 or 2 = fade
                bne.b   Mus_58388
                tst.w   d1              ; d1: 0 = the level tune, 1 = the boss tune
                bne.b   Mus_58350       ; (d1 = 1: the other song)
                lea.l   MusLevelTune(pc),a0 ; the level tune
                move.l  a0,d0           ; the song:
                lea.l   MusSongStart(pc),a0 ; where a loop restarts
                move.l  d0,(a0)
                lea.l   MusPatternSize(pc),a0 ; the size of a pattern in this song:
                move.w  #$42,(a0)       ; 16 rows: $42 bytes
                lea.l   MusTunePatterns(pc),a0 ; the level tune's 16-row patterns
                move.l  a0,d0
                lea.l   MusPatternBase(pc),a0 ; the song's pattern table
                move.l  d0,(a0)
                lea.l   MusLevelTune(pc),a0 ; the level tune
                bra.b   Mus_58374
Mus_58350:
                lea.l   MusBossLoop(pc),a0 ; the boss tune's loop point
                move.l  a0,d0
                lea.l   MusSongStart(pc),a0
                move.l  d0,(a0)
                lea.l   MusPatternSize(pc),a0 ; the size of a pattern in this song:
                move.w  #$62,(a0)       ; 24 rows: $62 bytes
                lea.l   MusPatterns(pc),a0 ; the 24-row patterns (the boss tune, the jingles)
                move.l  a0,d0
                lea.l   MusPatternBase(pc),a0 ; the song's pattern table
                move.l  d0,(a0)
                lea.l   MusBossTune(pc),a0 ; the boss tune (its first rows play once)
Mus_58374:
                move.l  a0,d0
                lea.l   MusSongPos(pc),a0 ; the current row
                move.l  d0,(a0)
                lea.l   MusPlayOnce(pc),a0 ; loop it
                move.w  #$0,(a0)        ; (0: loop)
                bra.w   MusStart2Ch     ; start it on channels 0-1
Mus_58388:
                cmpi.b  #$1,d0          ; d3 = 1 / 2: fade
                beq.b   Mus_58398
                cmpi.b  #$2,d0
                beq.b   Mus_583A0
                bra.w   MusExit         ; other values: nothing
Mus_58398:
                lea.l   MusFadeCount(pc),a0 ; start fading (FadeCount = $3F marks it)
                move.w  #$3f,(a0)       ; (FadeCount = $3F: fading)
Mus_583A0:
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
                bne.b   Mus_58402       ; (d1 = 1: the other song)
                lea.l   MusLevelTune(pc),a0 ; the level tune
                bra.b   Mus_58406
Mus_58402:
                lea.l   MusBossTune(pc),a0 ; the boss tune (its first rows play once)
Mus_58406:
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
MusPatternBase:
                dc.w    $0000,$0000
MusNextRow:
                clr.w   (a0)            ; second frame: the next row
                addq.w  #$4,a2          ; next pattern row (4 bytes)
                suba.w  MusRowBytes(pc),a1
                cmpi.b  #$ff,(a2)       ; pattern end (pattern 0's terminator)?
                bne.b   MusPlayRowA     ; (more of the pattern)
                movea.l MusPatternBase(pc),a2 ; pattern row 0 of the song's pattern table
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
                movea.l MusPatternBase(pc),a2 ; pattern row 0 of the song's pattern table
MusPlayRowA:
                move.w  MusChannelsMinus1(pc),d4 ; channels - 1
                lea.l   MusDmaOffMask(pc),a0 ; no channels to retrigger yet
                clr.w   (a0)
                move.w  #$1,-$2(a0)     ; channel 0's DMA bit
                lea.l   ($dff0a0).l,a3  ; Paula channel 0
Mus_584FA:
                move.b  (a1),d0         ; pattern
                move.b  $1(a1),d3       ; transpose
                lea.l   MusPatternSize(pc),a0 ; the size of a pattern in this song:
                mulu.w  (a0),d0         ; the pattern's offset: its number x the size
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
                beq.b   Mus_5855E       ; (not a slide: the period as it is)
                lea.l   MusLastPeriods(pc),a0 ; from the channel's last period
                move.w  d4,d2           ; channel number,
                asl.w   #$1,d2          ; x 2:
                move.w  (a0,d2.l),d2    ; d2 = the channel's last period
                btst.b  #$7,$3(a2,d0.l) ; row flags bit 7: up or down
                beq.b   Mus_58558       ; (clear: down)
                add.w   d2,d3           ; up: last period + the step
                bra.b   Mus_5855C
Mus_58558:
                sub.w   d3,d2           ; down: last period - the step
                exg.l   d3,d2
Mus_5855C:
                move.w  d3,d1           ; d1 = the slid period
Mus_5855E:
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
                bgt.b   Mus_5858A       ; yes: volume - fade
                move.w  #$1,d2          ; at least 1
                bra.b   Mus_5858C
Mus_5858A:
                sub.w   d0,d2
Mus_5858C:
                move.w  d2,$8(a3)       ; AUDxVOL
                adda.w  #$10,a3         ; next Paula channel
                addq.w  #$2,a1          ; next song row entry
                move.w  MusChannelBit(pc),d0 ; this channel's DMA bit
                lea.l   MusDmaOffMask(pc),a0
                btst.l  #$0,d1          ; flags bit 0 clear:
                bne.b   Mus_585A6       ; (set: keep playing)
                add.w   d0,(a0)         ; retrigger this channel next row
Mus_585A6:
                asl.w   #$1,d0          ; next channel's DMA bit
                move.w  d0,-$2(a0)      ; (ChannelBit)
                dbra    d4,Mus_584FA    ; the next channel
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
MusPatternSize:
                dc.b    $00,$00
MusLastPeriods:
                dc.b    $00,$00,$00,$00,$00,$00,$00,$00
MusLevelTune:
                dc.b    $01,$00,$18,$17
                dc.b    $02,$00,$19,$17
                dc.b    $01,$00,$1A,$0B
                dc.b    $02,$00,$19,$0B
                dc.b    $01,$00,$18,$16
                dc.b    $02,$00,$19,$16
                dc.b    $01,$00,$1A,$0A
                dc.b    $02,$00,$19,$0A
                dc.b    $01,$00,$18,$17
                dc.b    $02,$00,$19,$17
                dc.b    $01,$00,$1A,$0B
                dc.b    $02,$00,$19,$0B
                dc.b    $01,$00,$18,$16
                dc.b    $02,$00,$19,$16
                dc.b    $01,$00,$1A,$0A
                dc.b    $02,$00,$19,$0A
                dc.b    $03,$0C,$1B,$00
                dc.b    $04,$0C,$1C,$00
                dc.b    $05,$20,$18,$0F
                dc.b    $06,$0C,$19,$0F
                dc.b    $07,$0C,$00,$00
                dc.b    $08,$0C,$1D,$17
                dc.b    $00,$0C,$1A,$0D
                dc.b    $06,$0C,$19,$0D
                dc.b    $09,$0C,$18,$17
                dc.b    $0A,$0C,$19,$17
                dc.b    $00,$0C,$1A,$0D
                dc.b    $06,$0C,$19,$0D
                dc.b    $07,$0C,$18,$19
                dc.b    $08,$0C,$19,$19
                dc.b    $00,$0C,$1A,$0D
                dc.b    $0B,$0C,$19,$0D
                dc.b    $0C,$0C,$18,$1B
                dc.b    $0D,$0C,$19,$1B
                dc.b    $00,$0C,$1A,$0F
                dc.b    $0E,$0C,$19,$0F
                dc.b    $0F,$1C,$18,$1C
                dc.b    $00,$0C,$19,$1C
                dc.b    $00,$0C,$1A,$10
                dc.b    $0E,$11,$19,$10
                dc.b    $0F,$20,$18,$1B
                dc.b    $00,$00,$19,$1B
                dc.b    $00,$00,$1A,$14
                dc.b    $00,$00,$1E,$00
                dc.b    $10,$0C,$1F,$00
                dc.b    $11,$0C,$20,$00
                dc.b    $12,$0C,$21,$00
                dc.b    $13,$0C,$22,$00
                dc.b    $10,$0C,$23,$00
                dc.b    $11,$0C,$20,$00
                dc.b    $12,$0C,$21,$00
                dc.b    $13,$0C,$22,$00
                dc.b    $00,$00,$24,$00
                dc.b    $00,$00,$25,$00
                dc.b    $10,$0C,$26,$00
                dc.b    $14,$0C,$27,$00
                dc.b    $15,$0C,$28,$00
                dc.b    $16,$0C,$29,$00
                dc.b    $17,$0C,$2A,$00
                dc.b    $00,$00,$2B,$00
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
MusTunePatterns:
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
                dc.b    $FF,$FF
; pattern 1
                dc.b    $06,$19,$2C,$01
                dc.b    $06,$19,$2C,$01
                dc.b    $06,$19,$22,$01
                dc.b    $06,$19,$18,$01
                dc.b    $06,$1C,$2C,$01
                dc.b    $06,$1C,$2C,$01
                dc.b    $06,$1C,$22,$01
                dc.b    $06,$1C,$18,$01
                dc.b    $06,$23,$2C,$01
                dc.b    $06,$23,$2C,$01
                dc.b    $06,$23,$22,$01
                dc.b    $06,$23,$18,$01
                dc.b    $06,$20,$2C,$01
                dc.b    $06,$20,$2C,$01
                dc.b    $06,$20,$22,$01
                dc.b    $06,$20,$18,$01
                dc.b    $FF,$FF
; pattern 2
                dc.b    $06,$23,$2C,$01
                dc.b    $06,$23,$2C,$01
                dc.b    $06,$23,$22,$01
                dc.b    $06,$23,$18,$01
                dc.b    $06,$25,$2C,$01
                dc.b    $06,$25,$2C,$01
                dc.b    $06,$25,$22,$01
                dc.b    $06,$25,$18,$01
                dc.b    $06,$20,$2C,$01
                dc.b    $06,$20,$2C,$01
                dc.b    $06,$20,$22,$01
                dc.b    $06,$20,$18,$01
                dc.b    $06,$23,$2C,$01
                dc.b    $06,$23,$2C,$01
                dc.b    $06,$23,$22,$01
                dc.b    $06,$23,$18,$01
                dc.b    $FF,$FF
; pattern 3
                dc.b    $06,$0F,$2C,$01
                dc.b    $06,$0F,$2C,$01
                dc.b    $06,$0F,$22,$01
                dc.b    $06,$0F,$18,$01
                dc.b    $06,$10,$2C,$01
                dc.b    $06,$10,$2C,$01
                dc.b    $06,$10,$22,$01
                dc.b    $06,$10,$18,$01
                dc.b    $06,$0D,$2C,$01
                dc.b    $06,$0D,$2C,$01
                dc.b    $06,$0D,$22,$01
                dc.b    $06,$0D,$18,$01
                dc.b    $06,$0F,$2C,$01
                dc.b    $06,$0F,$2C,$01
                dc.b    $06,$0F,$22,$01
                dc.b    $06,$0F,$18,$01
                dc.b    $FF,$FF
; pattern 4
                dc.b    $06,$0B,$2C,$01
                dc.b    $06,$0B,$2C,$01
                dc.b    $06,$0B,$22,$01
                dc.b    $06,$0B,$18,$01
                dc.b    $06,$0D,$2C,$01
                dc.b    $06,$0D,$2C,$01
                dc.b    $06,$0D,$22,$01
                dc.b    $06,$0D,$18,$01
                dc.b    $06,$0A,$2C,$01
                dc.b    $06,$0A,$2C,$01
                dc.b    $06,$0A,$22,$01
                dc.b    $06,$0A,$18,$01
                dc.b    $06,$0B,$2C,$01
                dc.b    $06,$0B,$2C,$01
                dc.b    $06,$0B,$22,$01
                dc.b    $06,$0B,$18,$00
                dc.b    $FF,$FF
; pattern 5
                dc.b    $03,$00,$2C,$01
                dc.b    $03,$00,$2C,$01
                dc.b    $03,$00,$2C,$01
                dc.b    $03,$00,$2C,$01
                dc.b    $03,$00,$2C,$01
                dc.b    $03,$00,$2C,$01
                dc.b    $03,$00,$28,$01
                dc.b    $03,$00,$24,$01
                dc.b    $03,$00,$20,$01
                dc.b    $03,$00,$1C,$01
                dc.b    $03,$00,$18,$01
                dc.b    $03,$00,$14,$01
                dc.b    $03,$00,$10,$01
                dc.b    $03,$00,$0C,$01
                dc.b    $03,$00,$08,$01
                dc.b    $03,$00,$04,$01
                dc.b    $FF,$FF
; pattern 6
                dc.b    $00,$00,$00,$00
                dc.b    $00,$00,$00,$00
                dc.b    $00,$00,$00,$00
                dc.b    $00,$00,$00,$00
                dc.b    $03,$08,$2C,$01
                dc.b    $03,$08,$2C,$01
                dc.b    $03,$08,$22,$01
                dc.b    $03,$08,$18,$01
                dc.b    $03,$0A,$2C,$01
                dc.b    $03,$0A,$2C,$01
                dc.b    $03,$0A,$22,$01
                dc.b    $03,$0A,$18,$01
                dc.b    $03,$0B,$2C,$01
                dc.b    $03,$0B,$2C,$01
                dc.b    $03,$0B,$22,$01
                dc.b    $03,$0B,$18,$01
                dc.b    $FF,$FF
; pattern 7
                dc.b    $03,$0D,$2C,$01
                dc.b    $03,$0D,$2C,$01
                dc.b    $03,$0D,$22,$01
                dc.b    $03,$0D,$18,$01
                dc.b    $03,$0B,$2C,$01
                dc.b    $03,$0B,$2C,$01
                dc.b    $03,$0B,$22,$01
                dc.b    $03,$0B,$18,$01
                dc.b    $03,$0D,$2C,$01
                dc.b    $03,$0D,$2C,$01
                dc.b    $03,$0D,$2C,$01
                dc.b    $03,$0D,$2C,$01
                dc.b    $03,$0D,$2C,$01
                dc.b    $03,$0D,$2C,$01
                dc.b    $03,$0D,$28,$01
                dc.b    $03,$0D,$24,$01
                dc.b    $FF,$FF
; pattern 8
                dc.b    $03,$0D,$20,$01
                dc.b    $03,$0D,$1C,$01
                dc.b    $03,$0D,$18,$01
                dc.b    $03,$0D,$14,$01
                dc.b    $03,$0D,$10,$01
                dc.b    $03,$0D,$0C,$01
                dc.b    $03,$0D,$08,$01
                dc.b    $03,$0D,$04,$01
                dc.b    $00,$00,$00,$00
                dc.b    $00,$00,$00,$00
                dc.b    $00,$00,$00,$00
                dc.b    $00,$00,$00,$00
                dc.b    $00,$00,$00,$00
                dc.b    $00,$00,$00,$00
                dc.b    $00,$00,$00,$00
                dc.b    $00,$00,$00,$00
                dc.b    $FF,$FF
; pattern 9
                dc.b    $03,$0D,$2C,$01
                dc.b    $03,$0D,$2C,$01
                dc.b    $03,$0D,$22,$01
                dc.b    $03,$0D,$18,$01
                dc.b    $03,$0B,$2C,$01
                dc.b    $03,$0B,$2C,$01
                dc.b    $03,$0B,$22,$01
                dc.b    $03,$0B,$18,$01
                dc.b    $03,$08,$2C,$01
                dc.b    $03,$08,$2C,$01
                dc.b    $03,$08,$2C,$01
                dc.b    $03,$08,$2C,$01
                dc.b    $03,$08,$2C,$01
                dc.b    $03,$08,$2C,$01
                dc.b    $03,$08,$28,$01
                dc.b    $03,$08,$24,$01
                dc.b    $FF,$FF
; pattern 10
                dc.b    $03,$08,$20,$01
                dc.b    $03,$08,$1C,$01
                dc.b    $03,$08,$18,$01
                dc.b    $03,$08,$14,$01
                dc.b    $03,$08,$10,$01
                dc.b    $03,$08,$0C,$01
                dc.b    $03,$08,$08,$01
                dc.b    $03,$08,$04,$01
                dc.b    $00,$00,$00,$00
                dc.b    $00,$00,$00,$00
                dc.b    $00,$00,$00,$00
                dc.b    $00,$00,$00,$00
                dc.b    $00,$00,$00,$00
                dc.b    $00,$00,$00,$00
                dc.b    $00,$00,$00,$00
                dc.b    $00,$00,$00,$00
                dc.b    $FF,$FF
; pattern 11
                dc.b    $00,$00,$00,$00
                dc.b    $00,$00,$00,$00
                dc.b    $00,$00,$00,$00
                dc.b    $00,$00,$00,$00
                dc.b    $03,$0B,$2C,$01
                dc.b    $03,$0B,$2C,$01
                dc.b    $03,$0B,$22,$01
                dc.b    $03,$0B,$18,$01
                dc.b    $03,$0D,$2C,$01
                dc.b    $03,$0D,$2C,$01
                dc.b    $03,$0D,$22,$01
                dc.b    $03,$0D,$18,$01
                dc.b    $03,$0F,$2C,$01
                dc.b    $03,$0F,$2C,$01
                dc.b    $03,$0F,$22,$01
                dc.b    $03,$0F,$18,$01
                dc.b    $FF,$FF
; pattern 12
                dc.b    $03,$12,$2C,$01
                dc.b    $03,$12,$2C,$01
                dc.b    $03,$12,$22,$01
                dc.b    $03,$12,$18,$01
                dc.b    $03,$10,$2C,$01
                dc.b    $03,$10,$2C,$01
                dc.b    $03,$10,$22,$01
                dc.b    $03,$10,$18,$01
                dc.b    $03,$0F,$2C,$01
                dc.b    $03,$0F,$2C,$01
                dc.b    $03,$0F,$2C,$01
                dc.b    $03,$0F,$2C,$01
                dc.b    $03,$0F,$2C,$01
                dc.b    $03,$0F,$2C,$01
                dc.b    $03,$0F,$28,$01
                dc.b    $03,$0F,$24,$01
                dc.b    $FF,$FF
; pattern 13
                dc.b    $03,$0F,$20,$01
                dc.b    $03,$0F,$1C,$01
                dc.b    $03,$0F,$18,$01
                dc.b    $03,$0F,$14,$01
                dc.b    $03,$0F,$10,$01
                dc.b    $03,$0F,$0C,$01
                dc.b    $03,$0F,$08,$01
                dc.b    $03,$0F,$04,$01
                dc.b    $00,$00,$00,$00
                dc.b    $00,$00,$00,$00
                dc.b    $00,$00,$00,$00
                dc.b    $00,$00,$00,$00
                dc.b    $00,$00,$00,$00
                dc.b    $00,$00,$00,$00
                dc.b    $00,$00,$00,$00
                dc.b    $00,$00,$00,$00
                dc.b    $FF,$FF
; pattern 14
                dc.b    $00,$00,$00,$00
                dc.b    $00,$00,$00,$00
                dc.b    $00,$00,$00,$00
                dc.b    $00,$00,$00,$00
                dc.b    $00,$00,$00,$00
                dc.b    $00,$00,$00,$00
                dc.b    $00,$00,$00,$00
                dc.b    $00,$00,$00,$00
                dc.b    $03,$0D,$2C,$01
                dc.b    $03,$0D,$2C,$01
                dc.b    $03,$0D,$22,$01
                dc.b    $03,$0D,$18,$01
                dc.b    $03,$0B,$2C,$01
                dc.b    $03,$0B,$2C,$01
                dc.b    $03,$0B,$22,$01
                dc.b    $03,$0B,$18,$01
                dc.b    $FF,$FF
; pattern 15
                dc.b    $03,$00,$2C,$01
                dc.b    $03,$00,$2C,$01
                dc.b    $03,$00,$2C,$01
                dc.b    $03,$00,$2C,$01
                dc.b    $03,$00,$2C,$01
                dc.b    $03,$00,$2C,$01
                dc.b    $03,$00,$28,$01
                dc.b    $03,$00,$24,$01
                dc.b    $03,$00,$20,$01
                dc.b    $03,$00,$1C,$01
                dc.b    $03,$00,$18,$01
                dc.b    $03,$00,$14,$01
                dc.b    $03,$00,$10,$01
                dc.b    $03,$00,$0C,$01
                dc.b    $03,$00,$08,$01
                dc.b    $03,$00,$04,$01
                dc.b    $FF,$FF
; pattern 16
                dc.b    $00,$00,$00,$00
                dc.b    $00,$00,$00,$00
                dc.b    $00,$00,$00,$00
                dc.b    $00,$00,$00,$00
                dc.b    $00,$00,$00,$00
                dc.b    $00,$00,$00,$00
                dc.b    $00,$00,$00,$00
                dc.b    $00,$00,$00,$00
                dc.b    $03,$13,$2C,$01
                dc.b    $03,$13,$2C,$01
                dc.b    $03,$13,$22,$01
                dc.b    $03,$13,$18,$01
                dc.b    $03,$14,$2C,$01
                dc.b    $03,$14,$2C,$01
                dc.b    $03,$14,$22,$01
                dc.b    $03,$14,$18,$01
                dc.b    $FF,$FF
; pattern 17
                dc.b    $03,$10,$2C,$01
                dc.b    $03,$10,$2C,$01
                dc.b    $03,$10,$22,$01
                dc.b    $03,$10,$18,$01
                dc.b    $03,$0F,$2C,$01
                dc.b    $03,$0F,$2C,$01
                dc.b    $03,$0F,$2C,$01
                dc.b    $03,$0F,$2C,$01
                dc.b    $03,$0F,$22,$01
                dc.b    $03,$0F,$18,$01
                dc.b    $03,$0F,$0E,$01
                dc.b    $03,$0F,$04,$01
                dc.b    $03,$0F,$04,$01
                dc.b    $03,$0F,$04,$01
                dc.b    $03,$0F,$04,$01
                dc.b    $03,$0F,$04,$01
                dc.b    $FF,$FF
; pattern 18
                dc.b    $03,$13,$2C,$01
                dc.b    $03,$13,$2C,$01
                dc.b    $03,$13,$22,$01
                dc.b    $03,$13,$18,$01
                dc.b    $03,$14,$2C,$01
                dc.b    $03,$14,$2C,$01
                dc.b    $03,$14,$22,$01
                dc.b    $03,$14,$18,$01
                dc.b    $03,$10,$2C,$01
                dc.b    $03,$10,$2C,$01
                dc.b    $03,$10,$22,$01
                dc.b    $03,$10,$18,$01
                dc.b    $03,$0F,$2C,$01
                dc.b    $03,$0F,$2C,$01
                dc.b    $03,$0F,$2C,$01
                dc.b    $03,$0F,$2C,$01
                dc.b    $FF,$FF
; pattern 19
                dc.b    $03,$0F,$22,$01
                dc.b    $03,$0F,$18,$01
                dc.b    $03,$0F,$0E,$01
                dc.b    $03,$0F,$04,$01
                dc.b    $03,$0F,$04,$01
                dc.b    $03,$0F,$04,$01
                dc.b    $03,$0F,$04,$01
                dc.b    $03,$0F,$04,$01
                dc.b    $00,$00,$00,$00
                dc.b    $00,$00,$00,$00
                dc.b    $00,$00,$00,$00
                dc.b    $00,$00,$00,$00
                dc.b    $00,$00,$00,$00
                dc.b    $00,$00,$00,$00
                dc.b    $00,$00,$00,$00
                dc.b    $00,$00,$00,$00
                dc.b    $FF,$FF
; pattern 20
                dc.b    $03,$15,$2C,$01
                dc.b    $03,$15,$2C,$01
                dc.b    $03,$15,$22,$01
                dc.b    $03,$15,$18,$01
                dc.b    $03,$14,$2C,$01
                dc.b    $03,$14,$2C,$01
                dc.b    $03,$14,$22,$01
                dc.b    $03,$14,$18,$01
                dc.b    $03,$13,$2C,$01
                dc.b    $03,$13,$2C,$01
                dc.b    $03,$13,$22,$01
                dc.b    $03,$13,$18,$01
                dc.b    $03,$12,$2C,$01
                dc.b    $03,$12,$2C,$01
                dc.b    $03,$12,$22,$01
                dc.b    $03,$12,$18,$01
                dc.b    $FF,$FF
; pattern 21
                dc.b    $03,$10,$2C,$01
                dc.b    $03,$10,$2C,$01
                dc.b    $03,$10,$22,$01
                dc.b    $03,$10,$18,$01
                dc.b    $03,$0F,$2C,$01
                dc.b    $03,$0F,$2C,$01
                dc.b    $03,$0F,$22,$01
                dc.b    $03,$0F,$18,$01
                dc.b    $03,$14,$2C,$01
                dc.b    $03,$14,$2C,$01
                dc.b    $03,$14,$2C,$01
                dc.b    $03,$14,$2C,$01
                dc.b    $03,$14,$2C,$01
                dc.b    $03,$14,$2C,$01
                dc.b    $03,$14,$22,$01
                dc.b    $03,$14,$18,$01
                dc.b    $FF,$FF
; pattern 22
                dc.b    $00,$00,$00,$00
                dc.b    $00,$00,$00,$00
                dc.b    $00,$00,$00,$00
                dc.b    $00,$00,$00,$00
                dc.b    $00,$00,$00,$00
                dc.b    $00,$00,$00,$00
                dc.b    $00,$00,$00,$00
                dc.b    $00,$00,$00,$00
                dc.b    $03,$1B,$2C,$01
                dc.b    $03,$1B,$2C,$01
                dc.b    $03,$1B,$2C,$01
                dc.b    $03,$1B,$2C,$01
                dc.b    $03,$1B,$2C,$01
                dc.b    $03,$1B,$2C,$01
                dc.b    $03,$1B,$22,$01
                dc.b    $03,$1B,$18,$01
                dc.b    $FF,$FF
; pattern 23
                dc.b    $00,$00,$00,$00
                dc.b    $00,$00,$00,$00
                dc.b    $00,$00,$00,$00
                dc.b    $00,$00,$00,$00
                dc.b    $00,$00,$00,$00
                dc.b    $00,$00,$00,$00
                dc.b    $00,$00,$00,$00
                dc.b    $00,$00,$00,$00
                dc.b    $06,$14,$2C,$01
                dc.b    $06,$14,$2C,$01
                dc.b    $06,$14,$2C,$01
                dc.b    $06,$14,$2C,$01
                dc.b    $06,$14,$2C,$01
                dc.b    $06,$14,$2C,$01
                dc.b    $06,$14,$22,$01
                dc.b    $06,$14,$18,$01
                dc.b    $FF,$FF
; pattern 24
                dc.b    $01,$00,$40,$01
                dc.b    $02,$00,$36,$01
                dc.b    $02,$00,$36,$01
                dc.b    $02,$00,$36,$01
                dc.b    $02,$00,$36,$01
                dc.b    $02,$00,$36,$01
                dc.b    $02,$00,$36,$01
                dc.b    $02,$00,$36,$01
                dc.b    $02,$00,$36,$01
                dc.b    $02,$00,$36,$01
                dc.b    $02,$00,$36,$01
                dc.b    $02,$00,$36,$01
                dc.b    $02,$00,$36,$01
                dc.b    $02,$00,$36,$01
                dc.b    $02,$00,$36,$01
                dc.b    $02,$00,$36,$01
                dc.b    $FF,$FF
; pattern 25
                dc.b    $02,$81,$34,$01
                dc.b    $02,$81,$32,$81
                dc.b    $02,$81,$30,$81
                dc.b    $02,$81,$2E,$01
                dc.b    $02,$81,$2C,$01
                dc.b    $02,$81,$2A,$81
                dc.b    $02,$81,$28,$81
                dc.b    $02,$81,$24,$01
                dc.b    $02,$81,$20,$01
                dc.b    $02,$81,$1C,$81
                dc.b    $02,$81,$18,$81
                dc.b    $02,$81,$14,$01
                dc.b    $02,$81,$10,$01
                dc.b    $02,$81,$0C,$81
                dc.b    $02,$81,$08,$81
                dc.b    $02,$81,$04,$00
                dc.b    $FF,$FF
; pattern 26
                dc.b    $01,$00,$40,$01
                dc.b    $02,$00,$36,$01
                dc.b    $02,$00,$36,$01
                dc.b    $02,$00,$36,$01
                dc.b    $02,$00,$36,$01
                dc.b    $02,$00,$36,$01
                dc.b    $02,$00,$36,$01
                dc.b    $02,$00,$36,$01
                dc.b    $02,$00,$36,$01
                dc.b    $02,$00,$36,$01
                dc.b    $02,$00,$2C,$01
                dc.b    $02,$00,$22,$00
                dc.b    $01,$00,$40,$01
                dc.b    $02,$00,$36,$01
                dc.b    $02,$00,$36,$01
                dc.b    $02,$00,$36,$01
                dc.b    $FF,$FF
; pattern 27
                dc.b    $01,$16,$2C,$01
                dc.b    $02,$16,$2C,$01
                dc.b    $02,$16,$22,$01
                dc.b    $02,$16,$18,$00
                dc.b    $01,$17,$2C,$01
                dc.b    $02,$17,$2C,$01
                dc.b    $02,$17,$22,$01
                dc.b    $02,$17,$18,$00
                dc.b    $01,$14,$2C,$01
                dc.b    $02,$14,$2C,$01
                dc.b    $02,$14,$22,$01
                dc.b    $02,$14,$18,$00
                dc.b    $01,$16,$2C,$01
                dc.b    $02,$16,$2C,$01
                dc.b    $02,$16,$22,$01
                dc.b    $02,$16,$18,$00
                dc.b    $FF,$FF
; pattern 28
                dc.b    $01,$12,$2C,$01
                dc.b    $02,$12,$2C,$01
                dc.b    $02,$12,$22,$01
                dc.b    $02,$12,$18,$00
                dc.b    $01,$14,$2C,$01
                dc.b    $02,$14,$2C,$01
                dc.b    $02,$14,$22,$01
                dc.b    $02,$14,$18,$00
                dc.b    $01,$10,$2C,$01
                dc.b    $02,$10,$2C,$01
                dc.b    $02,$10,$22,$01
                dc.b    $02,$10,$18,$00
                dc.b    $01,$12,$2C,$01
                dc.b    $02,$12,$2C,$01
                dc.b    $02,$12,$22,$01
                dc.b    $02,$12,$18,$00
                dc.b    $FF,$FF
; pattern 29
                dc.b    $00,$00,$00,$00
                dc.b    $00,$00,$00,$00
                dc.b    $00,$00,$00,$00
                dc.b    $00,$00,$00,$00
                dc.b    $00,$00,$00,$00
                dc.b    $00,$00,$00,$00
                dc.b    $00,$00,$00,$00
                dc.b    $00,$00,$00,$00
                dc.b    $01,$00,$40,$01
                dc.b    $02,$00,$36,$01
                dc.b    $02,$00,$36,$01
                dc.b    $02,$00,$36,$01
                dc.b    $02,$00,$36,$01
                dc.b    $02,$00,$36,$01
                dc.b    $02,$00,$2C,$01
                dc.b    $02,$00,$22,$00
                dc.b    $FF,$FF
; pattern 30
                dc.b    $02,$81,$34,$01
                dc.b    $02,$81,$32,$81
                dc.b    $02,$81,$30,$81
                dc.b    $02,$81,$2E,$01
                dc.b    $02,$81,$2C,$01
                dc.b    $02,$81,$2A,$81
                dc.b    $02,$81,$28,$81
                dc.b    $02,$81,$24,$01
                dc.b    $02,$81,$20,$01
                dc.b    $02,$81,$1C,$81
                dc.b    $02,$81,$18,$81
                dc.b    $02,$81,$14,$00
                dc.b    $01,$0D,$40,$01
                dc.b    $02,$0D,$36,$01
                dc.b    $02,$0D,$36,$01
                dc.b    $02,$0D,$2C,$00
                dc.b    $FF,$FF
; pattern 31
                dc.b    $01,$0F,$40,$01
                dc.b    $02,$0F,$36,$01
                dc.b    $02,$0F,$36,$01
                dc.b    $02,$0F,$2C,$00
                dc.b    $01,$10,$40,$01
                dc.b    $02,$10,$36,$01
                dc.b    $02,$10,$36,$01
                dc.b    $02,$10,$2C,$00
                dc.b    $01,$14,$40,$01
                dc.b    $02,$14,$36,$01
                dc.b    $02,$14,$36,$01
                dc.b    $02,$14,$2C,$00
                dc.b    $01,$14,$40,$01
                dc.b    $02,$14,$36,$01
                dc.b    $02,$14,$36,$01
                dc.b    $02,$14,$2C,$00
                dc.b    $FF,$FF
; pattern 32
                dc.b    $01,$14,$40,$01
                dc.b    $02,$14,$36,$01
                dc.b    $02,$14,$36,$01
                dc.b    $02,$14,$2C,$00
                dc.b    $01,$14,$40,$01
                dc.b    $02,$14,$36,$01
                dc.b    $02,$14,$36,$01
                dc.b    $02,$14,$36,$01
                dc.b    $02,$14,$36,$01
                dc.b    $02,$14,$36,$01
                dc.b    $02,$14,$36,$01
                dc.b    $02,$14,$36,$01
                dc.b    $02,$14,$36,$01
                dc.b    $02,$14,$36,$01
                dc.b    $02,$14,$36,$01
                dc.b    $02,$14,$2C,$00
                dc.b    $FF,$FF
; pattern 33
                dc.b    $01,$14,$40,$01
                dc.b    $02,$14,$36,$01
                dc.b    $02,$14,$36,$01
                dc.b    $02,$14,$2C,$00
                dc.b    $01,$14,$40,$01
                dc.b    $02,$14,$36,$01
                dc.b    $02,$14,$36,$01
                dc.b    $02,$14,$2C,$00
                dc.b    $01,$14,$40,$01
                dc.b    $02,$14,$36,$01
                dc.b    $02,$14,$36,$01
                dc.b    $02,$14,$2C,$00
                dc.b    $01,$14,$40,$01
                dc.b    $02,$14,$36,$01
                dc.b    $02,$14,$36,$01
                dc.b    $02,$14,$36,$01
                dc.b    $FF,$FF
; pattern 34
                dc.b    $02,$14,$36,$01
                dc.b    $02,$14,$36,$01
                dc.b    $02,$14,$36,$01
                dc.b    $02,$14,$36,$01
                dc.b    $02,$14,$36,$01
                dc.b    $02,$14,$36,$01
                dc.b    $02,$14,$2C,$01
                dc.b    $02,$14,$22,$00
                dc.b    $01,$0F,$36,$01
                dc.b    $02,$0F,$36,$01
                dc.b    $02,$0F,$36,$01
                dc.b    $02,$0F,$36,$01
                dc.b    $02,$0F,$36,$01
                dc.b    $02,$0F,$36,$01
                dc.b    $02,$0F,$2C,$01
                dc.b    $02,$0F,$22,$00
                dc.b    $FF,$FF
; pattern 35
                dc.b    $01,$10,$40,$01
                dc.b    $02,$10,$36,$01
                dc.b    $02,$10,$36,$01
                dc.b    $02,$10,$36,$01
                dc.b    $02,$10,$36,$01
                dc.b    $02,$10,$36,$01
                dc.b    $02,$10,$36,$01
                dc.b    $02,$10,$2C,$00
                dc.b    $01,$14,$40,$01
                dc.b    $02,$14,$36,$01
                dc.b    $02,$14,$36,$01
                dc.b    $02,$14,$2C,$00
                dc.b    $01,$14,$40,$01
                dc.b    $02,$14,$36,$01
                dc.b    $02,$14,$36,$01
                dc.b    $02,$14,$2C,$00
                dc.b    $FF,$FF
; pattern 36
                dc.b    $01,$10,$40,$01
                dc.b    $02,$10,$36,$01
                dc.b    $02,$10,$36,$01
                dc.b    $02,$10,$36,$01
                dc.b    $02,$10,$36,$01
                dc.b    $02,$10,$36,$01
                dc.b    $02,$10,$36,$01
                dc.b    $02,$10,$2C,$00
                dc.b    $01,$13,$40,$01
                dc.b    $02,$13,$36,$01
                dc.b    $02,$13,$36,$01
                dc.b    $02,$13,$2C,$00
                dc.b    $01,$14,$40,$01
                dc.b    $02,$14,$36,$01
                dc.b    $02,$14,$36,$01
                dc.b    $02,$14,$2C,$00
                dc.b    $FF,$FF
; pattern 37
                dc.b    $01,$15,$40,$01
                dc.b    $02,$15,$36,$01
                dc.b    $02,$15,$36,$01
                dc.b    $02,$15,$2C,$00
                dc.b    $01,$14,$40,$01
                dc.b    $02,$14,$36,$01
                dc.b    $02,$14,$36,$01
                dc.b    $02,$14,$2C,$00
                dc.b    $01,$13,$40,$01
                dc.b    $02,$13,$36,$01
                dc.b    $02,$13,$36,$01
                dc.b    $02,$13,$2C,$00
                dc.b    $01,$12,$40,$01
                dc.b    $02,$12,$36,$01
                dc.b    $02,$12,$36,$01
                dc.b    $02,$12,$2C,$00
                dc.b    $FF,$FF
; pattern 38
                dc.b    $01,$10,$40,$01
                dc.b    $02,$10,$36,$01
                dc.b    $02,$10,$36,$01
                dc.b    $02,$10,$2C,$00
                dc.b    $01,$0F,$40,$01
                dc.b    $02,$0F,$36,$01
                dc.b    $02,$0F,$36,$01
                dc.b    $02,$0F,$2C,$00
                dc.b    $01,$0D,$40,$01
                dc.b    $02,$0D,$36,$01
                dc.b    $02,$0D,$36,$01
                dc.b    $02,$0D,$2C,$00
                dc.b    $01,$0F,$40,$01
                dc.b    $02,$0F,$36,$01
                dc.b    $02,$0F,$36,$01
                dc.b    $02,$0F,$2C,$00
                dc.b    $FF,$FF
; pattern 39
                dc.b    $01,$10,$40,$01
                dc.b    $02,$10,$36,$01
                dc.b    $02,$10,$36,$01
                dc.b    $02,$10,$2C,$00
                dc.b    $01,$0F,$40,$01
                dc.b    $02,$0F,$36,$01
                dc.b    $02,$0F,$36,$01
                dc.b    $02,$0F,$2C,$00
                dc.b    $01,$0D,$40,$01
                dc.b    $02,$0D,$36,$01
                dc.b    $02,$0D,$36,$01
                dc.b    $02,$0D,$2C,$00
                dc.b    $01,$0B,$40,$01
                dc.b    $02,$0B,$36,$01
                dc.b    $02,$0B,$36,$01
                dc.b    $02,$0B,$2C,$00
                dc.b    $FF,$FF
; pattern 40
                dc.b    $01,$09,$40,$01
                dc.b    $02,$09,$36,$01
                dc.b    $02,$09,$36,$01
                dc.b    $02,$09,$2C,$00
                dc.b    $01,$08,$40,$01
                dc.b    $02,$08,$36,$01
                dc.b    $02,$08,$36,$01
                dc.b    $02,$08,$2C,$00
                dc.b    $01,$0F,$40,$01
                dc.b    $02,$0F,$36,$01
                dc.b    $02,$0F,$36,$01
                dc.b    $02,$0F,$36,$01
                dc.b    $02,$0F,$40,$01
                dc.b    $02,$0F,$36,$01
                dc.b    $02,$0F,$36,$01
                dc.b    $02,$0F,$36,$01
                dc.b    $FF,$FF
; pattern 41
                dc.b    $02,$0F,$40,$01
                dc.b    $02,$0F,$36,$01
                dc.b    $02,$0F,$36,$01
                dc.b    $02,$0F,$36,$01
                dc.b    $02,$0F,$40,$01
                dc.b    $02,$0F,$36,$01
                dc.b    $02,$0F,$36,$01
                dc.b    $02,$0F,$2C,$00
                dc.b    $01,$14,$40,$01
                dc.b    $02,$14,$36,$01
                dc.b    $02,$14,$36,$01
                dc.b    $02,$14,$36,$01
                dc.b    $02,$14,$40,$01
                dc.b    $02,$14,$36,$01
                dc.b    $02,$14,$36,$01
                dc.b    $02,$14,$36,$01
                dc.b    $FF,$FF
; pattern 42
                dc.b    $02,$14,$36,$01
                dc.b    $02,$14,$36,$01
                dc.b    $02,$14,$36,$01
                dc.b    $02,$14,$36,$01
                dc.b    $02,$14,$40,$01
                dc.b    $02,$14,$36,$01
                dc.b    $02,$14,$36,$01
                dc.b    $02,$14,$2C,$00
                dc.b    $01,$1B,$40,$01
                dc.b    $02,$1B,$36,$01
                dc.b    $02,$1B,$36,$01
                dc.b    $02,$1B,$36,$01
                dc.b    $02,$1B,$40,$01
                dc.b    $02,$1B,$36,$01
                dc.b    $02,$1B,$36,$01
                dc.b    $02,$1B,$36,$01
                dc.b    $FF,$FF
; pattern 43
                dc.b    $02,$1B,$36,$01
                dc.b    $02,$1B,$36,$01
                dc.b    $02,$1B,$40,$01
                dc.b    $02,$1B,$36,$01
                dc.b    $02,$1B,$36,$01
                dc.b    $02,$1B,$36,$01
                dc.b    $02,$1B,$40,$01
                dc.b    $02,$1B,$36,$01
                dc.b    $02,$1B,$36,$01
                dc.b    $02,$1B,$36,$01
                dc.b    $02,$1B,$40,$01
                dc.b    $02,$1B,$36,$01
                dc.b    $02,$1B,$36,$01
                dc.b    $02,$1B,$36,$01
                dc.b    $02,$1B,$40,$01
                dc.b    $02,$1B,$2C,$00
                dc.b    $FF,$FF
; $5A914-$5A9A9: sample table (8), period table
LvMusicSamples:
                incbin  "level7_b_4d300.bin",$D614,$96
; $5A9AA-$5BCD5: 8 samples
LvMusicSampleData:
                incbin  "level7_b_4d300.bin",$D6AA,$132C
; $5BCD6-$5CFD5: BOB graphics: 8 frames of 608 bytes (Def_PataPata)
Gfx_PataPata:
                incbin  "level7_b_4d300.bin",$E9D6,$1300
; $5CFD6-$5E4D5: BOB graphics: 8 frames of 672 bytes (Def_Bug)
Gfx_Bug:
                incbin  "level7_b_4d300.bin",$FCD6,$1500
; $5E4D6-$5FF45: BOB graphics: 3 frames of 2256 bytes (Def_Scant)
Gfx_Scant:
                incbin  "level7_b_4d300.bin",$111D6,$1A70
; $5FF46-$60545: BOB graphics: 2 frames of 768 bytes (Def_ScantBeam)
Gfx_ScantBeam:
                incbin  "level7_b_4d300.bin",$12C46,$600
; $60546-$63605: BOB graphics: 15 frames of 832 bytes (Def_PStaff)
Gfx_PStaff:
                incbin  "level7_b_4d300.bin",$13246,$30C0
; $63606-$64305: BOB graphics: 16 frames of 208 bytes (Def_PStaffMissile)
Gfx_PStaffMissile:
                incbin  "level7_b_4d300.bin",$16306,$D00
; $64306-$66A05: BOB graphics: 12 frames of 832 bytes (Def_Bink)
Gfx_Bink:
                incbin  "level7_b_4d300.bin",$17006,$2700
; $66A06-$67D85: BOB graphics: 6 frames of 832 bytes (Def_Cancer)
Gfx_Cancer:
                incbin  "level7_b_4d300.bin",$19706,$1380
; $67D86-$68025: BOB graphics: 1 frames of 672 bytes (Def_Crawler)
Gfx_Crawler:
                incbin  "level7_b_4d300.bin",$1AA86,$2A0
; $68026-$68FA5: BOB graphics: 4 frames of 992 bytes (Def_Junk)
Gfx_Junk:
                incbin  "level7_b_4d300.bin",$1AD26,$F80
; $68FA6-$69BA5: BOB graphics: 1 frames of 3072 bytes (Def_Bold)
Gfx_Bold:
                incbin  "level7_b_4d300.bin",$1BCA6,$C00
; $69BA6-$6BFA5: BOB graphics: 4 frames of 2304 bytes (Def_Bronco)
Gfx_Bronco:
                incbin  "level7_b_4d300.bin",$1C8A6,$2400
; $6BFA6-$6F485: BOB graphics: 9 frames of 1504 bytes (Def_Sonar)
Gfx_Sonar:
                incbin  "level7_b_4d300.bin",$1ECA6,$34E0
; $6F486-$6F605: BOB graphics: 4 frames of 96 bytes (Def_CheetahBeam)
Gfx_CheetahBeam:
                incbin  "level7_b_4d300.bin",$22186,$180
; $6F606-$70A05: BOB graphics: 8 frames of 640 bytes (Def_MidCheetah)
Gfx_MidCheetah:
                incbin  "level7_b_4d300.bin",$22306,$1400
; $70A06-$70A28: table read by the level code
Tbl_70A06:
                incbin  "level7_b_4d300.bin",$23706,$23
; $70A29-$70A86: table read by the level code
Tbl_70A29:
                incbin  "level7_b_4d300.bin",$23729,$5E
; $70A87-$70AE4: table read by the level code
Tbl_70A87:
                incbin  "level7_b_4d300.bin",$23787,$5E
; $70AE5-$70B4B: table read by the level code
Tbl_70AE5:
                incbin  "level7_b_4d300.bin",$237E5,$67
; $70B4C-$70B98: table read by the level code
Tbl_70B4C:
                incbin  "level7_b_4d300.bin",$2384C,$4D
; $70B99-$70BE5: table read by the level code
Tbl_70B99:
                incbin  "level7_b_4d300.bin",$23899,$4D
; $70BE6-$70C2C: table read by the level code
Tbl_70BE6:
                incbin  "level7_b_4d300.bin",$238E6,$47
; $70C2D-$70C83: table read by the level code
Tbl_70C2D:
                incbin  "level7_b_4d300.bin",$2392D,$57
; $70C84-$70CDA: table read by the level code
Tbl_70C84:
                incbin  "level7_b_4d300.bin",$23984,$57
; $70CDB-$70D2E: table read by the level code
Tbl_70CDB:
                incbin  "level7_b_4d300.bin",$239DB,$54
; $70D2F-$70D78: table read by the level code
Tbl_70D2F:
                incbin  "level7_b_4d300.bin",$23A2F,$4A
; $70D79-$70E4E: table read by the level code
Tbl_70D79:
                incbin  "level7_b_4d300.bin",$23A79,$D6
; $70E4F-$70E98: table read by the level code
Tbl_70E4F:
                incbin  "level7_b_4d300.bin",$23B4F,$4A
; $70E99-$70F6E: table read by the level code
Tbl_70E99:
                incbin  "level7_b_4d300.bin",$23B99,$D6
; $70F6F-$70FB8: table read by the level code
Tbl_70F6F:
                incbin  "level7_b_4d300.bin",$23C6F,$4A
; $70FB9-$7108E: table read by the level code
Tbl_70FB9:
                incbin  "level7_b_4d300.bin",$23CB9,$D6
LvEnd:
