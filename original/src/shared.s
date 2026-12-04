;==============================================================================
; R-Type (Amiga) - shared title data  (tracks 63-67, loaded to $4A300)
;
; Assembles byte-identical to files/shared_4a300.bin with:
;   vasmm68k_mot -Fbin -m68000 -no-opt -o shared.bin src/shared.s
;
; Loaded at start-up by LoadShared and overwritten by every level load.
; JinglePlayer ($4A300) is a small position-independent sample sequencer
; the engine calls from the VBL (UpdateJingle) while JinglePlaying is set:
;   d0 = command ($FF = start, 2 = play on - the engine's every-frame
;   call, 1 = start a fade and play on, 0 = only the d3/d4 commands),
;   d1/d3/d4 = options
;   out: d0 = 0 when finished.
; It uses all four channels: notes from NoteTable, sample info from
; SampleTable, Amiga periods from PeriodTable, 8-bit samples from Samples.
;
; Jingle_Start4Ch: d0 = $FF - the song on all four channels (8-byte rows);
; Jingle_Start2Ch: d3 = $FF - on channels 0-1 only (4-byte rows).  1 and 2
; fade out (FadeLevel lowers every volume).  All labels named.
;==============================================================================
CUSTOM          equ     $DFF000
DMACON          equ     $096
AUD0LC          equ     $0A0

                org     $4A300
JinglePlayer:
                movem.l a0-a3,-(a7)     ; save the work registers
                lea.l   JingleState(pc),a0      ; song row pointer, pattern row pointer
                movem.l (a0)+,a1-a2     ; a1 = song row, a2 = pattern row (as the last call left them)
                tst.b   d0                      ; 0: only the d4 / d3 commands (nothing plays if both are 0)
                beq.w   .4A346          ; (0: to the d4 commands)
                cmpi.b  #$FF,d0                 ; $FF: start the song on four channels, looping
                bne.b   .4A336          ; (not $FF: the other d0 commands)
                lea.l   JingleSequence(pc),a0   ; (this build has one song)
                move.l  a0,d0           ; the song:
                lea.l   SongPos(pc),a0  ; its current row
                move.l  d0,(a0)
                lea.l   SongStart(pc),a0  ; and where a loop restarts
                move.l  d0,(a0)
                lea.l   PlayOnce(pc),a0         ; loop it
                move.w  #$0,(a0)        ; (0: loop)
                bra.w   Jingle_Start4Ch ; start it on four channels
.4A336:
                cmpi.b  #$1,d0                  ; 1: start a fade, then play
                beq.w   .4A3F2          ; 1: fade
                cmpi.b  #$2,d0                  ; 2: play the next step (fading if a fade was started)
                beq.w   .4A3FA          ; 2: play
.4A346:
                tst.w   d4                      ; d4 = n << 8 | $FF: start, played once
                beq.b   .4A398          ; (no d4 command: to the d3 commands)
                moveq   #0,d0           ; d0 = the low byte of d4: $FF = start,
                move.b  d4,d0           ; other values = stop
                lsr.w   #$8,d4          ; d4 = the song number
                cmpi.b  #$FF,d0                 ; $FF?
                bne.b   .4A380                  ; other d4: stop
                cmpi.b  #$1,d4                  ; song n (both choices are the same song here)
                bne.b   .4A362          ; (not song 1)
                lea.l   JingleSequence(pc),a0  ; song 1
                bra.b   .4A366
.4A362:
                lea.l   JingleSequence(pc),a0  ; song 2 (the same song here)
.4A366:
                move.l  a0,d0           ; the song:
                lea.l   SongPos(pc),a0  ; its current row
                lea.l   SongStart(pc),a1  ; and where a loop restarts
                move.l  d0,(a0)
                move.l  d0,(a1)
                lea.l   PlayOnce(pc),a0         ; play once
                move.w  #$1,(a0)        ; (1: play once)
                bra.w   Jingle_Start4Ch ; start it on four channels
.4A380:
                bsr.w   JingleStop              ; stop: step the channels off
                moveq   #0,d4           ; d4 = 0: playing on
                lea.l   SongEnded(pc),a0        ; ended:
                cmpi.w  #$1,(a0)        ; (ended?)
                bne.w   Jingle_Exit     ; not yet: done
                moveq   #-1,d4                  ; d4 = -1 and silence
                bra.w   Jingle_Silence  ; stop the sound
.4A398:
                moveq   #0,d0           ; (no d3 command: nothing to do,
                tst.b   d3                      ; d3 = $FF: start on channels 0-1
                beq.w   Jingle_Exit     ;  d0 = 0 back)
                move.w  d3,d0           ; d3: $FF = start on channels 0-1,
                cmpi.b  #$FF,d0         ; 1 or 2 = fade
                bne.b   .4A3E2
                tst.w   d1                      ; d1 picks the song (the same either way)
                bne.b   .4A3BE          ; (d1 = 1: the other song)
                lea.l   JingleSequence(pc),a0
                move.l  a0,d0           ; the song:
                lea.l   SongStart(pc),a0  ; where a loop restarts
                move.l  d0,(a0)
                lea.l   JingleSequence(pc),a0  ; and its first row
                bra.b   .4A3CE
.4A3BE:
                lea.l   JingleSequence(pc),a0  ; the other song: the same here
                move.l  a0,d0
                lea.l   SongStart(pc),a0  ; where a loop restarts
                move.l  d0,(a0)
                lea.l   JingleSequence(pc),a0  ; and its first row
.4A3CE:
                move.l  a0,d0
                lea.l   SongPos(pc),a0  ; the current row
                move.l  d0,(a0)
                lea.l   PlayOnce(pc),a0         ; loop it
                move.w  #$0,(a0)        ; (0: loop)
                bra.w   Jingle_Start2Ch ; start it on channels 0-1
.4A3E2:
                cmpi.b  #$1,d0                  ; d3 = 1 / 2: fade
                beq.b   .4A3F2
                cmpi.b  #$2,d0
                beq.b   .4A3FA
                bra.w   Jingle_Exit     ; other values: nothing
.4A3F2:
                lea.l   FadeCount(pc),a0        ; start fading (FadeCount = $3F marks it)
                move.w  #$3F,(a0)       ; (FadeCount = $3F: fading)
.4A3FA:
                bsr.w   JingleStop              ; play on
                move.w  FadeCount(pc),d0
                cmpi.w  #$3F,d0                 ; fading?
                bne.b   Jingle_Done     ; not fading: play on
                lea.l   FadeLevel(pc),a0        ; volumes 2 lower every frame,
                cmpi.w  #$3E,(a0)               ; until $3E: silent (31 frames)
                beq.b   Jingle_Silence  ; silent: stop
                addq.w  #$2,(a0)        ; 2 lower
Jingle_Done:
                moveq   #4,d0                   ; still playing
                moveq   #0,d4           ; (d4 = 0)
                bra.w   Jingle_Exit
Jingle_Silence:
                moveq   #0,d0                   ; finished: d0 = 0
                move.w  #$F,(CUSTOM+DMACON).l   ; audio DMA off on all four channels
Jingle_Exit:
                lea.l   ChannelBit(pc),a0       ; save the song and pattern row pointers
                movem.l a1-a2,-(a0)     ; (JingleState: song row, pattern row)
                movem.l (a7)+,a0-a3
                rts
FadeCount:
                dc.w    $0000
FadeLevel:
                dc.w    $0000,$0000
Jingle_Start2Ch:
                lea.l   FadeCount(pc),a0        ; no fade
                clr.w   $0(a0)          ; FadeCount,
                clr.w   $2(a0)          ; FadeLevel,
                clr.w   $4(a0)          ; and the word after it
                lea.l   RowBytes(pc),a0         ; 2 channels: 4-byte song rows
                move.w  #$4,(a0)
                tst.w   d1                      ; d1 picks the song (the same either way)
                bne.b   .4A45C          ; (d1 = 1: the other song)
                lea.l   JingleSequence(pc),a0  ; song 1
                bra.b   .4A460
.4A45C:
                lea.l   JingleSequence(pc),a0  ; song 2 (the same song here)
.4A460:
                move.l  a0,d0           ; the song's first row
                lea.l   SongPos(pc),a0
                move.l  d0,(a0)
                lea.l   ChannelsMinus1(pc),a0   ; channels 0-1
                move.w  #$1,(a0)        ; 2 - 1
                lea.l   DmaChannels(pc),a0      ; DMA on for them
                move.w  #$8203,(a0)     ; DMACON: set, audio 0 and 1
                bsr.b   ClearRegs       ; (no commands left in the registers)
                bsr.w   StartChannelsA          ; first row from SongPos
                bra.b   Jingle_Done
Jingle_Start4Ch:
                lea.l   SongEnded(pc),a0        ; not ended
                move.w  #$0,(a0)
                move.w  #$F,(CUSTOM+DMACON).l   ; audio DMA off
                lea.l   FadeCount(pc),a0        ; no fade
                clr.w   $0(a0)          ; FadeCount,
                clr.w   $2(a0)          ; FadeLevel,
                clr.w   $4(a0)          ; and the word after it
                lea.l   RowBytes(pc),a0         ; 4 channels: 8-byte song rows
                move.w  #$8,(a0)
                lea.l   ChannelsMinus1(pc),a0  ; channels - 1:
                move.w  #$3,(a0)        ; 4 - 1
                lea.l   DmaChannels(pc),a0      ; DMA on for all four
                move.w  #$820F,(a0)     ; DMACON: set, audio 0-3
                bsr.b   ClearRegs       ; (no commands left in the registers)
                bsr.b   StartChannelsB          ; first row from SongStart
                bra.w   Jingle_Done
ClearRegs:
                moveq   #0,d0           ; all the command registers cleared
                moveq   #0,d1
                moveq   #0,d2
                moveq   #0,d3
                moveq   #0,d4
                rts
JingleStop:
                bsr.b   ClearRegs       ; (no commands left in the registers)
                lea.l   RowPhase(pc),a0         ; two frames a row:
                cmpi.w  #$0,(a0)                ; first frame:
                bne.b   Jingle_NextRow  ; second frame
                move.w  #$1,(a0)        ; next call: the second frame
                move.w  DmaOffMask(pc),d0       ; DMA off on the channels to retrigger
                move.w  d0,(CUSTOM+DMACON).l  ; (DMACON: clear those bits)
                rts
RowBytes:
                dc.w    $0000
SongPos:
                dc.w    $0000,$0000
SongStart:
                dc.w    $0000,$0000
ChannelsMinus1:
                dc.w    $0000
DmaChannels:
                dc.w    $0000
PlayOnce:
                dc.w    $0000
SongEnded:
                dc.w    $0000
Jingle_NextRow:
                clr.w   (a0)                    ; second frame: the next row
                addq.w  #$4,a2                  ; next pattern row (4 bytes)
                suba.w  RowBytes(pc),a1         ; same song row (PlayRow steps a1 over it again)
                cmpi.b  #$FF,(a2)               ; pattern end (pattern 0's terminator)?
                bne.b   Jingle_PlayRowA ; (more of the pattern)
                lea.l   NoteTable(pc),a2        ; back to row 0
                adda.w  RowBytes(pc),a1         ; and on to the next song row
                cmpi.b  #$FF,(a1)               ; end of the song?
                bne.b   Jingle_PlayRowA ; (more of the song)
                lea.l   SongEnded(pc),a0        ; ended
                move.w  #$1,(a0)
                lea.l   PlayOnce(pc),a0         ; looping:
                cmpi.w  #$1,(a0)        ; (once: stop here; the caller sees SongEnded)
                bne.b   StartChannelsB          ; start again
                rts
StartChannelsA:
                lea.l   SongPos(pc),a1  ; from SongPos (a tune's first row)
                bra.b   Jingle_PlayRow
StartChannelsB:
                lea.l   SongStart(pc),a1  ; from SongStart (the loop point)
Jingle_PlayRow:
                movea.l (a1),a1         ; a1 = that song row
                lea.l   NoteTable(pc),a2  ; a2 = pattern row 0 (the patterns' row offset)
Jingle_PlayRowA:
                move.w  ChannelsMinus1(pc),d4   ; channels - 1
                lea.l   DmaOffMask(pc),a0       ; no channels to retrigger yet
                clr.w   (a0)
                move.w  #$1,-$2(a0)             ; channel 0's DMA bit
                lea.l   (CUSTOM+AUD0LC).l,a3    ; Paula channel 0
.4A550:
                move.b  (a1),d0                 ; pattern
                move.b  $1(a1),d3               ; transpose
                mulu.w  #$62,d0                 ; 98 bytes a pattern (24 rows of 4 + 2)
                move.b  (a2,d0.l),d2            ; row: sample
                move.b  $1(a2,d0.l),d1          ; note
                asl.w   #$3,d2                  ; 8 bytes a sample
                lea.l   SampleTable(pc),a0  ; 8 bytes a sample: offset.l, 0.w, length.w
                move.w  $6(a0,d2.l),$4(a3)      ; length (words)
                move.l  (a0,d2.l),d2            ; offset into Samples
                lea.l   Samples(pc),a0  ; the sample data
                adda.l  d2,a0           ; + the sample's offset
                move.l  a0,(a3)                 ; AUDxLC
                moveq   #0,d2
                move.w  d1,d2           ; d2 = the note as it is (bit 7: slide)
                add.w   d3,d1                   ; note + transpose
                asl.w   #$1,d1          ; 2 bytes a period
                lea.l   PeriodTable(pc),a0      ; Amiga period
                move.w  (a0,d1.l),d1    ; d1 = the note's period
                moveq   #0,d3
                exg.l   d2,d3           ; d3 = the note as it is
                bclr    #$7,d3                  ; bit 7 of the note: slide
                beq.b   .4A5B2          ; (not a slide: the period as it is)
                lea.l   LastPeriods(pc),a0      ; from the channel's last period
                move.w  d4,d2           ; channel number,
                asl.w   #$1,d2          ; x 2:
                move.w  (a0,d2.l),d2    ; d2 = the channel's last period
                btst.b  #$7,$3(a2,d0.l)         ; row flags bit 7: up or down
                beq.b   .4A5AC          ; (clear: down)
                add.w   d2,d3           ; up: last period + the step
                bra.b   .4A5B0
.4A5AC:
                sub.w   d3,d2           ; down: last period - the step
                exg.l   d3,d2
.4A5B0:
                move.w  d3,d1           ; d1 = the slid period
.4A5B2:
                lea.l   LastPeriods(pc),a0
                move.w  d4,d2           ; channel number,
                asl.w   #$1,d2          ; x 2
                move.w  d1,(a0,d2.l)            ; remember the period
                move.w  d1,$6(a3)               ; AUDxPER
                moveq   #0,d3
                moveq   #0,d2
                moveq   #0,d1
                move.b  $2(a2,d0.l),d2          ; volume
                move.b  $3(a2,d0.l),d1          ; flags
                move.w  FadeLevel(pc),d0        ; minus the fade,
                cmp.w   d0,d2           ; volume above the fade?
                bgt.b   .4A5DE          ; yes: volume - fade
                move.w  #$1,d2                  ; at least 1
                bra.b   .4A5E0
.4A5DE:
                sub.w   d0,d2
.4A5E0:
                move.w  d2,$8(a3)               ; AUDxVOL
                adda.w  #$10,a3                 ; next Paula channel
                addq.w  #$2,a1                  ; next song row entry
                move.w  ChannelBit(pc),d0  ; this channel's DMA bit
                lea.l   DmaOffMask(pc),a0
                btst    #$0,d1                  ; flags bit 0 clear:
                bne.b   .4A5FA          ; (set: keep playing)
                add.w   d0,(a0)                 ; retrigger this channel next row
.4A5FA:
                asl.w   #$1,d0                  ; next channel's DMA bit
                move.w  d0,-$2(a0)      ; (ChannelBit)
                dbra    d4,.4A550       ; the next channel
                movea.w DmaChannels(pc),a0      ; DMA on
                move.w  a0,(CUSTOM+DMACON).l
                lea.l   (CUSTOM+AUD0LC).l,a3  ; a3 back at channel 0
                rts
JingleState:
                dc.w    $0000,$0000,$0000,$0000
ChannelBit:
                dc.w    $0000
DmaOffMask:
                dc.w    $0000
RowPhase:
                dc.w    $0000
LastPeriods:
                dc.w    $0000,$0000,$0000,$0000
; Song: rows of (pattern.b, transpose.b) for each channel (4 channels = 8
; bytes a row, 2 channels = 4), ending with $FF.  Every pattern is 24 rows,
; so all channels step through their patterns together (the end test reads
; pattern 0's terminator).
JingleSequence:
                dc.w    $0100,$071D,$0B0D,$0725,$0200,$081D,$0C0D,$0825
                dc.w    $0300,$071E,$0B0F,$0727,$0400,$081E,$0C0F,$0827
                dc.w    $0500,$0720,$0B11,$0729,$0600,$0820,$0C11,$0829
                dc.w    $0300,$071E,$0B0F,$0727,$0400,$081E,$0C0F,$0827
                dc.w    $0100,$091D,$0B0D,$0925,$0200,$0A1D,$0C0D,$0A25
                dc.w    $0300,$091E,$0B0F,$0927,$0400,$0A1E,$0C0F,$0A27
                dc.w    $0500,$0920,$0B11,$0929,$0600,$0A20,$0C11,$0A29
                dc.w    $0300,$091E,$0D00,$0927,$0400,$0A1E,$0D03,$0A27
                dc.w    $0E19,$0000,$110D,$110D,$0F00,$0000,$1200,$1400
                dc.w    $0920,$0000,$110D,$110D,$1000,$0000,$1200,$1400
                dc.w    $0916,$0000,$110A,$110A,$1816,$0000,$1300,$1500
                dc.w    $1816,$0000,$110A,$110A,$0A16,$0000,$1300,$1500
                dc.w    $0E19,$0000,$110D,$110D,$0F00,$0000,$1200,$1400
                dc.w    $0920,$0000,$110D,$110D,$1600,$0000,$1200,$1400
                dc.w    $1700,$0000,$110A,$110A,$1822,$0000,$1300,$1500
                dc.w    $1822,$0000,$110A,$110A,$0A22,$0000,$1300,$1500
                dc.w    $091E,$1C0D,$0B19,$1112,$1900,$1C0D,$0C19,$1112
                dc.w    $0920,$1C0D,$0B1B,$1114,$1A00,$1C0D,$0C1B,$1114
                dc.w    $0E29,$1C0D,$1111,$1111,$1B00,$1C0D,$110F,$110F
                dc.w    $0925,$1C0D,$0B0D,$110D,$0A25,$1C14,$0C0D,$110D
                dc.w    $0E2A,$0E25,$1F12,$1F19,$0E29,$0E25,$1F11,$1F14
                dc.w    $0E27,$0E20,$1F0F,$1F20,$1D00,$1E00,$2000,$1120
                dc.w    $FFFF
; Patterns: $62 (98) bytes each = 24 rows of 4 bytes, ending $FF $FF.
;   +0 sample number (SampleTable)   +2 volume (0-64, minus the fade level)
;   +1 note (PeriodTable index, plus the song's transpose); bit 7 set =
;      slide: period = last period +/- (note & $7F), +3 bit 7 = direction
;   +3 flags: bit 0 set = keep playing (the new sample start/length is only
;      queued, so an attack sample can run into a loop sample: e.g. 8 then
;      9); bit 0 clear = DMA off on the in-between call, then on again:
;      the note is retriggered.
; One row is played every second call (25 per second from the VBL).
; Pattern 0 is silence.
NoteTable:
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $FFFF,$0819,$2C01,$0919,$2C01,$0919,$2C01,$0919
                dc.w    $2C01,$0919,$2201,$0919,$1800,$0814,$2C01,$0914
                dc.w    $2C01,$0914,$2C01,$0914,$2C01,$0914,$2201,$0914
                dc.w    $1800,$081D,$2C01,$091D,$2C01,$091D,$2C01,$091D
                dc.w    $2C01,$091D,$2201,$091D,$1800,$0819,$2C01,$0919
                dc.w    $2C01,$0919,$2C01,$0919,$2C01,$0919,$2201,$0919
                dc.w    $1800,$FFFF,$0819,$2C01,$0919,$2201,$0919,$2C01
                dc.w    $0919,$2C01,$0919,$2201,$0919,$1800,$0814,$2C01
                dc.w    $0914,$2201,$0914,$2C01,$0914,$2C01,$0914,$2201
                dc.w    $0914,$1800,$081D,$2C01,$091D,$2201,$091D,$2C01
                dc.w    $091D,$2C01,$091D,$2201,$091D,$1800,$0819,$2C01
                dc.w    $0919,$2201,$0919,$1800,$0814,$2C01,$0914,$2201
                dc.w    $0914,$1800,$FFFF,$081B,$2C01,$091B,$2C01,$091B
                dc.w    $2C01,$091B,$2C01,$091B,$2201,$091B,$1800,$0816
                dc.w    $2C01,$0916,$2C01,$0916,$2C01,$0916,$2C01,$0916
                dc.w    $2201,$0916,$1800,$081E,$2C01,$091E,$2C01,$091E
                dc.w    $2C01,$091E,$2C01,$091E,$2201,$091E,$1800,$081B
                dc.w    $2C01,$091B,$2C01,$091B,$2C01,$091B,$2C01,$091B
                dc.w    $2201,$091B,$1800,$FFFF,$081B,$2C01,$091B,$2C01
                dc.w    $091B,$2C01,$091B,$2C01,$091B,$2201,$091B,$1800
                dc.w    $0816,$2C01,$0916,$2C01,$0916,$2C01,$0916,$2C01
                dc.w    $0916,$2201,$0916,$1800,$081E,$2C01,$091E,$2C01
                dc.w    $091E,$2C01,$091E,$2C01,$091E,$2201,$091E,$1800
                dc.w    $081B,$2C01,$091B,$2201,$091B,$1800,$0816,$2C01
                dc.w    $0916,$2201,$0916,$1800,$FFFF,$081D,$2C01,$091D
                dc.w    $2C01,$091D,$2C01,$091D,$2C01,$091D,$2201,$091D
                dc.w    $1800,$0818,$2C01,$0918,$2C01,$0918,$2C01,$0918
                dc.w    $2C01,$0918,$2201,$0918,$1800,$0820,$2C01,$0920
                dc.w    $2C01,$0920,$2C01,$0920,$2C01,$0920,$2201,$0920
                dc.w    $1800,$081D,$2C01,$091D,$2C01,$091D,$2C01,$091D
                dc.w    $2C01,$091D,$2201,$091D,$1800,$FFFF,$081D,$2C01
                dc.w    $091D,$2C01,$091D,$2C01,$091D,$2C01,$091D,$2201
                dc.w    $091D,$1800,$0818,$2C01,$0918,$2C01,$0918,$2C01
                dc.w    $0918,$2C01,$0918,$2201,$0918,$1800,$0820,$2C01
                dc.w    $0920,$2C01,$0920,$2C01,$0920,$2C01,$0920,$2201
                dc.w    $0920,$1800,$081D,$2C01,$091D,$2201,$091D,$1800
                dc.w    $0818,$2C01,$0918,$2201,$0718,$1800,$FFFF,$0700
                dc.w    $2C01,$0700,$2C01,$0700,$2C01,$0700,$2201,$0700
                dc.w    $1801,$0700,$0E01,$0700,$0401,$0700,$0401,$0700
                dc.w    $0401,$0700,$0401,$0700,$0401,$0700,$0401,$0700
                dc.w    $2C01,$0700,$2C01,$0700,$2C01,$0700,$2201,$0700
                dc.w    $1801,$0700,$0E01,$0700,$0401,$0700,$0401,$0700
                dc.w    $0401,$0700,$0401,$0700,$0401,$0700,$0401,$FFFF
                dc.w    $0700,$2C01,$0700,$2C01,$0700,$2C01,$0700,$2201
                dc.w    $0700,$1801,$0700,$0E01,$0700,$0401,$0700,$0401
                dc.w    $0700,$0401,$0700,$0401,$0700,$0401,$0700,$0401
                dc.w    $0700,$2C01,$0700,$2C01,$0700,$2C01,$0700,$2201
                dc.w    $0700,$1801,$0700,$0E01,$0700,$0401,$0700,$0401
                dc.w    $0700,$0401,$0700,$2C01,$0700,$2201,$0700,$1801
                dc.w    $FFFF,$0500,$2C01,$0581,$2C81,$0581,$2C01,$0581
                dc.w    $2C01,$0581,$2C81,$0581,$2C81,$0581,$2C01,$0581
                dc.w    $2C01,$0581,$2C81,$0581,$2C81,$0581,$2C01,$0581
                dc.w    $2C01,$0581,$2C81,$0581,$2C81,$0581,$2C01,$0581
                dc.w    $2C01,$0581,$2C81,$0581,$2C81,$0581,$2C01,$0581
                dc.w    $2C01,$0581,$2C81,$0581,$2C81,$0581,$2C01,$0581
                dc.w    $2C01,$FFFF,$0581,$2C81,$0581,$2C81,$0581,$2C01
                dc.w    $0581,$2C01,$0581,$2A81,$0581,$2881,$0581,$2601
                dc.w    $0581,$2401,$0581,$2281,$0581,$2081,$0581,$1E01
                dc.w    $0581,$1C01,$0581,$1A81,$0581,$1881,$0581,$1601
                dc.w    $0581,$1401,$0581,$1281,$0581,$1081,$0581,$0E01
                dc.w    $0581,$0C01,$0581,$0A81,$0581,$0881,$0581,$0601
                dc.w    $0581,$0401,$FFFF,$0100,$4001,$0200,$4001,$0200
                dc.w    $4001,$0200,$4001,$0200,$4001,$0200,$4001,$0200
                dc.w    $4001,$0200,$4001,$0200,$4001,$0200,$4001,$0200
                dc.w    $4001,$0200,$4001,$0200,$4001,$0200,$4001,$0200
                dc.w    $4001,$0200,$4001,$0200,$4001,$0200,$4001,$0200
                dc.w    $4001,$0200,$4001,$0200,$4001,$0200,$4001,$0200
                dc.w    $4001,$0200,$4001,$FFFF,$0200,$4001,$0200,$4001
                dc.w    $0200,$4001,$0200,$4001,$0200,$4001,$0200,$4001
                dc.w    $0200,$4001,$0200,$4001,$0200,$4001,$0200,$3C01
                dc.w    $0200,$3801,$0200,$3401,$0200,$3001,$0200,$2C01
                dc.w    $0200,$2801,$0200,$2401,$0200,$2001,$0200,$1C01
                dc.w    $0200,$1801,$0200,$1401,$0200,$1001,$0200,$0C01
                dc.w    $0200,$0801,$0200,$0400,$FFFF,$010F,$4001,$020F
                dc.w    $4001,$020F,$4001,$020F,$4001,$020F,$4001,$020F
                dc.w    $4001,$020F,$4001,$020F,$4001,$020F,$4001,$020F
                dc.w    $4001,$020F,$4001,$020F,$2C00,$0111,$4001,$0211
                dc.w    $4001,$0211,$4001,$0211,$4001,$0211,$4001,$0211
                dc.w    $4001,$0211,$4001,$0211,$4001,$0211,$4001,$0211
                dc.w    $4001,$0211,$4001,$0211,$2C00,$FFFF,$0500,$2C01
                dc.w    $0581,$2C81,$0581,$2C01,$0581,$2C01,$0581,$2C81
                dc.w    $0581,$2C81,$0581,$2C01,$0581,$2C01,$0581,$2C81
                dc.w    $0581,$2C81,$0581,$2C01,$0581,$2C01,$0581,$2C81
                dc.w    $0581,$2C81,$0581,$2C01,$0581,$2C01,$0581,$2C81
                dc.w    $0581,$2C81,$0581,$2C01,$0581,$2C01,$0581,$2C81
                dc.w    $0581,$2281,$0581,$1801,$0581,$0E01,$FFFF,$0518
                dc.w    $2C01,$0581,$2C81,$0581,$2C01,$0581,$2C01,$0581
                dc.w    $2C81,$0581,$2C81,$0581,$2C01,$0581,$2C01,$0581
                dc.w    $2C81,$0581,$2281,$0581,$1801,$0581,$0E01,$0519
                dc.w    $2C01,$0581,$2C81,$0581,$2C01,$0581,$2C01,$0581
                dc.w    $2C81,$0581,$2C81,$0581,$2C01,$0581,$2C01,$0581
                dc.w    $2C81,$0581,$2281,$0581,$1801,$0581,$0E01,$FFFF
                dc.w    $0581,$2C81,$0581,$2C81,$0581,$2C01,$0581,$2C01
                dc.w    $0581,$2A81,$0581,$2881,$0581,$2601,$0581,$2401
                dc.w    $0581,$2281,$0581,$2081,$0581,$1E01,$0581,$1C01
                dc.w    $0514,$2C01,$0581,$2C81,$0581,$2C01,$0581,$2C01
                dc.w    $0581,$2C81,$0581,$2C81,$0581,$2C01,$0581,$2C01
                dc.w    $0581,$2C81,$0581,$2281,$0581,$1801,$0581,$0E01
                dc.w    $FFFF,$0100,$4001,$0200,$4001,$0200,$4001,$0200
                dc.w    $4001,$0200,$4001,$0200,$4001,$0200,$4001,$0200
                dc.w    $4001,$0200,$4001,$0200,$4001,$0200,$3601,$0200
                dc.w    $2C00,$0100,$4001,$0200,$4001,$0200,$4001,$0200
                dc.w    $4001,$0200,$4001,$0200,$4001,$0200,$4001,$0200
                dc.w    $4001,$0200,$4001,$0200,$4001,$0200,$3601,$0200
                dc.w    $2C00,$FFFF,$051D,$2C01,$051D,$2C01,$051D,$2C01
                dc.w    $051D,$2C01,$051D,$2C01,$051D,$2C01,$051D,$2C01
                dc.w    $051D,$2C01,$051D,$2C01,$051D,$2C01,$051D,$2201
                dc.w    $051D,$1800,$010D,$4001,$020D,$4001,$020D,$4001
                dc.w    $020D,$4001,$020D,$4001,$020D,$4001,$020D,$4001
                dc.w    $020D,$4001,$020D,$4001,$020D,$4001,$020D,$3601
                dc.w    $020D,$2C00,$FFFF,$051D,$2C01,$051D,$2C01,$051D
                dc.w    $2C01,$051D,$2C01,$051D,$2C01,$051D,$2C01,$051D
                dc.w    $2C01,$051D,$2C01,$051D,$2C01,$051D,$2C01,$051D
                dc.w    $2201,$051D,$1800,$010A,$4001,$020A,$4001,$020A
                dc.w    $4001,$020A,$4001,$020A,$4001,$020A,$4001,$020A
                dc.w    $4001,$020A,$4001,$020A,$4001,$020A,$4001,$020A
                dc.w    $3601,$020A,$2C00,$FFFF,$0525,$2C01,$0525,$2C01
                dc.w    $0525,$2C01,$0525,$2C01,$0525,$2C01,$0525,$2C01
                dc.w    $0525,$2C01,$0525,$2C01,$0525,$2C01,$0525,$2C01
                dc.w    $0525,$2201,$0525,$1800,$010D,$4001,$020D,$4001
                dc.w    $020D,$4001,$020D,$4001,$020D,$4001,$020D,$4001
                dc.w    $020D,$4001,$020D,$4001,$020D,$4001,$020D,$4001
                dc.w    $020D,$3601,$020D,$2C00,$FFFF,$0522,$2C01,$0522
                dc.w    $2C01,$0522,$2C01,$0522,$2C01,$0522,$2C01,$0522
                dc.w    $2C01,$0522,$2C01,$0522,$2C01,$0522,$2C01,$0522
                dc.w    $2C01,$0522,$2C01,$0522,$1800,$010A,$4001,$020A
                dc.w    $4001,$020A,$4001,$020A,$4001,$020A,$4001,$020A
                dc.w    $4001,$020A,$4001,$020A,$4001,$020A,$4001,$020A
                dc.w    $4001,$020A,$3601,$020A,$2C00,$FFFF,$0581,$2601
                dc.w    $0581,$2401,$0581,$2281,$0581,$2081,$0581,$1E01
                dc.w    $0581,$1C01,$0522,$2C01,$0581,$2C81,$0581,$2C01
                dc.w    $0581,$2C01,$0581,$2C81,$0581,$2C81,$0581,$2C01
                dc.w    $0581,$2C01,$0581,$2C81,$0581,$2281,$0581,$1801
                dc.w    $0581,$0E01,$0524,$2C01,$0581,$2C81,$0581,$2C01
                dc.w    $0581,$2C01,$0581,$2281,$0581,$1881,$FFFF,$0522
                dc.w    $2C01,$0581,$2C81,$0581,$2201,$0524,$2C01,$0581
                dc.w    $2C81,$0581,$2201,$0522,$2C01,$0581,$2C01,$0581
                dc.w    $2C81,$0581,$2C81,$0581,$2C01,$0581,$2C01,$0581
                dc.w    $2C81,$0581,$2C81,$0581,$2C01,$0581,$2C01,$0581
                dc.w    $2C81,$0581,$2C81,$0581,$2C01,$0581,$2C01,$0581
                dc.w    $2C81,$0581,$2C81,$0581,$2C01,$0581,$2C01,$FFFF
                dc.w    $0581,$2C81,$0581,$2C81,$0581,$2C01,$0581,$2C01
                dc.w    $0581,$2C81,$0581,$2C81,$0581,$2C01,$0581,$2C01
                dc.w    $0581,$2C81,$0581,$2C81,$0581,$2C01,$0581,$2C01
                dc.w    $0581,$2C81,$0581,$2C81,$0581,$2C01,$0581,$2C01
                dc.w    $0581,$2C81,$0581,$2C81,$0581,$2C01,$0581,$2C01
                dc.w    $0581,$2C81,$0581,$2C81,$0581,$2C01,$0581,$2C01
                dc.w    $FFFF,$0581,$2C81,$0581,$2C81,$0581,$2C01,$0581
                dc.w    $2C01,$0581,$2C81,$0581,$2C81,$0581,$2C01,$0581
                dc.w    $2C01,$0581,$2C81,$0581,$2C81,$0581,$2C01,$0581
                dc.w    $2C01,$0581,$2C81,$0581,$2C81,$0581,$2C01,$0581
                dc.w    $2201,$0581,$1881,$0581,$0E81,$0520,$2C01,$0581
                dc.w    $2C81,$0581,$2C01,$0522,$2C01,$0581,$2C81,$0581
                dc.w    $2C01,$FFFF,$0581,$2C81,$0581,$2C81,$0581,$2C01
                dc.w    $0581,$2C01,$0581,$2C81,$0581,$2C81,$0581,$2C01
                dc.w    $0581,$2C01,$0581,$2C81,$0581,$2281,$0581,$1801
                dc.w    $0581,$0E01,$0525,$2C01,$0581,$2C81,$0581,$2201
                dc.w    $0581,$2201,$0581,$1881,$0581,$0E81,$0527,$2C01
                dc.w    $0581,$2C81,$0581,$2201,$0581,$2201,$0581,$1881
                dc.w    $0581,$0E81,$FFFF,$0529,$2C01,$0581,$2C01,$0581
                dc.w    $2C81,$0581,$2C81,$0581,$2C01,$0581,$2C01,$0581
                dc.w    $2C81,$0581,$2C81,$0581,$2C01,$0581,$2201,$0581
                dc.w    $1881,$0581,$0E81,$0527,$2C01,$0581,$2C01,$0581
                dc.w    $2C81,$0581,$2C81,$0581,$2C01,$0581,$2C01,$0581
                dc.w    $2C81,$0581,$2C81,$0581,$2C01,$0581,$2201,$0581
                dc.w    $1881,$0581,$0E81,$FFFF,$0500,$2201,$0581,$2201
                dc.w    $0581,$2281,$0581,$2281,$0581,$2201,$0581,$2201
                dc.w    $0581,$2281,$0581,$2281,$0581,$2201,$0581,$1801
                dc.w    $0581,$0E81,$0581,$0481,$0500,$2201,$0581,$2201
                dc.w    $0581,$2281,$0581,$2281,$0581,$2201,$0581,$2201
                dc.w    $0581,$2281,$0581,$2281,$0581,$2201,$0581,$1801
                dc.w    $0581,$0E81,$0581,$0481,$FFFF,$0525,$2C01,$0581
                dc.w    $2C01,$0581,$2C81,$0581,$2C81,$0581,$2C01,$0581
                dc.w    $2C01,$0581,$2C81,$0581,$2C81,$0581,$2C01,$0581
                dc.w    $2201,$0581,$1881,$0581,$0E81,$0524,$2C01,$0581
                dc.w    $2C01,$0581,$2C81,$0581,$2C81,$0581,$2C01,$0581
                dc.w    $2C01,$0581,$2C81,$0581,$2C81,$0581,$2C01,$0581
                dc.w    $2201,$0581,$1881,$0581,$0E81,$FFFF,$0520,$2C01
                dc.w    $0581,$2C01,$0581,$2C81,$0581,$2C81,$0581,$2C01
                dc.w    $0581,$2C01,$0581,$2C81,$0581,$2C81,$0581,$2C01
                dc.w    $0581,$2201,$0581,$1881,$0581,$0E81,$0520,$2C01
                dc.w    $0581,$2C01,$0581,$2C81,$0581,$2C81,$0581,$2C01
                dc.w    $0581,$2C01,$0581,$2C81,$0581,$2C81,$0581,$2C01
                dc.w    $0581,$2201,$0581,$1881,$0581,$0E81,$FFFF,$0100
                dc.w    $4001,$0200,$4001,$0200,$4001,$0200,$4001,$0200
                dc.w    $4001,$0200,$4001,$0200,$4001,$0200,$4001,$0200
                dc.w    $4001,$0200,$4001,$0200,$4001,$0200,$4001,$0200
                dc.w    $4001,$0200,$4001,$0200,$4001,$0200,$4001,$0200
                dc.w    $4001,$0200,$4001,$0200,$4001,$0200,$4001,$0200
                dc.w    $4001,$0200,$4001,$0200,$4001,$0200,$2C00,$FFFF
                dc.w    $010D,$4001,$020D,$4001,$020D,$4001,$020D,$4001
                dc.w    $020D,$4001,$020D,$4001,$020D,$4001,$020D,$4001
                dc.w    $020D,$4001,$020D,$4001,$020D,$4001,$020D,$2C00
                dc.w    $010C,$4001,$020C,$4001,$020C,$4001,$020C,$4001
                dc.w    $020C,$4001,$020C,$4001,$020C,$4001,$020C,$4001
                dc.w    $020C,$4001,$020C,$4001,$020C,$4001,$020C,$2C00
                dc.w    $FFFF
; Samples: 8 bytes each - offset.l from Samples, 0.w, length.w (words).
SampleTable:
                dc.w    $0000,$0000,$0000,$0001,$0000,$0044,$0000,$0780
                dc.w    $0000,$0F44,$0000,$0040,$0000,$0FC4,$0000,$0100
                dc.w    $0000,$0004,$0000,$0020,$0000,$12EC,$0000,$0010
                dc.w    $0000,$11EC,$0000,$0080,$0000,$130C,$0000,$0010
                dc.w    $0000,$132C,$0000,$04B0,$0000,$1C8C,$0000,$0310
; 43 Amiga periods, 1440 .. 127 (index 9 = 856 = ProTracker C-1).
PeriodTable:
                dc.w    $05A0,$054C,$0500,$04B8,$0474,$0434,$03F8,$03C0
                dc.w    $038A,$0358,$0328,$02FA,$02D0,$02A6,$0280,$025C
                dc.w    $023A,$021A,$01FC,$01E0,$01C5,$01AC,$0194,$017D
                dc.w    $0168,$0153,$0140,$012E,$011D,$010D,$00FE,$00F0
                dc.w    $00E2,$00D6,$00CA,$00BE,$00B4,$00AA,$00A0,$0097
                dc.w    $008F,$0087,$007F
Samples:
                dc.w    $0000,$0000,$FFFE,$FEFC,$FAF6,$F1ED,$E9E6,$E1DB
                dc.w    $D6D3,$D9F5,$2E6E,$7F79,$4927,$2742,$5856,$412B
                dc.w    $2023,$2728,$231E,$1C1E,$2122,$2427,$2B2F,$312C
                dc.w    $16D5,$9381,$81AE,$D2D1,$B49B,$9CB4,$D1E2,$E6E6
                dc.w    $E9F1,$FAFE,$02FF,$02F3,$EBE9,$E5E2,$1A44,$3C3B
                dc.w    $3735,$3230,$2F2D,$2A29,$2725,$2321,$1F1E,$1C1B
                dc.w    $1917,$1614,$1311,$0F0E,$0D0B,$0B09,$0807,$0604
                dc.w    $0302,$01FF,$FEFD,$FCFB,$FBFA,$F9F8,$F7F6,$F5F4
                dc.w    $F3F2,$F2F2,$F0F0,$EDA7,$959C,$9F9F,$A0A1,$A3A4
                dc.w    $A5A6,$A8DA,$321F,$181A,$1716,$1412,$100F,$0E0C
                dc.w    $0B0A,$0807,$0605,$0301,$0000,$FFFD,$FDFC,$FBF9
                dc.w    $F8F8,$F7F6,$F5F4,$F3F2,$F2F2,$F0F0,$F0EF,$EEEE
                dc.w    $EDED,$ECEC,$EBEA,$E9E9,$E9E8,$E8E8,$1852,$4D41
                dc.w    $3F3F,$3C3A,$3735,$3331,$2F2D,$2B2A,$2826,$2422
                dc.w    $201F,$1D1B,$1918,$1615,$1312,$1010,$0E0D,$0B0A
                dc.w    $0907,$0605,$0403,$0201,$00FF,$FEFD,$FCFB,$FAF9
                dc.w    $F8F7,$F6F6,$F5F4,$E8AE,$999C,$A2A4,$A4A5,$A7A8
                dc.w    $A9AB,$ADE8,$302C,$1C19,$1B19,$1714,$1312,$1110
                dc.w    $0E0D,$0B09,$0807,$0604,$0302,$0100,$0000,$FDFC
                dc.w    $FBFA,$F9F8,$F7F7,$F6F5,$F4F4,$F3F2,$F1F1,$EFEF
                dc.w    $EFEE,$EDED,$EDEC,$ECEB,$EBEA,$EAED,$224F,$5346
                dc.w    $3F3D,$3D3B,$3835,$3332,$302E,$2C2A,$2826,$2422
                dc.w    $1F1F,$1D1C,$1A19,$1715,$1413,$1110,$0E0D,$0C0B
                dc.w    $0908,$0605,$0504,$0202,$FFFF,$00FD,$FCFB,$FAF9
                dc.w    $F9F8,$F7F7,$F5F5,$DDAF,$9C9B,$A0A5,$A7A7,$A8A9
                dc.w    $ABAC,$B3EE,$2A33,$2319,$1818,$1816,$1412,$0F0F
                dc.w    $0E0C,$0B0A,$0807,$0605,$0402,$01FF,$FF00,$FEFD
                dc.w    $FBFA,$F9F8,$F8F7,$F6F5,$F5F4,$F3F3,$F2F1,$F1F0
                dc.w    $EFEF,$EEED,$EDEC,$ECEB,$EBEB,$EAF5,$254A,$534B
                dc.w    $413C,$3A39,$3736,$3330,$2F2D,$2B29,$2725,$2422
                dc.w    $201F,$1D1B,$1A18,$1615,$1412,$100F,$0E0C,$0B0A
                dc.w    $0908,$0605,$0403,$0200,$FFFF,$FEFD,$FCFB,$FAF9
                dc.w    $F9F8,$F7F7,$F5F3,$D6B2,$A09B,$9EA3,$A7A9,$AAAB
                dc.w    $ACAD,$BAEF,$2233,$2C1F,$1615,$1516,$1412,$100F
                dc.w    $0D0D,$0B09,$0807,$0604,$0302,$0100,$FFFE,$FEFD
                dc.w    $FBFA,$F9F8,$F7F6,$F6F6,$F4F4,$F3F2,$F1F1,$F0F0
                dc.w    $F0EE,$EEED,$EDEC,$ECEB,$EBEB,$EAFC,$2444,$514E
                dc.w    $453D,$3836,$3534,$332F,$2E2C,$2A28,$2624,$2321
                dc.w    $1F1E,$1C1A,$1917,$1614,$1211,$100E,$0D0C,$0B0A
                dc.w    $0807,$0605,$0303,$0100,$00FF,$FEFD,$FCFB,$FAF9
                dc.w    $F9F8,$F7F6,$F6EE,$D2B5,$A49E,$9EA1,$A5A9,$ABAC
                dc.w    $AEAF,$C0EC,$192F,$2F26,$1C15,$1212,$1312,$100F
                dc.w    $0D0B,$0A09,$0706,$0504,$0302,$0100,$FFFE,$FDFB
                dc.w    $FAFA,$F9F8,$F7F6,$F6F5,$F4F3,$F3F2,$F1EF,$EFF0
                dc.w    $EFEE,$EEED,$EDEC,$ECEB,$EAEA,$ED01,$223D,$4B4D
                dc.w    $4841,$3A35,$3231,$2F30,$2D2B,$2826,$2523,$211F
                dc.w    $1E1D,$1B19,$1816,$1513,$120F,$100E,$0D0B,$0A09
                dc.w    $0706,$0504,$0302,$0100,$FFFF,$FEFD,$FCFB,$FAF9
                dc.w    $F9F8,$F7F6,$F5EA,$D1B9,$A9A2,$9FA1,$A4A8,$AAAE
                dc.w    $AFB3,$C6EB,$1128,$2F2A,$2119,$1310,$100F,$0F0E
                dc.w    $0D0C,$0A08,$0706,$0504,$0301,$0000,$FEFE,$FDFC
                dc.w    $FBFA,$F9F8,$F7F6,$F5F5,$F4F3,$F3F2,$F1F0,$F0F0
                dc.w    $EFEF,$EEEE,$EDEC,$ECEC,$EBEB,$F004,$1F36,$454B
                dc.w    $4943,$3C35,$312E,$2C2C,$2B29,$2826,$2422,$201F
                dc.w    $1D1C,$1B18,$1716,$1413,$1110,$0F0E,$0C0B,$0A09
                dc.w    $0807,$0504,$0302,$0100,$00FF,$FDFD,$FCFB,$FAFA
                dc.w    $F9F8,$F7F6,$F3E6,$D1BC,$AEA6,$A3A3,$A4A8,$ABAE
                dc.w    $B0B6,$CAEB,$0B22,$2C2C,$271E,$1611,$0E0C,$0C0C
                dc.w    $0C0B,$0908,$0706,$0403,$02FF,$FFFF,$FEFD,$FCFC
                dc.w    $FBFA,$F9F8,$F7F6,$F6F5,$F4F3,$F2F2,$F1F1,$F0F0
                dc.w    $F0EF,$EEEE,$EDEC,$ECEB,$EBEC,$F407,$1D2F,$4046
                dc.w    $4744,$3E39,$332F,$2C29,$2827,$2625,$2322,$1F1E
                dc.w    $1D1B,$1A18,$1715,$1412,$1010,$100E,$0C0B,$0A08
                dc.w    $0706,$0504,$0302,$01FF,$FF00,$FEFD,$FCFB,$FBF9
                dc.w    $F8F8,$F7F6,$F1E4,$D1C0,$B3AC,$A7A5,$A6A7,$AAAD
                dc.w    $B0B9,$CDE9,$051B,$272B,$2822,$1B14,$0F0C,$0A09
                dc.w    $0909,$0808,$0706,$0403,$0201,$00FF,$FEFE,$FCFB
                dc.w    $FBFB,$F9F8,$F7F6,$F5F5,$F4F4,$F3F2,$F2F1,$F0F0
                dc.w    $EFEF,$EEEF,$EEED,$ECEC,$ECEE,$F708,$1B2D,$3A42
                dc.w    $4544,$3F3B,$3630,$2C29,$2625,$2423,$2220,$1F1E
                dc.w    $1D1B,$1918,$1615,$1312,$1110,$0E0D,$0C0A,$0908
                dc.w    $0706,$0504,$0302,$0101,$00FE,$FEFD,$FCFB,$FAFA
                dc.w    $F9F8,$F8F6,$EFE3,$D2C3,$B7B0,$ABA8,$A8A9,$ABAD
                dc.w    $B1BC,$CFE7,$0015,$2229,$2926,$201A,$130E,$0B09
                dc.w    $0807,$0706,$0605,$0503,$0301,$00FF,$FEFD,$FCFB
                dc.w    $FAF9,$F9F8,$F8F7,$F6F5,$F4F4,$F3F2,$F2F2,$F1EF
                dc.w    $EFF0,$F0F0,$EEEE,$EDED,$EDF0,$FA09,$1A29,$353D
                dc.w    $4142,$3F3D,$3732,$2E2A,$2725,$2221,$1F1F,$1E1D
                dc.w    $1B1A,$1817,$1614,$1312,$110F,$0E0D,$0B0A,$0908
                dc.w    $0706,$0504,$0302,$0100,$FFFF,$FEFD,$FCFB,$FAFA
                dc.w    $F9F8,$F8F5,$EEE0,$D3C6,$BBB3,$AEAB,$AAAA,$ABAE
                dc.w    $B2BD,$CEE4,$FA0E,$1D25,$2827,$231E,$1812,$0E0A
                dc.w    $0706,$0505,$0404,$0303,$0201,$00FF,$FFFD,$FDFC
                dc.w    $FAFA,$F9F8,$F8F7,$F6F5,$F5F4,$F4F4,$F3F2,$F2F1
                dc.w    $F1EF,$EFEF,$EFEE,$EEEE,$F0F3,$FD0A,$1826,$3038
                dc.w    $3E40,$3F3D,$3935,$302C,$2824,$2220,$1F1D,$1C1B
                dc.w    $1A19,$1817,$1514,$1312,$100F,$0E0C,$0B0A,$0908
                dc.w    $0705,$0504,$0301,$0000,$00FE,$FEFD,$FCFB,$FAFA
                dc.w    $F9F8,$F7F4,$ECE0,$D4C9,$BFB8,$B3AF,$AEAD,$AEB0
                dc.w    $B4BF,$CEE1,$F508,$1720,$2526,$2521,$1C16,$120D
                dc.w    $0907,$0503,$0302,$0202,$0101,$0100,$FFFF,$FDFD
                dc.w    $FBFB,$FAF9,$F8F8,$F7F6,$F6F5,$F4F4,$F3F3,$F2F2
                dc.w    $F1F1,$F0EF,$EFEF,$EFEF,$F0F5,$FE0A,$1723,$2D34
                dc.w    $3A3D,$3D3C,$3A36,$322E,$2A26,$2320,$1F1D,$1B1A
                dc.w    $1918,$1716,$1514,$1211,$100F,$0D0C,$0B0A,$0808
                dc.w    $0706,$0504,$0302,$0100,$FFFE,$FEFD,$FDFC,$FBFA
                dc.w    $FAF9,$F7F3,$EBE0,$D6CC,$C3BB,$B6B3,$B1B0,$AFB1
                dc.w    $B6BF,$CEDF,$F202,$111B,$2125,$2523,$1F1A,$1610
                dc.w    $0D09,$0704,$0302,$0100,$0001,$00FF,$FFFF,$FEFD
                dc.w    $FCFC,$FBFA,$F9F8,$F7F7,$F6F5,$F5F4,$F4F3,$F2F2
                dc.w    $F2F1,$EFF0,$F0F0,$EFEF,$F2F8,$000B,$161F,$2930
                dc.w    $3639,$3B3B,$3936,$332F,$2C28,$2421,$1E1C,$1A19
                dc.w    $1817,$1515,$1313,$110F,$0F0F,$0D0C,$0C0A,$0908
                dc.w    $0706,$0404,$0302,$0000,$FFFF,$FEFE,$FCFC,$FBFA
                dc.w    $FAF9,$F6F1,$EAE0,$D7CD,$C5BF,$BAB7,$B4B2,$B2B5
                dc.w    $BAC2,$CFDF,$EFFE,$0C16,$1E22,$2423,$201D,$1914
                dc.w    $100C,$0906,$0402,$02FF,$FF00,$00FF,$FFFE,$FEFD
                dc.w    $FDFC,$FBFA,$FAF9,$F8F7,$F6F6,$F5F4,$F4F4,$F4F3
                dc.w    $F2F2,$F1F1,$F0F1,$F0F1,$F5FA,$010B,$151F,$272D
                dc.w    $3336,$3838,$3836,$332F,$2C28,$2522,$1F1D,$1B18
                dc.w    $1715,$1513,$1211,$110F,$0F0E,$0D0C,$0C0A,$0908
                dc.w    $0706,$0403,$0302,$0100,$00FF,$FEFD,$FDFC,$FBFB
                dc.w    $FAF8,$F5F0,$E9E0,$D8CF,$C8C2,$BEBA,$B7B6,$B6B8
                dc.w    $BDC5,$D0DE,$EDFB,$0812,$1A1F,$2122,$211F,$1B17
                dc.w    $130F,$0B09,$0603,$0100,$00FF,$FFFE,$FDFE,$FDFD
                dc.w    $FCFC,$FBFB,$FAFA,$F9F8,$F7F6,$F6F6,$F4F4,$F4F3
                dc.w    $F3F2,$F2F1,$F1F1,$EFF2,$F6FC,$030C,$151D,$252B
                dc.w    $3034,$3636,$3635,$3330,$2D2A,$2623,$1F1E,$1B19
                dc.w    $1715,$1412,$1211,$0F0F,$0E0D,$0D0C,$0B09,$0808
                dc.w    $0706,$0504,$0302,$0100,$00FF,$FEFE,$FDFC,$FBFB
                dc.w    $FAF8,$F5EF,$E8DF,$D9D1,$CBC5,$C0BD,$BAB8,$B8BB
                dc.w    $C0C8,$D2DE,$EBF8,$040E,$161B,$1F1F,$201F,$1C19
                dc.w    $1511,$0F0B,$0805,$0301,$FFFF,$FEFD,$FDFC,$FDFC
                dc.w    $FCFB,$FBFB,$FAF9,$F9F8,$F8F7,$F7F5,$F5F4,$F5F4
                dc.w    $F3F2,$F2F1,$F1F0,$F1F3,$F7FD,$040C,$141C,$2329
                dc.w    $2D31,$3334,$3434,$3230,$2D2A,$2724,$211E,$1C19
                dc.w    $1715,$1311,$1010,$0F0E,$0D0C,$0C0B,$0A0A,$0808
                dc.w    $0706,$0504,$0302,$0101,$FFFF,$FFFE,$FEFD,$FCFB
                dc.w    $FAF8,$F4EF,$E8E0,$DAD3,$CDC7,$C3C0,$BDBB,$BCBF
                dc.w    $C3CA,$D4DF,$EBF6,$010A,$1218,$1C1E,$1F1E,$1D1A
                dc.w    $1714,$100D,$0A07,$0503,$FF00,$FEFD,$FCFC,$FBFB
                dc.w    $FBFA,$FAFA,$FAF9,$F9F8,$F7F7,$F6F6,$F6F5,$F4F3
                dc.w    $F3F3,$F2F2,$F2F1,$F2F5,$F9FF,$050C,$141B,$2127
                dc.w    $2B2E,$3031,$3232,$302F,$2C2A,$2725,$211F,$1C19
                dc.w    $1715,$1312,$1010,$0E0D,$0C0C,$0B0A,$0A09,$0807
                dc.w    $0606,$0504,$0403,$0201,$0000,$FFFE,$FEFD,$FCFB
                dc.w    $FAF7,$F3ED,$E7E0,$DAD4,$CFCA,$C5C2,$BFBE,$BEC1
                dc.w    $C6CD,$D6E0,$EBF5,$FF08,$0F14,$191C,$1D1D,$1C1A
                dc.w    $1815,$120F,$0B08,$0603,$0100,$00FD,$FCFC,$FBFB
                dc.w    $FAFA,$FAFA,$F9F9,$F8F8,$F7F7,$F7F6,$F6F5,$F5F4
                dc.w    $F4F4,$F4F3,$F2F2,$F3F6,$FA00,$060D,$131A,$1F24
                dc.w    $292C,$2E2F,$3030,$302E,$2C2A,$2724,$2220,$1D19
                dc.w    $1715,$1311,$100F,$0E0D,$0C0B,$0A0A,$0908,$0807
                dc.w    $0606,$0404,$0403,$0201,$FF00,$00FD,$FDFD,$FCFB
                dc.w    $F9F6,$F2ED,$E7E1,$DBD5,$D0CB,$C7C4,$C2C1,$C2C5
                dc.w    $CAD0,$D8E1,$EBF4,$FE06,$0C12,$1619,$1B1C,$1B1A
                dc.w    $1815,$1210,$0D0A,$0705,$0200,$FFFE,$FDFC,$FBFA
                dc.w    $FAFA,$F9F9,$F9F8,$F8F8,$F8F7,$F7F7,$F6F5,$F5F4
                dc.w    $F4F3,$F3F3,$F2F3,$F5F7,$FC00,$070E,$1319,$1F23
                dc.w    $272A,$2C2E,$2F2F,$2E2D,$2B29,$2725,$221F,$1D1A
                dc.w    $1715,$1412,$100F,$0E0D,$0C0B,$0A09,$0808,$0706
                dc.w    $0505,$0504,$0302,$0201,$FF00,$FFFE,$FEFD,$FCFB
                dc.w    $F9F5,$F1EC,$E7DF,$DBD5,$D0CD,$C9C6,$C4C4,$C5C8
                dc.w    $CDD3,$DAE2,$EBF4,$FC03,$0A10,$1416,$191A,$1A19
                dc.w    $1716,$1310,$0E0A,$0806,$0401,$00FF,$FEFC,$FBFA
                dc.w    $FAF9,$F9F9,$F8F7,$F7F7,$F7F7,$F7F6,$F6F5,$F5F4
                dc.w    $F4F3,$F4F3,$F3F4,$F7FA,$FE03,$080E,$1319,$1E22
                dc.w    $2629,$2B2C,$2E2E,$2D2C,$2A29,$2724,$211F,$1D1A
                dc.w    $1816,$1412,$0F10,$0E0C,$0B0A,$0A09,$0707,$0706
                dc.w    $0605,$0303,$0203,$0201,$FFFF,$00FE,$FDFD,$FCFA
                dc.w    $F8F5,$F0EB,$E6E0,$DBD6,$D1CD,$CAC7,$C6C6,$C8CA
                dc.w    $CFD5,$DCE3,$EBF4,$FC02,$090E,$1215,$1819,$1918
                dc.w    $1715,$1210,$0E0C,$0806,$0402,$00FF,$FDFC,$FCFB
                dc.w    $FAF9,$F8F8,$F8F8,$F8F8,$F7F7,$F7F6,$F6F6,$F5F5
                dc.w    $F4F4,$F4F4,$F4F5,$F8FB,$0004,$090E,$1319,$1D21
                dc.w    $2527,$292B,$2C2C,$2C2B,$2927,$2624,$211F,$1C1A
                dc.w    $1816,$1412,$100F,$0E0C,$0A0A,$0908,$0706,$0605
                dc.w    $0404,$0403,$0202,$0100,$00FF,$FFFE,$FDFD,$FCF9
                dc.w    $F7F3,$EFEA,$E4E0,$DBD6,$D2CE,$CCCA,$C8C9,$CACD
                dc.w    $D2D8,$DEE5,$EDF4,$FB01,$070C,$1013,$1617,$1716
                dc.w    $1614,$1210,$0E0C,$0907,$0503,$0100,$FFFD,$FBFB
                dc.w    $FAF9,$F9F8,$F8F8,$F7F7,$F7F7,$F6F6,$F6F5,$F5F5
                dc.w    $F5F4,$F4F4,$F5F6,$F9FD,$0105,$0A0F,$1418,$1D1F
                dc.w    $2326,$282A,$2B2A,$2A2A,$2827,$2523,$201F,$1D1A
                dc.w    $1816,$1412,$0F0E,$0D0B,$0A0A,$0807,$0706,$0504
                dc.w    $0404,$0302,$0100,$0000,$00FF,$FEFE,$FDFC,$FBF9
                dc.w    $F6F2,$EEE9,$E4E0,$DCD7,$D4CF,$CDCB,$CBCB,$CDCF
                dc.w    $D3DA,$DFE6,$EDF4,$FB01,$060B,$0F12,$1416,$1616
                dc.w    $1514,$1210,$0E0C,$0A08,$0604,$0200,$FFFE,$FCFB
                dc.w    $FAFA,$F9F9,$F8F8,$F7F7,$F7F7,$F6F6,$F6F6,$F6F5
                dc.w    $F5F5,$F4F5,$F7F8,$FAFE,$0106,$0A0F,$1418,$1C20
                dc.w    $2325,$2728,$2929,$2828,$2726,$2422,$201E,$1C1A
                dc.w    $1816,$1412,$0F0E,$0D0B,$0A08,$0807,$0605,$0505
                dc.w    $0303,$0202,$0100,$FFFF,$0000,$FEFE,$FEFC,$FAF8
                dc.w    $F5F1,$EDE8,$E4E0,$DBD7,$D3D0,$CFCD,$CDCE,$D0D2
                dc.w    $D6DC,$E1E8,$EFF6,$FC01,$060B,$0E11,$1314,$1514
                dc.w    $1413,$1210,$0F0C,$0A08,$0604,$0200,$FFFE,$FCFB
                dc.w    $FAFA,$FAF9,$F9F8,$F7F7,$F7F6,$F6F6,$F5F5,$F5F5
                dc.w    $F6F5,$F5F6,$F7F9,$FBFF,$0308,$0C10,$1419,$1C1F
                dc.w    $2224,$2627,$2727,$2727,$2624,$2321,$1F1E,$1B19
                dc.w    $1715,$1311,$0F0E,$0C0B,$0A09,$0807,$0505,$0404
                dc.w    $0303,$0202,$0100,$FF00,$00FF,$FEFD,$FDFC,$FAF7
                dc.w    $F4EF,$ECE7,$E3DF,$DCD8,$D4D2,$D0D0,$CECF,$D2D5
                dc.w    $D9DF,$E4EA,$F0F6,$FC01,$060A,$0E0F,$1213,$1414
                dc.w    $1413,$120F,$0E0D,$0B08,$0605,$0300,$00FE,$FDFC
                dc.w    $FBFA,$F9F9,$F8F8,$F7F7,$F7F6,$F6F5,$F6F6,$F5F5
                dc.w    $F5F5,$F5F6,$F8FA,$FD00,$0409,$0D11,$1519,$1C1E
                dc.w    $2123,$2425,$2626,$2625,$2423,$2220,$1E1D,$1B18
                dc.w    $1615,$1211,$100E,$0C0B,$0A08,$0706,$0504,$0303
                dc.w    $0201,$0101,$00FF,$00FF,$FFFE,$FEFD,$FCFB,$F9F6
                dc.w    $F2EE,$EBE8,$E3DF,$DCD8,$D5D2,$D1D1,$D0D2,$D5D8
                dc.w    $DCE0,$E6EC,$F2F7,$FD02,$060A,$0D10,$1112,$1313
                dc.w    $1312,$1110,$0E0C,$0A08,$0604,$0301,$00FF,$FEFC
                dc.w    $FBFB,$FAF9,$F8F7,$F7F7,$F7F7,$F6F6,$F6F6,$F6F5
                dc.w    $F5F5,$F5F7,$F8FB,$FE01,$050A,$0E11,$1519,$1C1E
                dc.w    $2022,$2324,$2525,$2524,$2422,$211F,$1E1C,$1A17
                dc.w    $1614,$120F,$0F0D,$0B0A,$0909,$0706,$0504,$0302
                dc.w    $0201,$0101,$0000,$FFFF,$FF00,$FDFD,$FBFA,$F8F5
                dc.w    $F2F0,$EBE6,$E3E0,$DCD9,$D5D3,$D2D2,$D2D4,$D6DA
                dc.w    $DFE3,$E8EE,$F3F8,$FD02,$0609,$0C0F,$1012,$1213
                dc.w    $1212,$0F0F,$0D0B,$0A09,$0605,$0302,$00FF,$FEFC
                dc.w    $FBFA,$F9F8,$F7F7,$F7F7,$F6F6,$F6F6,$F5F5,$F5F5
                dc.w    $F4F5,$F6F7,$F9FC,$0003,$060A,$0E12,$1518,$1B1E
                dc.w    $1F22,$2223,$2424,$2423,$2221,$201E,$1C1B,$1817
                dc.w    $1513,$1110,$0F0D,$0C0A,$0907,$0605,$0404,$0303
                dc.w    $0202,$0100,$0000,$FFFF,$FEFE,$FDFD,$FCFA,$F7F4
                dc.w    $F1ED,$EAE6,$E2E0,$DBD9,$D6D4,$D3D4,$D5D6,$D9DD
                dc.w    $E0E5,$EAEF,$F4F9,$FE03,$0609,$0D0E,$0F11,$1212
                dc.w    $1211,$0F0F,$0D0B,$0A07,$0605,$0301,$0000,$FEFD
                dc.w    $FBFA,$FAF9,$F8F8,$F7F7,$F7F6,$F6F6,$F5F5,$F5F5
                dc.w    $F5F5,$F6F8,$FBFE,$0104,$080B,$0F12,$1518,$1B1D
                dc.w    $1F20,$2223,$2323,$2222,$2120,$1F1D,$1B1A,$1816
                dc.w    $1413,$110F,$0E0D,$0B09,$0807,$0605,$0404,$0302
                dc.w    $0201,$0100,$0000,$FFFE,$FEFE,$FDFC,$FBF9,$F6F3
                dc.w    $F0ED,$E9E5,$E2DF,$DBD9,$D7D5,$D5D6,$D7D9,$DBDF
                dc.w    $E2E7,$ECF0,$F5FA,$FF03,$060A,$0C0E,$0F0F,$0F11
                dc.w    $0F0F,$0F0E,$0C0B,$0908,$0604,$0302,$00FF,$FDFC
                dc.w    $FBFA,$F9F9,$F8F8,$F7F7,$F6F6,$F6F6,$F6F5,$F5F5
                dc.w    $F5F6,$F7F9,$FBFE,$0205,$080C,$1012,$1518,$1B1D
                dc.w    $1F20,$1F21,$2222,$2221,$201F,$1D1C,$1A19,$1816
                dc.w    $1412,$1010,$0E0C,$0B09,$0807,$0605,$0404,$0302
                dc.w    $0101,$0100,$00FF,$FEFE,$FEFE,$FDFC,$FAF8,$F5F2
                dc.w    $EFEC,$E8E5,$E2DE,$DCDA,$D8D7,$D6D7,$D9DB,$DEE1
                dc.w    $E5E9,$EEF3,$F7FC,$FF04,$0709,$0C0E,$0F10,$1010
                dc.w    $100F,$0E0D,$0C0B,$0907,$0504,$0301,$FFFF,$FDFC
                dc.w    $FBFA,$FAFA,$F9F8,$F7F7,$F6F6,$F5F6,$F5F5,$F5F5
                dc.w    $F5F7,$F8FB,$FD00,$0306,$090D,$0F13,$1619,$1B1D
                dc.w    $1E20,$2021,$2121,$2020,$1F1E,$1D1B,$1A19,$1715
                dc.w    $1312,$100F,$0D0C,$0A09,$0707,$0605,$0404,$0302
                dc.w    $0101,$00FF,$00FF,$FFFE,$FEFE,$FCFB,$F9F7,$F4F1
                dc.w    $EEEB,$E7E3,$E1DE,$DCDA,$D9D8,$D8D9,$DBDC,$DFE3
                dc.w    $E7EB,$EFF4,$F9FD,$0004,$0709,$0C0D,$0E10,$100F
                dc.w    $0F0E,$0D0D,$0C0A,$0807,$0604,$0200,$FFFE,$FDFC
                dc.w    $FCFA,$FAF9,$F9F8,$F7F7,$F6F6,$F6F6,$F5F5,$F5F6
                dc.w    $F7F8,$FAFC,$FD00,$0306,$090D,$0F13,$1619,$1B1D
                dc.w    $1E20,$2021,$2121,$2020,$1F1E,$1D1B,$1A19,$1715
                dc.w    $1312,$100F,$0D0C,$0A09,$0707,$0605,$0404,$0302
                dc.w    $0101,$00FF,$00FF,$FFFE,$FEFE,$FCFB,$F9F7,$F4F1
                dc.w    $EEEB,$E7E3,$E1DE,$DCDA,$D9D8,$D8D9,$DBDC,$DFE3
                dc.w    $E7EB,$EFF4,$F9FD,$0004,$0709,$0C0D,$0E10,$100F
                dc.w    $0F0E,$0D0D,$0C0A,$0807,$0604,$0200,$FFFE,$FDFC
                dc.w    $FCFA,$FAF9,$F9F8,$F7F7,$F6F6,$F6F6,$F5F5,$F5F6
                dc.w    $F7F8,$FAFC,$F900,$000A,$07F9,$E7E7,$DCD1,$CEB4
                dc.w    $B1AD,$B4C3,$CEE0,$0332,$5769,$6C69,$5E44,$270E
                dc.w    $0000,$00F9,$FDFD,$030E,$03F6,$EEE3,$DCD9,$C6BC
                dc.w    $B1AD,$B4C3,$C6E3,$0732,$5365,$6C69,$5E44,$2707
                dc.w    $0000,$FDF9,$F9FD,$0A0A,$00F9,$E7E3,$DCD1,$C3BC
                dc.w    $ADB1,$B8BC,$CAE7,$0A32,$5361,$7069,$5E44,$200A
                dc.w    $0300,$FDF9,$F200,$0A03,$00F6,$EBEB,$DCD1,$C6B4
                dc.w    $B1B4,$B8B8,$CAE7,$0E32,$4F65,$7070,$6141,$200E
                dc.w    $0000,$FDF2,$F903,$0707,$00F2,$F6E7,$DCD1,$C3B8
                dc.w    $B8B4,$B4BC,$CAEB,$0E32,$4C61,$7074,$5E3D,$2407
                dc.w    $0700,$F6F2,$FD00,$0A03,$FDF9,$F2E7,$DCCE,$BCBC
                dc.w    $B4B4,$B1B8,$CAEB,$0E2F,$4C5E,$7470,$5E3D,$1D0E
                dc.w    $0AFD,$F2F6,$FD07,$0700,$00FD,$EEEB,$DCCA,$C3BC
                dc.w    $B8B4,$ADB4,$CEEB,$0E2B,$4865,$7470,$5E3A,$1D15
                dc.w    $07FD,$F2F2,$000A,$0303,$00F9,$F6EB,$D9CA,$C3BF
                dc.w    $BCB1,$ADBC,$CEF2,$0E2B,$4C69,$7477,$5A36,$2415
                dc.w    $07FD,$F2F6,$0303,$0300,$FDFD,$F6E7,$D5CA,$C3C3
                dc.w    $B4B1,$ADB8,$D1F2,$072B,$4C65,$7F74,$533A,$2715
                dc.w    $0AF9,$F2FD,$0003,$0300,$FD00,$F2E7,$D5CA,$C6BF
                dc.w    $B4AD,$ADBC,$D5EB,$0A2B,$4869,$7F6C,$573A,$271D
                dc.w    $03F6,$F6FD,$0007,$0000,$00FD,$F6E3,$D1CE,$CABF
                dc.w    $B8A9,$ADBF,$D1EE,$0A24,$4C70,$776C,$533A,$2F19
                dc.w    $00F9,$F6FD,$0300,$0000,$0000,$F2E0,$D1CE,$C6C3
                dc.w    $B1A9,$B1BC,$D1F2,$0324,$4F6C,$7B69,$4F3D,$2F12
                dc.w    $03F9,$F600,$0000,$0000,$0000,$EEE0,$D1D1,$CABF
                dc.w    $ADAD,$ADBC,$D9EB,$0027,$4F70,$7761,$5341,$2B15
                dc.w    $00F9,$F900,$0003,$0003,$0300,$EEDC,$D1D5,$CAB8
                dc.w    $B1A9,$ADC3,$D5E7,$0327,$5374,$7065,$5741,$2B12
                dc.w    $00F9,$FD00,$0000,$0003,$03FD,$EED9,$D9D5,$C3BC
                dc.w    $ADA6,$B1C3,$CEE7,$0027,$5A6C,$6C65,$5741,$2F0E
                dc.w    $00F9,$FD00,$FDFD,$0003,$03FD,$E3E0,$DCD1,$C6BC
                dc.w    $A9A9,$B1BF,$D1E0,$002F,$5765,$7061,$5A44,$2B0E
                dc.w    $00FD,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$6463,$2E6C
                dc.w    $2024,$6639,$3030,$3030,$3061,$2C24,$F900,$07E7
                dc.w    $DCCE,$B1B4,$CE03,$576C,$5E27,$0000,$FD03,$03EE
                dc.w    $DCC6,$B1B4,$C607,$536C,$5E27,$00FD,$F90A,$00E7
                dc.w    $DCC3,$ADB8,$CA0A,$5370,$5E20,$03FD,$F20A,$00EB
                dc.w    $DCC6,$B1B8,$CA0E,$4F70,$6120,$00FD,$F907,$00F6
                dc.w    $DCC3,$B8B4,$CA0E,$4C70,$5E24,$07F6,$FD0A,$FDF2
                dc.w    $DCBC,$B4B1,$CA0E,$4C74,$5E1D,$0AF2,$FD07,$00EE
                dc.w    $DCC3,$B8AD,$CE0E,$4874,$5E1D,$07F2,$0003,$00F6
                dc.w    $D9C3,$BCAD,$CE0E,$4C74,$5A24,$07F2,$0303,$FDF6
                dc.w    $D5C3,$B4AD,$D107,$4C7F,$5327,$0AF2,$0003,$FDF2
                dc.w    $D5C6,$B4AD,$D50A,$487F,$5727,$03F6,$0000,$00F6
                dc.w    $D1CA,$B8AD,$D10A,$4C77,$532F,$00F6,$0300,$00F2
                dc.w    $D1C6,$B1B1,$D103,$4F7B,$4F2F,$03F6,$0000,$00EE
                dc.w    $D1CA,$ADAD,$D900,$4F77,$532B,$00F9,$0000,$03EE
                dc.w    $D1CA,$B1AD,$D503,$5370,$572B,$00FD,$0000,$03EE
                dc.w    $D9C3,$ADB1,$CE00,$5A6C,$572F,$00FD,$FD00,$03E3
                dc.w    $DCC6,$A9B1,$D100,$5770,$5A2B,$0000,$F0FD,$022F
                dc.w    $545E,$5311,$D7C4,$C2B5,$B5DF,$F8FC,$ECDD,$DFEA
                dc.w    $0738,$4B28,$2110,$0E13,$FCEF,$DFE6,$FFFE,$FAF1
                dc.w    $E9E1,$D6D9,$2E7F,$4927,$5841,$2027,$231C,$2124
                dc.w    $2B31,$1693,$81D2,$B49C,$D1E6,$E9FA,$0704,$F2F7
                dc.w    $0C29,$424D,$4F42,$2500,$E4C7,$B1A7,$ACC0,$DAFB
                dc.w    $1737,$4B52,$5040,$20FB,$DFC7,$B1AC,$B3C9,$E201
                dc.w    $1C3A,$4E53,$4F3A,$1BF7,$DFC4,$B3B0,$B9CF,$E908
                dc.w    $213B,$4E51,$4B36,$14F2,$DAC2,$B3B4,$BED3,$EC0A
                dc.w    $253E,$4C4E,$472E,$0EEE,$D8C1,$B4B7,$C3D6,$F20D
                dc.w    $273E,$4B4B,$4329,$08ED,$D5BE,$B4BB,$C7DD,$F913
                dc.w    $2B3E,$4B49,$3E23,$03E8,$D1BE,$B6BE,$CCE2,$FC18
                dc.w    $2E3F,$4947,$3A20,$00E5,$D0BD,$B9C4,$D2E6,$001B
                dc.w    $2E3F,$4743,$341A,$FAE3,$CEBD,$BBC8,$D5EA,$061C
                dc.w    $303E,$443F,$3013,$F8DF,$CBBD,$BDCB,$D9EF,$071E
                dc.w    $2F3D,$423B,$2B0F,$F4DC,$CBBE,$C0CE,$DDF3,$0A20
                dc.w    $313D,$4037,$280B,$F0DB,$C9C0,$C4D1,$E1F7,$0E22
                dc.w    $313C,$3D34,$2309,$EDD8,$C9C2,$C6D5,$E5FA,$1022
                dc.w    $313B,$3B31,$1F04,$EBD8,$C9C3,$C9D8,$E9FD,$1423
                dc.w    $3039,$382D,$1C01,$E7D7,$C9C5,$CCDC,$EB01,$1524
                dc.w    $3037,$3529,$17FD,$E4D6,$CAC7,$D1DF,$EF04,$1624
                dc.w    $3036,$3227,$13FA,$E4D5,$CBCA,$D5E3,$F207,$1925
                dc.w    $2F35,$3024,$10F9,$E2D4,$CCCD,$D7E5,$F609,$1B25
                dc.w    $2E33,$2D1F,$0DF5,$E1D3,$CCCE,$DAE8,$F80C,$1C25
                dc.w    $2D31,$2B1D,$09F4,$DED3,$CDD0,$DCEA,$FA0F,$1E25
                dc.w    $2D30,$281A,$08F0,$DCD2,$CED2,$DFEE,$FE11,$1F26
                dc.w    $2D2F,$2518,$05ED,$DBD2,$CFD4,$E2EF,$0111,$1F26
                dc.w    $2D2D,$2215,$01EC,$DAD2,$D1D6,$E3F2,$0514,$2026
                dc.w    $2C2B,$1F12,$01EA,$D7D2,$D2D7,$E5F5,$0515,$1F25
                dc.w    $2B29,$1C0F,$FEE7,$D7D3,$D3D9,$E8F6,$0816,$2025
                dc.w    $2A27,$1B0E,$FCE6,$D7D4,$D5DB,$EBFA,$0A18,$2126
                dc.w    $2925,$180D,$F9E4,$D7D5,$D7DE,$EEFB,$0C18,$2025
                dc.w    $2822,$160B,$F8E3,$D8D7,$D9E0,$EFFD,$0D19,$2025
                dc.w    $2721,$1408,$F5E2,$D8D8,$DAE1,$F2FF,$0F1A,$2023
                dc.w    $251F,$1206,$F4E0,$D8D8,$DBE4,$F402,$0F1A,$2023
                dc.w    $231E,$1104,$F3E0,$D9D9,$DDE6,$F604,$101C,$2022
                dc.w    $221C,$1004,$F0DF,$DADB,$DEE9,$F805,$111C,$2021
                dc.w    $201A,$0F01,$EDDF,$DBDC,$DFEB,$FA06,$111B,$1F1F
                dc.w    $1E17,$0DFE,$ECDF,$DCDD,$E0EC,$FC07,$121B,$1F1F
                dc.w    $1D16,$0CFE,$ECDF,$DDDD,$E1EF,$FE08,$121C,$1E1E
                dc.w    $1B16,$0BFB,$EBDF,$DEDF,$E4F0,$FF08,$131C,$1E1C
                dc.w    $1A14,$09FB,$EAE1,$DFE0,$E5F2,$0109,$131C,$1D1B
                dc.w    $1913,$09F9,$E9E1,$DFE0,$E6F4,$0109,$121B,$1B19
                dc.w    $1712,$07F7,$E9E1,$E0E1,$E8F5,$020A,$141B,$1B18
                dc.w    $1711,$06F6,$EAE2,$E1E2,$EAF8,$020B,$141B,$1A18
                dc.w    $1611,$05F5,$E9E2,$E2E3,$EBF7,$020A,$151A,$1817
                dc.w    $160F,$04F6,$EAE3,$E2E5,$ECF9,$020A,$141A,$1716
                dc.w    $160E,$02F4,$EAE4,$E3E5,$EDF9,$020B,$1519,$1615
                dc.w    $150D,$00F4,$EAE4,$E3E6,$EFFB,$020B,$1519,$1515
                dc.w    $150D,$01F4,$EBE4,$E3E7,$F1FB,$030C,$1619,$1615
                dc.w    $150D,$01F4,$EBE4,$E4E8,$F1FC,$030C,$1517,$1515
                dc.w    $150B,$FFF4,$EBE4,$E4E8,$F1FB,$030C,$1416,$1415
                dc.w    $130A,$FFF4,$EAE3,$E4E9,$F2FC,$040D,$1516,$1516
                dc.w    $1409,$FEF4,$EAE4,$E5EA,$F2FC,$030D,$1415,$1516
                dc.w    $1308,$FFF5,$EAE3,$E5EB,$F3FB,$040E,$1415,$1517
                dc.w    $1308,$FFF5,$EAE3,$E6EC,$F3FC,$050E,$1415,$1617
                dc.w    $1207,$FEF4,$E8E3,$E5EC,$F2FC,$040E,$1414,$1617
                dc.w    $1106,$FEF3,$E8E3,$E7EB,$F3FB,$050E,$1315,$1717
                dc.w    $1106,$FEF3,$E7E3,$E7EC,$F2FD,$060F,$1415,$1818
                dc.w    $1006,$FFF2,$E7E2,$E7EC,$F3FC,$060F,$1416,$1817
                dc.w    $1006,$FEF1,$E6E3,$E7ED,$F3FC,$070F,$1517,$1917
                dc.w    $1006,$FDF1,$E6E3,$E7EB,$F3FD,$060F,$1517,$1916
                dc.w    $0F05,$FCEE,$E3E3,$E6EB,$F4FD,$0811,$1619,$1A17
                dc.w    $0F07,$FCEF,$E5E4,$E7EC,$F4FF,$080F,$1618,$1916
                dc.w    $0F06,$FCEE,$E6E5,$E8EC,$F5FF,$070E,$1417,$1815
                dc.w    $0E06,$FBEF,$E6E6,$E8ED,$F5FE,$060C,$1316,$1614
                dc.w    $0E07,$FCEF,$E8E7,$E9EE,$F6FE,$050C,$1316,$1614
                dc.w    $0E07,$FCF0,$E8E8,$EAEE,$F6FE,$050C,$1316,$1513
                dc.w    $0F06,$FCF0,$E9E8,$EAEE,$F7FE,$040C,$1315,$1513
                dc.w    $0E07,$FBEF,$EAE9,$EAEF,$F7FE,$040B,$1215,$1513
                dc.w    $0D06,$FAF0,$E9E8,$EAEF,$F7FD,$040C,$1215,$1413
                dc.w    $0D05,$FBF0,$E9E8,$EBEF,$F7FE,$040C,$1214,$1513
                dc.w    $0D05,$F9F0,$E9E8,$EBF1,$F8FE,$060E,$1315,$1513
                dc.w    $0D04,$F9EF,$E9E8,$EBF1,$F8FE,$050E,$1314,$1513
                dc.w    $0C03,$F8EF,$E9E9,$ECF2,$F9FE,$060F,$1315,$1513
                dc.w    $0C02,$F7EF,$E9E9,$ECF2,$F8FE,$070F,$1315,$1513
                dc.w    $0B01,$F6EC,$E8E8,$ECF2,$F9FF,$0911,$1415,$1612
                dc.w    $0A01,$F6EC,$E8E8,$EDF4,$FA00,$0A11,$1516,$1611
                dc.w    $09FF,$F5EC,$E7E8,$EDF4,$FA01,$0B12,$1416,$1610
                dc.w    $08FE,$F4EB,$E6E8,$EEF4,$FB02,$0B12,$1416,$1510
                dc.w    $06FC,$F2E9,$E6E8,$EEF5,$FC03,$0D13,$1517,$150F
                dc.w    $05FC,$F1E9,$E6E9,$EFF6,$FD05,$0E14,$1617,$150D
                dc.w    $04FB,$EFE7,$E5EA,$F0F7,$FE07,$0F14,$1718,$140C
                dc.w    $03F9,$EFE7,$E6EA,$F1F8,$0009,$1115,$1717,$130A
                dc.w    $00F8,$EDE5,$E5EA,$F1F9,$0109,$1115,$1717,$1208
                dc.w    $FFF6,$ECE5,$E5EA,$F2FA,$020B,$1216,$1717,$1008
                dc.w    $FEF5,$EBE4,$E6EB,$F4FB,$040C,$1317,$1816,$0F06
                dc.w    $FDF3,$E9E4,$E6ED,$F4FD,$060D,$1317,$1715,$0E04
                dc.w    $FCF2,$E7E3,$E7EE,$F6FE,$070E,$1417,$1814,$0D03
                dc.w    $FAF0,$E8E4,$E8EF,$F700,$0910,$1517,$1713,$0A00
                dc.w    $F8EE,$E6E4,$E9EF,$F803,$0A11,$1618,$1813,$0900
                dc.w    $F7ED,$E6E4,$EAF1,$FB04,$0D12,$1619,$1711,$08FE
                dc.w    $F6EC,$E4E4,$EAF2,$FB06,$0E13,$1719,$160F,$06FC
                dc.w    $F4EA,$E4E5,$EBF3,$FD08,$0E13,$1718,$150E,$04FB
                dc.w    $F2E9,$E4E6,$ECF4,$FF09,$1014,$1718,$150D,$03F9
                dc.w    $F1E9,$E4E7,$EDF7,$000B,$1115,$1718,$130B,$01F7
                dc.w    $EFE8,$E4E7,$EFF8,$030D,$1216,$1817,$1209,$FFF6
                dc.w    $EEE6,$E4E8,$F0FA,$050E,$1316,$1816,$1007,$FCF4
                dc.w    $ECE5,$E4E9,$F1FB,$070F,$1316,$1715,$0E05,$FCF2
                dc.w    $EBE5,$E5EA,$F3FE,$0810,$1416,$1714,$0D04,$F9F1
                dc.w    $EAE5,$E6EC,$F500,$0B12,$1517,$1713,$0C02,$F9F0
                dc.w    $E9E5,$E7ED,$F701,$0C13,$1517,$1611,$0A01,$F7EE
                dc.w    $E8E5,$E7EF,$F804,$0D13,$1516,$150F,$08FF,$F5ED
                dc.w    $E8E6,$E9F1,$FA05,$0E14,$1516,$140E,$06FD,$F3EC
                dc.w    $E7E6,$EAF2,$FB07,$1115,$1616,$130C,$05FB,$F3EC
                dc.w    $E7E7,$EBF5,$FE09,$1216,$1616,$120B,$03FA,$F1EB
                dc.w    $E7E7,$EDF6,$FF0B,$1316,$1615,$1109,$01F8,$F0E9
                dc.w    $E7E8,$EEF7,$020C,$1416,$1513,$0E07,$FFF7,$EEE9
                dc.w    $E8E9,$F0F9,$040D,$1517,$1513,$0E05,$FDF5,$EDE9
                dc.w    $E8EA,$F1FB,$050F,$1617,$1412,$0C04,$FDF4,$EDE9
                dc.w    $E8EB,$F3FC,$0711,$1616,$1411,$0A03,$FBF2,$ECE9
                dc.w    $EAED,$F5FF,$0912,$1716,$130F,$0901,$F9F2,$EBE9
                dc.w    $EAEE,$F600,$0912,$1716,$120D,$06FF,$F8F0,$EAE9
                dc.w    $EBEF,$F803,$0C14,$1715,$110B,$05FD,$F7EF,$EAE9
                dc.w    $ECF1,$FA05,$0D14,$1715,$100B,$04FC,$F5EF,$EAEA
                dc.w    $EDF2,$FC06,$0F15,$1713,$0E09,$02FB,$F4EE,$EAEB
                dc.w    $EEF4,$FD08,$1016,$1713,$0D07,$00F9,$F3EE,$EAEB
                dc.w    $F0F6,$000A,$1116,$1611,$0B06,$FFF8,$F2ED,$EBEC
                dc.w    $F1F8,$010B,$1216,$1611,$0B05,$FDF6,$F2ED,$EBEE
                dc.w    $F2F9,$040C,$1317,$1510,$0903,$FCF6,$F1ED,$ECEF
                dc.w    $F3FB,$040D,$1316,$140F,$0801,$FBF5,$F1ED,$ECF0
                dc.w    $F5FC,$060E,$1316,$130D,$0500,$F9F4,$F0ED,$EDF1
                dc.w    $F7FE,$080F,$1415,$120B,$05FE,$F8F3,$F0ED,$EEF2
                dc.w    $F800,$0910,$1515,$1109,$03FD,$F7F3,$F0EE,$EFF3
                dc.w    $FA01,$0A10,$1414,$1009,$01FC,$F6F2,$F0EE,$F0F5
                dc.w    $FB03,$0B11,$1413,$0F07,$00FA,$F5F2,$F0EF,$F1F6
                dc.w    $FC04,$0B11,$1412,$0D05,$FEF9,$F4F1,$F0EF,$F2F7
                dc.w    $FE06,$0C11,$1311,$0B04,$FDF8,$F4F1,$F0F1,$F4F9
                dc.w    $FF06,$0E12,$1310,$0A02,$FDF8,$F4F2,$F1F2,$F4FB
                dc.w    $0008,$0E12,$120F,$0801,$FBF7,$F3F2,$F2F3,$F6FC
                dc.w    $0108,$0F12,$120E,$07FF,$FAF6,$F2F2,$F2F3,$F7FD
                dc.w    $0309,$0F12,$110D,$06FE,$F9F5,$F2F2,$F3F4,$F8FD
                dc.w    $0309,$0F11,$100C,$05FD,$F9F5,$F3F3,$F4F6,$FA00
                dc.w    $050B,$0F11,$0F0B,$04FC,$F8F5,$F3F4,$F5F6,$FB00
                dc.w    $060B,$0F10,$0E09,$02FB,$F7F5,$F4F4,$F6F8,$FC01
                dc.w    $060B,$0F0F,$0D07,$00FA,$F6F4,$F4F5,$F7F9,$FD02
                dc.w    $060B,$0F0F,$0C06,$FFFA,$F6F4,$F4F6,$F8FA,$FE03
                dc.w    $070B,$0E0E,$0B06,$FFF9,$F6F5,$F5F7,$F9FB,$FF04
                dc.w    $080B,$0D0D,$0904,$FDF9,$F6F5,$F6F8,$F9FC,$0004
                dc.w    $080B,$0D0C,$0803,$FDF8,$F5F5,$F7F8,$FAFD,$0004
                dc.w    $070A,$0C0A,$0702,$FBF7,$F5F5,$F7F9,$FBFD,$0104
                dc.w    $080A,$0B0A,$0601,$FBF7,$F6F6,$F8FA,$FCFF,$0205
                dc.w    $070A,$0A09,$0500,$FAF7,$F6F7,$F9FB,$FDFF,$0305
                dc.w    $0709,$0A08,$05FF,$FAF7,$F7F7,$FAFC,$FD00,$0205
                dc.w    $0709,$0908,$04FF,$F9F7,$F7F8,$FBFD,$FE00,$0205
                dc.w    $0709,$0907,$02FE,$F9F7,$F7F9,$FBFD,$FF00,$0204
                dc.w    $0608,$0806,$03FE,$FAF8,$F8FA,$FDFE,$0001,$0305
                dc.w    $0607,$0705,$02FE,$FAF9,$FAFB,$FEFF,$0001,$0304
                dc.w    $0506,$0604,$01FD,$FAF9,$FAFC,$FEFF,$0001,$0203
                dc.w    $0405,$0503,$00FD,$FAF9,$FAFC,$FE00,$0001,$0203
                dc.w    $0405,$0403,$00FE,$FBFA,$FBFD,$0000,$0001,$0102
                dc.w    $0304,$0403,$01FE,$FBFB,$FCFE,$0101,$0000,$0102
                dc.w    $0303,$0302,$01FE,$FCFC,$FDFF,$0101,$0000,$0101
                dc.w    $0203,$0302,$00FE,$FCFC,$FEFF,$0100,$FFFF,$FF00
                dc.w    $0002,$0202,$00FE,$FDFD,$FE00,$0100,$0100,$FFFF
                dc.w    $FFFF,$0002,$0202,$01FF,$FEFE,$FF00,$0101,$FFFE
                dc.w    $FEFF,$0002,$0202,$0100,$FFFF,$0001,$0201,$FFFD
                dc.w    $FDFE,$0001,$0202,$0200,$FF00,$0101,$0100,$FEFD
                dc.w    $FDFD,$FF01,$0303,$0200,$FF00,$0101,$01FF,$FDFC
                dc.w    $FCFE,$0002,$0303,$0301,$0001,$0101,$00FE,$FCFB
                dc.w    $FBFC,$FE01,$0304,$0402,$0102,$0202,$01FE,$FCFB
                dc.w    $FBFC,$FF02,$0405,$0403,$0302,$0201,$00FD,$FBFA
                dc.w    $FAFC,$FF02,$0405,$0504,$0202,$0201,$FFFC,$FAF9
                dc.w    $FAFC,$FF02,$0405,$0504,$0302,$0101,$FEFB,$F9F8
                dc.w    $F9FC,$FF03,$0506,$0605,$0403,$0100,$FDFA,$F8F8
                dc.w    $F9FC,$0004,$0607,$0705,$0402,$01FF,$FDF9,$F8F7
                dc.w    $F9FC,$0004,$0708,$0806,$0403,$01FF,$FCF9,$F7F7
                dc.w    $F9FC,$0105,$0709,$0807,$0402,$00FD,$FBF7,$F6F6
                dc.w    $F8FC,$0105,$0809,$0906,$0402,$FFFD,$F9F6,$F5F6
                dc.w    $F9FD,$0206,$090B,$0907,$0402,$FFFC,$F9F6,$F5F6
                dc.w    $F9FE,$0307,$0A0C,$0B08,$0402,$FEFB,$F8F5,$F4F5
                dc.w    $F9FE,$0408,$0B0C,$0A07,$0401,$FDFA,$F7F4,$F3F5
                dc.w    $F9FF,$050A,$0C0D,$0B07,$0400,$FCF9,$F6F3,$F3F6
                dc.w    $FA00,$060B,$0D0D,$0B07,$03FF,$FBF7,$F4F2,$F2F5
                dc.w    $FA01,$070C,$0E0E,$0B07,$03FE,$FAF7,$F4F2,$F3F6
                dc.w    $FC02,$080D,$0F0F,$0C07,$03FD,$FAF6,$F3F2,$F3F7
                dc.w    $FD03,$090D,$0F0F,$0B07,$01FC,$F8F5,$F2F1,$F3F7
                dc.w    $FD04,$0A0E,$100E,$0B05,$00FA,$F6F3,$F1F1,$F3F7
                dc.w    $FE05,$0B0F,$110F,$0B06,$FFFA,$F5F2,$F1F1,$F4F9
                dc.w    $0007,$0D11,$110F,$0B05,$FEF9,$F5F2,$F0F1,$F4FA
                dc.w    $0008,$0E11,$110F,$0A04,$FEF8,$F4F1,$F0F1,$F5FA
                dc.w    $020A,$0F12,$120F,$0903,$FCF6,$F2F0,$EFF0,$F5FB
                dc.w    $030A,$0F12,$120E,$0801,$FAF5,$F1EF,$EFF1,$F6FD
                dc.w    $050C,$1113,$120E,$0700,$F9F4,$F0EE,$EFF2,$F7FE
                dc.w    $060D,$1214,$120E,$0600,$F9F3,$F0EE,$EFF2,$F8FF
                dc.w    $070E,$1314,$120C,$06FE,$F8F2,$EEEE,$EFF3,$F900
                dc.w    $090F,$1415,$120B,$04FC,$F6F0,$EEED,$EFF4,$FA02
                dc.w    $0B11,$1514,$110A,$03FB,$F4EF,$EDED,$EFF4,$FB03
                dc.w    $0B12,$1514,$110A,$02FA,$F3EF,$EDEE,$F0F6,$FD05
                dc.w    $0D13,$1515,$1009,$01F9,$F3EF,$EDEE,$F1F7,$FF07
                dc.w    $0E13,$1514,$0F07,$FFF7,$F1ED,$ECEE,$F2F8,$0008
                dc.w    $1014,$1513,$0E06,$FEF6,$F0EC,$ECEE,$F3F9,$0109
                dc.w    $1015,$1613,$0D05,$FDF5,$EFEC,$ECEF,$F3FA,$030A
                dc.w    $1215,$1612,$0C04,$FBF3,$EEEB,$EDEF,$F4FC,$040C
                dc.w    $1316,$1512,$0B02,$FAF2,$EDEB,$ECF0,$F6FD,$060E
                dc.w    $1316,$1511,$0901,$F8F1,$ECEB,$EDF1,$F7FF,$070E
                dc.w    $1315,$140F,$08FF,$F6F0,$EBEA,$EDF1,$F800,$090F
                dc.w    $1416,$130E,$07FD,$F5EE,$EBEB,$EDF3,$FA02,$0911
                dc.w    $1516,$130D,$05FD,$F4EE,$EBEB,$EEF4,$FC03,$0B11
                dc.w    $1515,$120B,$04FB,$F3ED,$EBEB,$EFF5,$FD04,$0C12
                dc.w    $1515,$120B,$02F9,$F1EC,$EAEC,$F0F6,$FE06,$0E13
                dc.w    $1615,$1109,$00F8,$F0EC,$EAEC,$F1F8,$FF07,$0E14
                dc.w    $1514,$0F08,$00F7,$F0EC,$EBED,$F3F9,$0109,$1015
                dc.w    $1614,$0F07,$FEF5,$F0EC,$EBEF,$F4FB,$030A,$1114
                dc.w    $1513,$0D05,$FCF4,$EEEB,$EBEE,$F5FD,$040B,$1215
                dc.w    $1511,$0B03,$FAF3,$EDEB,$ECEF,$F6FD,$050D,$1215
                dc.w    $1411,$0902,$F9F2,$EDEB,$ECF1,$F7FF,$070D,$1314
                dc.w    $140F,$0900,$F8F1,$ECEB,$EDF2,$F901,$080E,$1315
                dc.w    $130E,$07FF,$F7F0,$ECEC,$EEF3,$FB02,$0A10,$1314
                dc.w    $120D,$05FD,$F5EF,$ECEC,$EEF4,$FC03,$0A0F,$1313
                dc.w    $110B,$04FC,$F4EF,$EBEC,$EFF6,$FD04,$0B10,$1313
                dc.w    $100A,$02FA,$F3EE,$ECED,$F1F7,$FE05,$0C11,$1412
                dc.w    $0F09,$01FA,$F3EE,$ECEE,$F2F9,$0107,$0D12,$1312
                dc.w    $0E07,$00F8,$F1ED,$ECEF,$F3FA,$0108,$0E12,$1311
                dc.w    $0C06,$FFF7,$F1ED,$EDEF,$F4FB,$0209,$0F12,$1210
                dc.w    $0C05,$FDF6,$F0ED,$EDF0,$F5FC,$0309,$0E12,$110F
                dc.w    $0A04,$FCF5,$F1EE,$EFF2,$F7FE,$050B,$1012,$120E
                dc.w    $0A02,$FBF5,$F0EE,$EFF3,$F9FF,$060C,$1012,$100D
                dc.w    $0800,$FAF4,$F0EE,$F0F4,$F900,$070D,$1011,$100C
                dc.w    $06FF,$F8F3,$EFEE,$F0F4,$FB01,$080C,$1011,$0F0B
                dc.w    $04FE,$F7F3,$F0EF,$F1F6,$FC03,$090D,$1010,$0E09
                dc.w    $04FD,$F7F2,$F0F0,$F3F7,$FD04,$090E,$1010,$0D09
                dc.w    $02FC,$F6F2,$F0F1,$F4F9,$FF05,$0A0E,$100F,$0C07
                dc.w    $01FB,$F5F2,$F0F1,$F4F9,$0006,$0B0D,$0F0E,$0A05
                dc.w    $FFF9,$F4F1,$F0F2,$F6FB,$0107,$0B0E,$0F0D,$0904
                dc.w    $FEF8,$F5F2,$F1F3,$F7FC,$0208,$0B0E,$0E0C,$0803
                dc.w    $FEF9,$F4F2,$F2F5,$F8FD,$0308,$0C0E,$0D0B,$0702
                dc.w    $FDF7,$F4F1,$F2F5,$F9FF,$0308,$0C0D,$0D0A,$0601
                dc.w    $FCF7,$F4F2,$F3F6,$FAFF,$0409,$0C0D,$0D0A,$0601
                dc.w    $FBF7,$F4F2,$F4F6,$FB00,$0508,$0B0C,$0B08,$04FF
                dc.w    $FBF6,$F3F3,$F5F8,$FD01,$060A,$0C0D,$0B08,$04FF
                dc.w    $FAF6,$F4F5,$F6F9,$FD03,$070A,$0C0C,$0A07,$02FD
                dc.w    $F9F6,$F4F4,$F6FA,$FE03,$070A,$0B0B,$0906,$01FD
                dc.w    $F9F5,$F4F5,$F7FB,$FF03,$0709,$0A0A,$0805,$00FC
                dc.w    $F8F6,$F5F6,$F9FC,$0004,$080A,$0A0A,$0704,$00FC
                dc.w    $F9F6,$F6F7,$FAFD,$0105,$080A,$0A08,$0603,$FFFB
                dc.w    $F8F6,$F6F8,$FAFE,$0205,$0809,$0908,$0603,$FFFB
                dc.w    $F8F7,$F7F8,$FBFE,$0205,$0708,$0807,$0401,$FDFA
                dc.w    $F8F7,$F7F9,$FBFF,$0205,$0708,$0806,$0400,$FDFA
                dc.w    $F8F7,$F8FA,$FD00,$0305,$0708,$0706,$0300,$FDFB
                dc.w    $F9F8,$F9FB,$FE01,$0405,$0707,$0605,$02FF,$FDFA
                dc.w    $F8F8,$F9FB,$FE01,$0405,$0607,$0604,$02FF,$FCFA
                dc.w    $F9F9,$FAFC,$FE01,$0305,$0606,$0504,$02FF,$FDFB
                dc.w    $FAFA,$FBFD,$FF01,$0304,$0505,$0402,$00FE,$FCFB
                dc.w    $FAFA,$FCFE,$0002,$0405,$0505,$0403,$01FF,$FDFB
                dc.w    $FBFB,$FDFE,$0103,$0405,$0504,$0402,$01FE,$FCFC
                dc.w    $FBFB,$FDFF,$0102,$0304,$0404,$0302,$00FE,$FDFC
                dc.w    $FBFC,$FDFF,$0102,$0203,$0303,$0201,$FFFE,$FDFC
                dc.w    $FCFD,$FEFF,$0102,$0203,$0303,$0201,$00FF,$FDFD
                dc.w    $FDFD,$FF00,$0102,$0203,$0302,$0100,$FFFF,$FEFD
                dc.w    $FDFE,$FF00,$0102,$0202,$0202,$0100,$00FF,$FEFE
                dc.w    $FEFE,$FF00,$0101,$0101,$0101,$0100,$FFFF,$FEFE
                dc.w    $FEFE,$FF00,$0001,$0101,$0000,$0000,$6463,$2E6C
                dc.w    $2024,$3031,$3030,$6666,$6666,$2C24,$03FC,$0000
                dc.w    $0000,$0700,$FFFF,$C000,$07F3,$FFFF,$C000,$000C
                dc.w    $FFFF,$C000,$13F0,$0000,$0000,$1F03,$FFFF,$F800
                dc.w    $1FCF,$FFFF,$F800,$0033,$FFFF,$F800,$0DF8,$0000
                dc.w    $0000,$3F81,$FFFF,$FE00,$3FE7,$FFFF,$FE00,$3019
                dc.w    $FFFF,$FE00,$02FC,$0000,$0000,$7FC0,$FFFF,$FF80
                dc.w    $7FF3,$FFFF,$FF80,$7C0C,$FFFF,$FF80,$007F,$FFFF
                dc.w    $0000,$7FFF,$FFFF,$FFC0,$7FFF,$FFFF,$FFC0,$7FFF
                dc.w    $FFFF,$FFC0,$01FF,$FFBF,$F020,$FEFF,$FFB3,$EFE0
                dc.w    $FFFF,$80FF,$FFC0,$FFFF,$FFFF,$FFC0,$03F9,$0059
                dc.w    $F830,$FFC1,$FFCB,$C3F0,$FFFE,$007D,$FFC0,$FFFF
                dc.w    $FFFF,$FFC0,$02F6,$FFBF,$F760,$FEE7,$FFFF,$C7F0
                dc.w    $FFF8,$001F,$F880,$FFFF,$007F,$FE90,$0720,$0000
                dc.w    $E8D0,$FF00,$0000,$8FF0,$FFE0,$0000,$F008,$FFE0
                dc.w    $0000,$FF38,$03C0,$0000,$5728,$FFC0,$0000,$1FE0
                dc.w    $FB00,$0000,$6018,$FFC0,$0000,$79F8,$0700,$0000
                dc.w    $28DC,$FFC0,$0000,$3FC0,$FE00,$0000,$073C,$FFC0
                dc.w    $0000,$37FC,$00C0,$0000,$103C,$F8C0,$0000,$1F00
                dc.w    $FF40,$0000,$0FFC,$FFC0,$0000,$0FFC,$07C0,$0000
                dc.w    $00FC,$F980,$0000,$0000,$FFC0,$0000,$1FFC,$FFC0
                dc.w    $0000,$00FC,$0780,$0000,$1FFC,$FB00,$0000,$0000
                dc.w    $FFC0,$0000,$00FC,$FFC0,$0000,$1FFC,$0700,$0000
                dc.w    $00FC,$FE00,$0000,$00C4,$FFC0,$0000,$3FFC,$FFC0
                dc.w    $0000,$00FC,$0640,$0000,$71F8,$FC40,$0000,$07F8
                dc.w    $FF80,$0000,$4FF8,$FFC0,$0000,$37F8,$0480,$0000
                dc.w    $7878,$FCC0,$0003,$0378,$FF00,$0003,$B6F8,$FFC0
                dc.w    $0003,$4BF8,$0540,$2000,$3F10,$F9C0,$3FFF,$83D0
                dc.w    $FE00,$3FFF,$C830,$FF80,$1FFF,$B4F0,$0140,$0000
                dc.w    $04C0,$F9C0,$FFFF,$CFE0,$FE00,$FFFF,$F300,$FF80
                dc.w    $FFFF,$CB20,$0280,$0000,$7B00,$FBC1,$FFFF,$9FC0
                dc.w    $FC41,$FFFF,$F8C0,$FF41,$FFFF,$FCC0,$0280,$03FF
                dc.w    $FC80,$FBC3,$FFC0,$5F80,$FC43,$FFFF,$FC00,$FF43
                dc.w    $FFFF,$FF00,$0280,$0FE3,$FF00,$FBC3,$FF00,$0F00
                dc.w    $FC43,$FFFF,$FF00,$FF43,$FFFF,$FF00,$0680,$1F9C
                dc.w    $F800,$FFC7,$FE1C,$0000,$F847,$FFE3,$F800,$FF47
                dc.w    $FFFF,$F800,$0504,$1E63,$0000,$FFC7,$FE7F,$0000
                dc.w    $F8C3,$FE80,$C000,$FEC3,$FEFF,$C000,$0502,$3C00
                dc.w    $0000,$FFC7,$FC00,$0000,$F8C1,$FC00,$0000,$FEC5
                dc.w    $FC00,$0000,$0501,$FE00,$0000,$FFC7,$FE00,$0000
                dc.w    $F8C0,$3000,$0000,$FEC6,$3E00,$0000,$0506,$F000
                dc.w    $0000,$FFC7,$FF80,$0000,$F8C0,$0000,$0000,$FEC7
                dc.w    $7F80,$0000,$0500,$77E0,$0000,$FFC0,$5FE0,$0000
                dc.w    $F8C3,$B000,$0000,$FEC3,$F800,$0000,$0403,$FE30
                dc.w    $0000,$FFC0,$3FF8,$0000,$F8C3,$F1C0,$0000,$FFC3
                dc.w    $F1C0,$0000,$0281,$FF00,$0000,$FBC1,$E0FE,$0000
                dc.w    $FC41,$FFFC,$0000,$FF41,$FFFC,$0000,$0280,$F080
                dc.w    $0000,$FBC0,$007F,$8000,$FC40,$FFFF,$8000,$FF40
                dc.w    $FFFF,$8000,$0280,$27E0,$0000,$FBC0,$079F,$A000
                dc.w    $FC40,$387F,$C000,$FF40,$3FFF,$8000,$0280,$0A38
                dc.w    $0000,$EBC0,$0FF7,$C800,$FC40,$000F,$F000,$EF40
                dc.w    $0DFF,$C000,$0540,$03CE,$0000,$A9C0,$03F9,$FE00
                dc.w    $FE00,$0007,$FE00,$AF80,$003F,$FE00,$0680,$00CB
                dc.w    $8000,$8BC0,$00F8,$7F00,$FC40,$0007,$FF80,$8FC0
                dc.w    $003F,$FF00,$5180,$0032,$E060,$8BC0,$003E,$1C00
                dc.w    $BC40,$0001,$FF80,$CFC0,$000F,$FC60,$71C0,$0008
                dc.w    $B8F0,$89C0,$000F,$8000,$9E00,$0000,$7F10,$EF80
                dc.w    $0007,$F8E0,$7480,$0003,$5FF8,$88C0,$0003,$C008
                dc.w    $BF00,$0000,$3E18,$CFC0,$0000,$FFE0,$6600,$0000
                dc.w    $AFF8,$9C00,$0000,$E030,$FFC0,$0000,$1FF8,$9FC0
                dc.w    $0000,$7F88,$4380,$0000,$17D8,$3F00,$0000,$3060
                dc.w    $7F80,$0000,$0FF8,$3F80,$0000,$3FD8,$0180,$0000
                dc.w    $03F0,$7F00,$0000,$00D0,$7F80,$0000,$0FE0,$7F80
                dc.w    $0000,$0FF0,$0000,$0000,$03E0,$3F00,$0000,$01E0
                dc.w    $3F00,$0000,$0380,$3F00,$0000,$03E0,$07FF,$FFFF
                dc.w    $C000,$07FF,$FFFF,$C000,$07FF,$FFFF,$C000,$07FF
                dc.w    $FFFF,$C000,$1FFF,$FFFF,$F800,$1FFF,$FFFF,$F800
                dc.w    $1FFF,$FFFF,$F800,$1FFF,$FFFF,$F800,$3FFF,$FFFF
                dc.w    $FE00,$3FFF,$FFFF,$FE00,$3FFF,$FFFF,$FE00,$3FFF
                dc.w    $FFFF,$FE00,$7FFF,$FFFF,$FF80,$7FFF,$FFFF,$FF80
                dc.w    $7FFF,$FFFF,$FF80,$7FFF,$FFFF,$FF80,$7FFF,$FFFF
                dc.w    $FFC0,$7FFF,$FFFF,$FFC0,$7FFF,$FFFF,$FFC0,$7FFF
                dc.w    $FFFF,$FFC0,$FFFF,$FFFF,$FFE0,$FFFF,$FFFF,$FFE0
                dc.w    $FFFF,$FFFF,$FFE0,$FFFF,$FFFF,$FFE0,$FFFF,$FFFF
                dc.w    $FFF0,$FFFF,$FFFF,$FFF0,$FFFF,$FFFF,$FFF0,$FFFF
                dc.w    $FFFF,$FFF0,$FFFF,$FFFF,$FFF0,$FFFF,$FFFF,$FFF0
                dc.w    $FFFF,$FFFF,$FFF0,$FFFF,$FFFF,$FFF0,$FFE0,$0000
                dc.w    $FFF8,$FFE0,$0000,$FFF8,$FFE0,$0000,$FFF8,$FFE0
                dc.w    $0000,$FFF8,$FFC0,$0000,$7FF8,$FFC0,$0000,$7FF8
                dc.w    $FFC0,$0000,$7FF8,$FFC0,$0000,$7FF8,$FFC0,$0000
                dc.w    $3FFC,$FFC0,$0000,$3FFC,$FFC0,$0000,$3FFC,$FFC0
                dc.w    $0000,$3FFC,$FFC0,$0000,$1FFC,$FFC0,$0000,$1FFC
                dc.w    $FFC0,$0000,$1FFC,$FFC0,$0000,$1FFC,$FFC0,$0000
                dc.w    $1FFC,$FFC0,$0000,$1FFC,$FFC0,$0000,$1FFC,$FFC0
                dc.w    $0000,$1FFC,$FFC0,$0000,$1FFC,$FFC0,$0000,$1FFC
                dc.w    $FFC0,$0000,$1FFC,$FFC0,$0000,$1FFC,$FFC0,$0000
                dc.w    $3FFC,$FFC0,$0000,$3FFC,$FFC0,$0000,$3FFC,$FFC0
                dc.w    $0000,$3FFC,$FFC0,$0000,$7FF8,$FFC0,$0000,$7FF8
                dc.w    $FFC0,$0000,$7FF8,$FFC0,$0000,$7FF8,$FFC0,$0003
                dc.w    $FFF8,$FFC0,$0003,$FFF8,$FFC0,$0003,$FFF8,$FFC0
                dc.w    $0003,$FFF8,$FFC0,$3FFF,$FFF0,$FFC0,$3FFF,$FFF0
                dc.w    $FFC0,$3FFF,$FFF0,$FFC0,$3FFF,$FFF0,$FFC0,$FFFF
                dc.w    $FFE0,$FFC0,$FFFF,$FFE0,$FFC0,$FFFF,$FFE0,$FFC0
                dc.w    $FFFF,$FFE0,$FFC1,$FFFF,$FFC0,$FFC1,$FFFF,$FFC0
                dc.w    $FFC1,$FFFF,$FFC0,$FFC1,$FFFF,$FFC0,$FFC3,$FFFF
                dc.w    $FF80,$FFC3,$FFFF,$FF80,$FFC3,$FFFF,$FF80,$FFC3
                dc.w    $FFFF,$FF80,$FFC3,$FFFF,$FF00,$FFC3,$FFFF,$FF00
                dc.w    $FFC3,$FFFF,$FF00,$FFC3,$FFFF,$FF00,$FFC7,$FFFF
                dc.w    $F800,$FFC7,$FFFF,$F800,$FFC7,$FFFF,$F800,$FFC7
                dc.w    $FFFF,$F800,$FFC7,$FEFF,$C000,$FFC7,$FEFF,$C000
                dc.w    $FFC7,$FEFF,$C000,$FFC7,$FEFF,$C000,$FFC7,$FC00
                dc.w    $0000,$FFC7,$FC00,$0000,$FFC7,$FC00,$0000,$FFC7
                dc.w    $FC00,$0000,$FFC7,$FE00,$0000,$FFC7,$FE00,$0000
                dc.w    $FFC7,$FE00,$0000,$FFC7,$FE00,$0000,$FFC7,$FF80
                dc.w    $0000,$FFC7,$FF80,$0000,$FFC7,$FF80,$0000,$FFC7
                dc.w    $FF80,$0000,$FFC3,$FFE0,$0000,$FFC3,$FFE0,$0000
                dc.w    $FFC3,$FFE0,$0000,$FFC3,$FFE0,$0000,$FFC3,$FFF8
                dc.w    $0000,$FFC3,$FFF8,$0000,$FFC3,$FFF8,$0000,$FFC3
                dc.w    $FFF8,$0000,$FFC1,$FFFE,$0000,$FFC1,$FFFE,$0000
                dc.w    $FFC1,$FFFE,$0000,$FFC1,$FFFE,$0000,$FFC0,$FFFF
                dc.w    $8000,$FFC0,$FFFF,$8000,$FFC0,$FFFF,$8000,$FFC0
                dc.w    $FFFF,$8000,$FFC0,$3FFF,$E000,$FFC0,$3FFF,$E000
                dc.w    $FFC0,$3FFF,$E000,$FFC0,$3FFF,$E000,$FFC0,$0FFF
                dc.w    $F800,$FFC0,$0FFF,$F800,$FFC0,$0FFF,$F800,$FFC0
                dc.w    $0FFF,$F800,$FFC0,$03FF,$FE00,$FFC0,$03FF,$FE00
                dc.w    $FFC0,$03FF,$FE00,$FFC0,$03FF,$FE00,$FFC0,$00FF
                dc.w    $FF80,$FFC0,$00FF,$FF80,$FFC0,$00FF,$FF80,$FFC0
                dc.w    $00FF,$FF80,$FFC0,$003F,$FFE0,$FFC0,$003F,$FFE0
                dc.w    $FFC0,$003F,$FFE0,$FFC0,$003F,$FFE0,$FFC0,$000F
                dc.w    $FFF0,$FFC0,$000F,$FFF0,$FFC0,$000F,$FFF0,$FFC0
                dc.w    $000F,$FFF0,$FFC0,$0003,$FFF8,$FFC0,$0003,$FFF8
                dc.w    $FFC0,$0003,$FFF8,$FFC0,$0003,$FFF8,$FFC0,$0000
                dc.w    $FFF8,$FFC0,$0000,$FFF8,$FFC0,$0000,$FFF8,$FFC0
                dc.w    $0000,$FFF8,$7F80,$0000,$3FF8,$7F80,$0000,$3FF8
                dc.w    $7F80,$0000,$3FF8,$7F80,$0000,$3FF8,$7F80,$0000
                dc.w    $0FF0,$7F80,$0000,$0FF0,$7F80,$0000,$0FF0,$7F80
                dc.w    $0000,$0FF0,$3F00,$0000,$03E0,$3F00,$0000,$03E0
                dc.w    $3F00,$0000,$03E0,$3F00,$0000,$03E0,$0000,$0000
                dc.w    $0180,$1FFF,$FFFF,$FE40,$1FFF,$FFFF,$FEE0,$1FFF
                dc.w    $FFFF,$FF00,$0000,$0000,$00C0,$7FFF,$FFFF,$FF28
                dc.w    $7FFF,$FFFF,$FF78,$7FFF,$FFFF,$FF88,$0000,$0000
                dc.w    $00C0,$FFFF,$FFFF,$FF2C,$FFFF,$FFFF,$FF7C,$FFFF
                dc.w    $FFFF,$FF8C,$0000,$0000,$0180,$E000,$0000,$005C
                dc.w    $FFFF,$FFFF,$FEFC,$E000,$0000,$011C,$1FFF,$FFFF
                dc.w    $FFE0,$DFFF,$FFFF,$FFFC,$FFFF,$FFFF,$FFFC,$DFFF
                dc.w    $FFFF,$FFFC,$33FC,$F3F0,$0070,$23FC,$DFF0,$0078
                dc.w    $7C03,$E1FF,$FFF8,$3FFF,$FFFF,$FFF8,$3C01,$0DF0
                dc.w    $0038,$2FFF,$1FE3,$FFF8,$3000,$E1FC,$0038,$3FFF
                dc.w    $F3FF,$FFF8,$1BFF,$F9A3,$FFD0,$1FFF,$FF27,$FFF0
                dc.w    $1000,$05F8,$0010,$1C00,$E7FC,$0030,$0000,$4340
                dc.w    $0000,$0000,$7F68,$0000,$0000,$1D90,$0000,$0000
                dc.w    $3DB8,$0000,$0000,$2120,$0000,$0000,$3FF0,$0000
                dc.w    $0000,$1F40,$0000,$0000,$1FD0,$0000,$0000,$2110
                dc.w    $0000,$0000,$3FF0,$0000,$0000,$1F60,$0000,$0000
                dc.w    $1FE0,$0000,$0000,$0130,$0000,$0000,$3F70,$0000
                dc.w    $0000,$3F80,$0000,$0000,$3FC0,$0000,$0000,$0180
                dc.w    $0000,$0000,$3FB0,$0000,$0000,$3FC0,$0000,$0000
                dc.w    $3FF0,$0000,$0000,$01C0,$0000,$0000,$3FC0,$0000
                dc.w    $0000,$3FF0,$0000,$0000,$3FF0,$0000,$0000,$01E0
                dc.w    $0000,$0000,$3F00,$0000,$0000,$3FF0,$0000,$0000
                dc.w    $3FF0,$0000,$0000,$01D0,$0000,$0000,$3E10,$0000
                dc.w    $0000,$3FE0,$0000,$0000,$3FF0,$0000,$0000,$01B0
                dc.w    $0000,$0000,$3E30,$0000,$0000,$3FC0,$0000,$0000
                dc.w    $3FF0,$0000,$0000,$01E0,$0000,$0000,$3E70,$0000
                dc.w    $0000,$3F80,$0000,$0000,$3FF0,$0000,$0000,$01C0
                dc.w    $0000,$0000,$3E70,$0000,$0000,$3F80,$0000,$0000
                dc.w    $3FF0,$0000,$0000,$01C0,$0000,$0000,$3E70,$0000
                dc.w    $0000,$3F80,$0000,$0000,$3FF0,$0000,$0000,$0110
                dc.w    $0000,$0000,$3E70,$0000,$0000,$3F80,$0000,$0000
                dc.w    $3FE0,$0000,$0000,$0110,$0000,$0000,$3E70,$0000
                dc.w    $0000,$3F80,$0000,$0000,$3FE0,$0000,$0000,$0130
                dc.w    $0000,$0000,$3E70,$0000,$0000,$3F80,$0000,$0000
                dc.w    $3FC0,$0000,$0000,$01A0,$0000,$0000,$3EF0,$0000
                dc.w    $0000,$3F10,$0000,$0000,$3FD0,$0000,$0000,$01A0
                dc.w    $0000,$0000,$3EF0,$0000,$0000,$3F10,$0000,$0000
                dc.w    $3FD0,$0000,$0000,$01E0,$0000,$0000,$3EF0,$0000
                dc.w    $0000,$3F10,$0000,$0000,$3F90,$0000,$0000,$01C0
                dc.w    $0000,$0000,$3EF0,$0000,$0000,$3F30,$0000,$0000
                dc.w    $3FB0,$0000,$0000,$01C0,$0000,$0000,$3EF0,$0000
                dc.w    $0000,$3F30,$0000,$0000,$3FB0,$0000,$0000,$01C0
                dc.w    $0000,$0000,$3EF0,$0000,$0000,$3F30,$0000,$0000
                dc.w    $3FB0,$0000,$0000,$01C0,$0000,$0000,$3EF0,$0000
                dc.w    $0000,$3F30,$0000,$0000,$3FB0,$0000,$0000,$01C0
                dc.w    $0000,$0000,$3EF0,$0000,$0000,$3F30,$0000,$0000
                dc.w    $3FB0,$0000,$0000,$01C0,$0000,$0000,$3EF0,$0000
                dc.w    $0000,$3F30,$0000,$0000,$3FB0,$0000,$0000,$0140
                dc.w    $0000,$0000,$3A70,$0000,$0000,$3FB0,$0000,$0000
                dc.w    $3BB0,$0000,$0000,$0140,$0000,$0000,$2A70,$0000
                dc.w    $0000,$3FB0,$0000,$0000,$2BB0,$0000,$0000,$01E0
                dc.w    $0000,$0000,$22F0,$0000,$0000,$3F10,$0000,$0000
                dc.w    $2390,$0000,$0000,$1620,$0000,$0000,$20F0,$0000
                dc.w    $0000,$2D10,$0000,$0000,$33D0,$0000,$0000,$1E40
                dc.w    $0000,$0000,$2070,$0000,$0000,$2790,$0000,$0000
                dc.w    $39F0,$0000,$0000,$1F10,$0000,$0000,$2030,$0000
                dc.w    $0000,$2FC0,$0000,$0000,$31E0,$0000,$0000,$1980
                dc.w    $0000,$0000,$2700,$0000,$0000,$3FF0,$0000,$0000
                dc.w    $27F0,$0000,$0000,$10E0,$0000,$0000,$0FC0,$0000
                dc.w    $0000,$1FE0,$0000,$0000,$0FE0,$0000,$0000,$0060
                dc.w    $0000,$0000,$1FC0,$0000,$0000,$1FE0,$0000,$0000
                dc.w    $1FE0,$0000,$0000,$0000,$0000,$0000,$0FC0,$0000
                dc.w    $0000,$0FC0,$0000,$0000,$0FC0,$0000,$1FFF,$FFFF
                dc.w    $FFE0,$1FFF,$FFFF,$FFE0,$1FFF,$FFFF,$FFE0,$1FFF
                dc.w    $FFFF,$FFE0,$7FFF,$FFFF,$FFF8,$7FFF,$FFFF,$FFF8
                dc.w    $7FFF,$FFFF,$FFF8,$7FFF,$FFFF,$FFF8,$FFFF,$FFFF
                dc.w    $FFFC,$FFFF,$FFFF,$FFFC,$FFFF,$FFFF,$FFFC,$FFFF
                dc.w    $FFFF,$FFFC,$FFFF,$FFFF,$FFFC,$FFFF,$FFFF,$FFFC
                dc.w    $FFFF,$FFFF,$FFFC,$FFFF,$FFFF,$FFFC,$FFFF,$FFFF
                dc.w    $FFFC,$FFFF,$FFFF,$FFFC,$FFFF,$FFFF,$FFFC,$FFFF
                dc.w    $FFFF,$FFFC,$7FFF,$FFFF,$FFF8,$7FFF,$FFFF,$FFF8
                dc.w    $7FFF,$FFFF,$FFF8,$7FFF,$FFFF,$FFF8,$3FFF,$FFFF
                dc.w    $FFF8,$3FFF,$FFFF,$FFF8,$3FFF,$FFFF,$FFF8,$3FFF
                dc.w    $FFFF,$FFF8,$1FFF,$FFFF,$FFF0,$1FFF,$FFFF,$FFF0
                dc.w    $1FFF,$FFFF,$FFF0,$1FFF,$FFFF,$FFF0,$0000,$7FF8
                dc.w    $0000,$0000,$7FF8,$0000,$0000,$7FF8,$0000,$0000
                dc.w    $7FF8,$0000,$0000,$3FF0,$0000,$0000,$3FF0,$0000
                dc.w    $0000,$3FF0,$0000,$0000,$3FF0,$0000,$0000,$3FF0
                dc.w    $0000,$0000,$3FF0,$0000,$0000,$3FF0,$0000,$0000
                dc.w    $3FF0,$0000,$0000,$3FF0,$0000,$0000,$3FF0,$0000
                dc.w    $0000,$3FF0,$0000,$0000,$3FF0,$0000,$0000,$3FF0
                dc.w    $0000,$0000,$3FF0,$0000,$0000,$3FF0,$0000,$0000
                dc.w    $3FF0,$0000,$0000,$3FF0,$0000,$0000,$3FF0,$0000
                dc.w    $0000,$3FF0,$0000,$0000,$3FF0,$0000,$0000,$3FF0
                dc.w    $0000,$0000,$3FF0,$0000,$0000,$3FF0,$0000,$0000
                dc.w    $3FF0,$0000,$0000,$3FF0,$0000,$0000,$3FF0,$0000
                dc.w    $0000,$3FF0,$0000,$0000,$3FF0,$0000,$0000,$3FF0
                dc.w    $0000,$0000,$3FF0,$0000,$0000,$3FF0,$0000,$0000
                dc.w    $3FF0,$0000,$0000,$3FF0,$0000,$0000,$3FF0,$0000
                dc.w    $0000,$3FF0,$0000,$0000,$3FF0,$0000,$0000,$3FF0
                dc.w    $0000,$0000,$3FF0,$0000,$0000,$3FF0,$0000,$0000
                dc.w    $3FF0,$0000,$0000,$3FF0,$0000,$0000,$3FF0,$0000
                dc.w    $0000,$3FF0,$0000,$0000,$3FF0,$0000,$0000,$3FF0
                dc.w    $0000,$0000,$3FF0,$0000,$0000,$3FF0,$0000,$0000
                dc.w    $3FF0,$0000,$0000,$3FF0,$0000,$0000,$3FF0,$0000
                dc.w    $0000,$3FF0,$0000,$0000,$3FF0,$0000,$0000,$3FF0
                dc.w    $0000,$0000,$3FF0,$0000,$0000,$3FF0,$0000,$0000
                dc.w    $3FF0,$0000,$0000,$3FF0,$0000,$0000,$3FF0,$0000
                dc.w    $0000,$3FF0,$0000,$0000,$3FF0,$0000,$0000,$3FF0
                dc.w    $0000,$0000,$3FF0,$0000,$0000,$3FF0,$0000,$0000
                dc.w    $3FF0,$0000,$0000,$3FF0,$0000,$0000,$3FF0,$0000
                dc.w    $0000,$3FF0,$0000,$0000,$3FF0,$0000,$0000,$3FF0
                dc.w    $0000,$0000,$3FF0,$0000,$0000,$3FF0,$0000,$0000
                dc.w    $3FF0,$0000,$0000,$3FF0,$0000,$0000,$3FF0,$0000
                dc.w    $0000,$3FF0,$0000,$0000,$3FF0,$0000,$0000,$3FF0
                dc.w    $0000,$0000,$3FF0,$0000,$0000,$3FF0,$0000,$0000
                dc.w    $3FF0,$0000,$0000,$3FF0,$0000,$0000,$3FF0,$0000
                dc.w    $0000,$3FF0,$0000,$0000,$3FF0,$0000,$0000,$3FF0
                dc.w    $0000,$0000,$3FF0,$0000,$0000,$3FF0,$0000,$0000
                dc.w    $3FF0,$0000,$0000,$3FF0,$0000,$0000,$3FF0,$0000
                dc.w    $0000,$3FF0,$0000,$0000,$3FF0,$0000,$0000,$3FF0
                dc.w    $0000,$0000,$3FF0,$0000,$0000,$3FF0,$0000,$0000
                dc.w    $3FF0,$0000,$0000,$3FF0,$0000,$0000,$3FF0,$0000
                dc.w    $0000,$3FF0,$0000,$0000,$3FF0,$0000,$0000,$3FF0
                dc.w    $0000,$0000,$3FF0,$0000,$0000,$3FF0,$0000,$0000
                dc.w    $3FF0,$0000,$0000,$3FF0,$0000,$0000,$3FF0,$0000
                dc.w    $0000,$3FF0,$0000,$0000,$3FF0,$0000,$0000,$3FF0
                dc.w    $0000,$0000,$3FF0,$0000,$0000,$3FF0,$0000,$0000
                dc.w    $3FF0,$0000,$0000,$3FF0,$0000,$0000,$3FF0,$0000
                dc.w    $0000,$3FF0,$0000,$0000,$3FF0,$0000,$0000,$3FF0
                dc.w    $0000,$0000,$3FF0,$0000,$0000,$3FF0,$0000,$0000
                dc.w    $3FF0,$0000,$0000,$1FE0,$0000,$0000,$1FE0,$0000
                dc.w    $0000,$1FE0,$0000,$0000,$1FE0,$0000,$0000,$1FE0
                dc.w    $0000,$0000,$1FE0,$0000,$0000,$1FE0,$0000,$0000
                dc.w    $1FE0,$0000,$0000,$0FC0,$0000,$0000,$0FC0,$0000
                dc.w    $0000,$0FC0,$0000,$0000,$0FC0,$0000,$0000,$0000
                dc.w    $0180,$1E00,$0000,$0160,$1E00,$0000,$01E0,$1E00
                dc.w    $0000,$0060,$0000,$0000,$06C0,$7F00,$0000,$01B8
                dc.w    $7F00,$0000,$07F8,$7F00,$0000,$0038,$0000,$0000
                dc.w    $1F58,$FFC0,$0000,$00FC,$FFC0,$0000,$07FC,$FFC0
                dc.w    $0000,$183C,$7000,$0000,$0FBC,$FFF0,$0000,$00BC
                dc.w    $FFF0,$0000,$31FC,$FFF0,$0000,$0E3C,$FC00,$0000
                dc.w    $07EC,$FFF8,$0000,$2084,$FFF8,$0000,$78FC,$FFF8
                dc.w    $0000,$27FC,$FE00,$0000,$036C,$C1FE,$0001,$7478
                dc.w    $FFFC,$0001,$FF84,$FFFC,$0001,$77FC,$7F80,$0000
                dc.w    $0790,$007F,$0003,$E8F8,$7FFF,$0003,$FF00,$7FFF
                dc.w    $0003,$EFE8,$38C0,$0000,$0C60,$003F,$8007,$D8F0
                dc.w    $3FFF,$8007,$FF10,$3FFF,$8007,$DF90,$00D0,$0000
                dc.w    $3C00,$0FCF,$E01F,$E7C0,$003F,$E01F,$F8C0,$0FFF
                dc.w    $E01F,$FFC0,$0728,$0000,$7100,$07E7,$F03F,$E780
                dc.w    $001F,$F03F,$F880,$00FF,$F03F,$FE80,$00D4,$0000
                dc.w    $EA00,$03F3,$FC7F,$AF00,$030F,$FC7F,$F000,$033F
                dc.w    $FC7F,$FC00,$0013,$0103,$7000,$00F8,$FE3F,$D400
                dc.w    $00E7,$FFFE,$3800,$00EF,$FE3F,$FC00,$000D,$8184
                dc.w    $9000,$007C,$7E0D,$D000,$0073,$FF7E,$3000,$0077
                dc.w    $FE8F,$7000,$0002,$E58B,$6000,$001E,$1A1B,$E000
                dc.w    $0019,$FF7C,$8000,$001F,$FA9E,$A000,$0005,$F9A6
                dc.w    $8000,$000F,$0635,$8000,$0008,$FFCE,$0000,$000B
                dc.w    $FE3F,$0000,$0002,$7DDB,$0000,$0003,$1A7B,$0000
                dc.w    $0000,$FF86,$0000,$0001,$FE6F,$0000,$0000,$79A4
                dc.w    $0000,$0001,$02BC,$0000,$0000,$FFC2,$0000,$0001
                dc.w    $FEFE,$0000,$0000,$79E0,$0000,$0000,$1EC0,$0000
                dc.w    $0000,$63F8,$0000,$0000,$7FF8,$0000,$0000,$45F8
                dc.w    $0000,$0000,$1EC0,$0000,$0000,$63F8,$0000,$0000
                dc.w    $7BF8,$0000,$0000,$39F0,$0000,$0000,$3E00,$0000
                dc.w    $0000,$07F0,$0000,$0000,$27F0,$0000,$0000,$21D0
                dc.w    $0000,$0000,$3E10,$0000,$0000,$1FE0,$0000,$0000
                dc.w    $1FF0,$0000,$0000,$21A0,$0000,$0000,$3E30,$0000
                dc.w    $0000,$1FC0,$0000,$0000,$1FF0,$0000,$0000,$01D0
                dc.w    $0000,$0000,$3E70,$0000,$0000,$3F80,$0000,$0000
                dc.w    $3FE0,$0000,$0000,$0120,$0000,$0000,$3E70,$0000
                dc.w    $0000,$3F90,$0000,$0000,$3FD0,$0000,$0000,$00E0
                dc.w    $0000,$0000,$3EF0,$0000,$0000,$3F10,$0000,$0000
                dc.w    $3F90,$0000,$0000,$0140,$0000,$0000,$3FF0,$0000
                dc.w    $0000,$3E30,$0000,$0000,$3FB0,$0000,$0000,$00C0
                dc.w    $0000,$0000,$3EF0,$0000,$0000,$3F30,$0000,$0000
                dc.w    $3FB0,$0000,$0000,$0120,$0000,$0000,$3E70,$0000
                dc.w    $0000,$3F90,$0000,$0000,$3FD0,$0000,$0000,$01D0
                dc.w    $0000,$0000,$3E70,$0000,$0000,$3F80,$0000,$0000
                dc.w    $3FE0,$0000,$0000,$01A0,$0000,$0000,$3E30,$0000
                dc.w    $0000,$3FC0,$0000,$0000,$3FF0,$0000,$0000,$01D0
                dc.w    $0000,$0000,$3F90,$0000,$0000,$3FE0,$0000,$0000
                dc.w    $3FF0,$0000,$0000,$01E0,$0000,$0000,$3E40,$0000
                dc.w    $0000,$3FF0,$0000,$0000,$3FF0,$0000,$0000,$0170
                dc.w    $0000,$0000,$3A20,$0000,$0000,$3FF0,$0000,$0000
                dc.w    $3BF0,$0000,$0000,$0170,$0000,$0000,$2A10,$0000
                dc.w    $0000,$3FF0,$0000,$0000,$2BF0,$0000,$0000,$0130
                dc.w    $0000,$0000,$2200,$0000,$0000,$3FF0,$0000,$0000
                dc.w    $23F0,$0000,$0000,$1650,$0000,$0000,$2040,$0000
                dc.w    $0000,$2DB0,$0000,$0000,$33F0,$0000,$0000,$1E60
                dc.w    $0000,$0000,$2060,$0000,$0000,$2790,$0000,$0000
                dc.w    $39F0,$0000,$0000,$1F80,$0000,$0000,$2020,$0000
                dc.w    $0000,$2FD0,$0000,$0000,$31F0,$0000,$0000,$19D0
                dc.w    $0000,$0000,$2700,$0000,$0000,$3FF0,$0000,$0000
                dc.w    $27F0,$0000,$0000,$10E0,$0000,$0000,$0FC0,$0000
                dc.w    $0000,$1FE0,$0000,$0000,$0FE0,$0000,$0000,$0060
                dc.w    $0000,$0000,$1FC0,$0000,$0000,$1FE0,$0000,$0000
                dc.w    $1FE0,$0000,$0000,$0000,$0000,$0000,$0FC0,$0000
                dc.w    $0000,$0FC0,$0000,$0000,$0FC0,$0000,$1E00,$0000
                dc.w    $01E0,$1E00,$0000,$01E0,$1E00,$0000,$01E0,$1E00
                dc.w    $0000,$01E0,$7F00,$0000,$07F8,$7F00,$0000,$07F8
                dc.w    $7F00,$0000,$07F8,$7F00,$0000,$07F8,$FFC0,$0000
                dc.w    $1FFC,$FFC0,$0000,$1FFC,$FFC0,$0000,$1FFC,$FFC0
                dc.w    $0000,$1FFC,$FFF0,$0000,$3FFC,$FFF0,$0000,$3FFC
                dc.w    $FFF0,$0000,$3FFC,$FFF0,$0000,$3FFC,$FFF8,$0000
                dc.w    $7FFC,$FFF8,$0000,$7FFC,$FFF8,$0000,$7FFC,$FFF8
                dc.w    $0000,$7FFC,$FFFE,$0001,$FFFC,$FFFE,$0001,$FFFC
                dc.w    $FFFE,$0001,$FFFC,$FFFE,$0001,$FFFC,$7FFF,$0003
                dc.w    $FFF8,$7FFF,$0003,$FFF8,$7FFF,$0003,$FFF8,$7FFF
                dc.w    $0003,$FFF8,$3FFF,$8007,$FFF0,$3FFF,$8007,$FFF0
                dc.w    $3FFF,$8007,$FFF0,$3FFF,$8007,$FFF0,$0FFF,$E01F
                dc.w    $FFC0,$0FFF,$E01F,$FFC0,$0FFF,$E01F,$FFC0,$0FFF
                dc.w    $E01F,$FFC0,$07FF,$F03F,$FF80,$07FF,$F03F,$FF80
                dc.w    $07FF,$F03F,$FF80,$07FF,$F03F,$FF80,$03FF,$FC7F
                dc.w    $FF00,$03FF,$FC7F,$FF00,$03FF,$FC7F,$FF00,$03FF
                dc.w    $FC7F,$FF00,$00FF,$FFFF,$FC00,$00FF,$FFFF,$FC00
                dc.w    $00FF,$FFFF,$FC00,$00FF,$FFFF,$FC00,$007F,$FFFF
                dc.w    $F000,$007F,$FFFF,$F000,$007F,$FFFF,$F000,$007F
                dc.w    $FFFF,$F000,$001F,$FFFF,$E000,$001F,$FFFF,$E000
                dc.w    $001F,$FFFF,$E000,$001F,$FFFF,$E000,$000F,$FFFF
                dc.w    $8000,$000F,$FFFF,$8000,$000F,$FFFF,$8000,$000F
                dc.w    $FFFF,$8000,$0003,$FFFF,$0000,$0003,$FFFF,$0000
                dc.w    $0003,$FFFF,$0000,$0003,$FFFF,$0000,$0001,$FFFE
                dc.w    $0000,$0001,$FFFE,$0000,$0001,$FFFE,$0000,$0001
                dc.w    $FFFE,$0000,$0000,$7FF8,$0000,$0000,$7FF8,$0000
                dc.w    $0000,$7FF8,$0000,$0000,$7FF8,$0000,$0000,$7FF8
                dc.w    $0000,$0000,$7FF8,$0000,$0000,$7FF8,$0000,$0000
                dc.w    $7FF8,$0000,$0000,$3FF0,$0000,$0000,$3FF0,$0000
                dc.w    $0000,$3FF0,$0000,$0000,$3FF0,$0000,$0000,$3FF0
                dc.w    $0000,$0000,$3FF0,$0000,$0000,$3FF0,$0000,$0000
                dc.w    $3FF0,$0000,$0000,$3FF0,$0000,$0000,$3FF0,$0000
                dc.w    $0000,$3FF0,$0000,$0000,$3FF0,$0000,$0000,$3FF0
                dc.w    $0000,$0000,$3FF0,$0000,$0000,$3FF0,$0000,$0000
                dc.w    $3FF0,$0000,$0000,$3FF0,$0000,$0000,$3FF0,$0000
                dc.w    $0000,$3FF0,$0000,$0000,$3FF0,$0000,$0000,$3FF0
                dc.w    $0000,$0000,$3FF0,$0000,$0000,$3FF0,$0000,$0000
                dc.w    $3FF0,$0000,$0000,$3FF0,$0000,$0000,$3FF0,$0000
                dc.w    $0000,$3FF0,$0000,$0000,$3FF0,$0000,$0000,$3FF0
                dc.w    $0000,$0000,$3FF0,$0000,$0000,$3FF0,$0000,$0000
                dc.w    $3FF0,$0000,$0000,$3FF0,$0000,$0000,$3FF0,$0000
                dc.w    $0000,$3FF0,$0000,$0000,$3FF0,$0000,$0000,$3FF0
                dc.w    $0000,$0000,$3FF0,$0000,$0000,$3FF0,$0000,$0000
                dc.w    $3FF0,$0000,$0000,$3FF0,$0000,$0000,$3FF0,$0000
                dc.w    $0000,$3FF0,$0000,$0000,$3FF0,$0000,$0000,$3FF0
                dc.w    $0000,$0000,$3FF0,$0000,$0000,$3FF0,$0000,$0000
                dc.w    $3FF0,$0000,$0000,$3FF0,$0000,$0000,$3FF0,$0000
                dc.w    $0000,$3FF0,$0000,$0000,$3FF0,$0000,$0000,$3FF0
                dc.w    $0000,$0000,$3FF0,$0000,$0000,$3FF0,$0000,$0000
                dc.w    $3FF0,$0000,$0000,$3FF0,$0000,$0000,$3FF0,$0000
                dc.w    $0000,$3FF0,$0000,$0000,$3FF0,$0000,$0000,$3FF0
                dc.w    $0000,$0000,$3FF0,$0000,$0000,$3FF0,$0000,$0000
                dc.w    $3FF0,$0000,$0000,$3FF0,$0000,$0000,$3FF0,$0000
                dc.w    $0000,$3FF0,$0000,$0000,$3FF0,$0000,$0000,$3FF0
                dc.w    $0000,$0000,$3FF0,$0000,$0000,$3FF0,$0000,$0000
                dc.w    $3FF0,$0000,$0000,$3FF0,$0000,$0000,$3FF0,$0000
                dc.w    $0000,$3FF0,$0000,$0000,$3FF0,$0000,$0000,$3FF0
                dc.w    $0000,$0000,$3FF0,$0000,$0000,$3FF0,$0000,$0000
                dc.w    $3FF0,$0000,$0000,$1FE0,$0000,$0000,$1FE0,$0000
                dc.w    $0000,$1FE0,$0000,$0000,$1FE0,$0000,$0000,$1FE0
                dc.w    $0000,$0000,$1FE0,$0000,$0000,$1FE0,$0000,$0000
                dc.w    $1FE0,$0000,$0000,$0FC0,$0000,$0000,$0FC0,$0000
                dc.w    $0000,$0FC0,$0000,$0000,$0FC0,$0000,$03C0,$0000
                dc.w    $0000,$063E,$FFFF,$C000,$073F,$FFFF,$C000,$00FE
                dc.w    $FFFF,$C000,$11F0,$0000,$0000,$1F0F,$FFFF,$F800
                dc.w    $1F8F,$FFFF,$F800,$007F,$FFFF,$F800,$0CF0,$0000
                dc.w    $0000,$3F8F,$FFFF,$FE00,$3FEF,$FFFF,$FE00,$301F
                dc.w    $FFFF,$FE00,$02F0,$0000,$0000,$7FCE,$0000,$FF80
                dc.w    $7FEF,$FFFF,$FF80,$7C1E,$0000,$FF80,$007F,$FFFF
                dc.w    $0000,$7FFF,$FFFF,$0FC0,$7FFF,$FFFF,$FFC0,$7FFF
                dc.w    $FFFF,$0FC0,$01FE,$FF3D,$F020,$FEE0,$FF31,$E3E0
                dc.w    $FFFF,$00FF,$FFC0,$FFFF,$FFFF,$F3C0,$03F9,$0058
                dc.w    $F830,$FFC1,$FFCA,$C1F0,$FFFE,$003D,$FFC0,$FFFF
                dc.w    $FFFF,$FDC0,$00F6,$FFA2,$F760,$FC27,$FFE7,$C7F0
                dc.w    $FFF8,$0018,$F880,$FFFF,$007D,$FE90,$0720,$0002
                dc.w    $E8D0,$FF00,$0003,$8FF0,$F8E0,$0000,$F008,$FFE0
                dc.w    $0001,$FF38,$00C0,$0000,$5728,$FFC0,$0000,$1FE0
                dc.w    $F800,$0000,$6018,$FFC0,$0000,$79F8,$0700,$0000
                dc.w    $28DC,$FFC0,$0000,$3FC0,$F800,$0000,$073C,$FFC0
                dc.w    $0000,$37FC,$00C0,$0000,$103C,$F8C0,$0000,$1F00
                dc.w    $FF00,$0000,$0FFC,$FFC0,$0000,$0FFC,$0640,$0000
                dc.w    $00FC,$F840,$0000,$0000,$FF80,$0000,$1FFC,$FFC0
                dc.w    $0000,$00FC,$0680,$0000,$1FFC,$F8C0,$0000,$0000
                dc.w    $FF00,$0000,$00FC,$FFC0,$0000,$1FFC,$0540,$0000
                dc.w    $00F8,$F9C0,$0000,$00C0,$FE00,$0000,$3FF8,$FF80
                dc.w    $0000,$00F8,$0280,$0000,$70F8,$FBC0,$0000,$0638
                dc.w    $FC40,$0000,$4FF8,$FF40,$0000,$37F8,$0280,$0000
                dc.w    $7838,$FBC0,$0003,$0318,$FC40,$0003,$B6F8,$FF40
                dc.w    $0003,$4BF8,$0100,$B800,$3F10,$FBC3,$E7FF,$83C0
                dc.w    $FCC1,$F7FF,$C830,$FEC1,$0FFF,$B4F0,$0501,$7000
                dc.w    $04C0,$FFC7,$CFFF,$CFE0,$F8C3,$EFFF,$F300,$FEC2
                dc.w    $1FFF,$CB20,$0500,$B800,$7300,$FFC7,$E7FF,$87C0
                dc.w    $F8C7,$F7FF,$F8C0,$FEC7,$0FFF,$FCC0,$0501,$9C3B
                dc.w    $F880,$FFC6,$1FF8,$1380,$F8C7,$E007,$FC00,$FEC7
                dc.w    $FFFF,$FF00,$0283,$73C5,$FC00,$FBC4,$7FFC,$0800
                dc.w    $FC47,$8003,$FE00,$FF47,$FC3F,$FE00,$0282,$9C3A
                dc.w    $F800,$FBC4,$FFFE,$0000,$FC43,$03C1,$F800,$FF43
                dc.w    $E3C7,$F800,$0281,$6005,$0000,$FBC1,$FFFF,$0000
                dc.w    $FC42,$1FF8,$C000,$FF43,$9FFB,$C000,$0540,$0000
                dc.w    $0000,$F9C0,$0000,$0000,$FE00,$0000,$0000,$FF80
                dc.w    $0000,$0000,$0540,$0000,$0000,$F9C0,$0000,$0000
                dc.w    $FE00,$0000,$0000,$FF80,$0000,$0000,$0680,$0000
                dc.w    $0000,$FCC0,$0000,$0000,$FF00,$0000,$0000,$FFC0
                dc.w    $0000,$0000,$0280,$0000,$0000,$FAC0,$0000,$0000
                dc.w    $FF00,$0000,$0000,$FFC0,$0000,$0000,$0540,$0000
                dc.w    $0000,$FF40,$0000,$0000,$F980,$0000,$0000,$FFC0
                dc.w    $0000,$0000,$0280,$0000,$0000,$FF80,$0000,$0000
                dc.w    $F8C0,$0000,$0000,$FDC0,$0000,$0000,$05C0,$0000
                dc.w    $0000,$FFC0,$0000,$0000,$FA40,$0000,$0000,$FA40
                dc.w    $0000,$0000,$0440,$0000,$0000,$FFC0,$0000,$0000
                dc.w    $FB80,$0000,$0000,$FB80,$0000,$0000,$0200,$0000
                dc.w    $0000,$EFC0,$0000,$0000,$F9C0,$0000,$0000,$EDC0
                dc.w    $0000,$0000,$0500,$0000,$0000,$AFC0,$0000,$0000
                dc.w    $F8C0,$0000,$0000,$AEC0,$0000,$0000,$0080,$0000
                dc.w    $0000,$83C0,$0000,$0000,$FC40,$0000,$0000,$8740
                dc.w    $0000,$0000,$5840,$0000,$0000,$83C0,$0000,$0000
                dc.w    $B400,$0000,$0000,$CF80,$0000,$0000,$7980,$0000
                dc.w    $0000,$81C0,$0000,$0000,$9E00,$0000,$0000,$E7C0
                dc.w    $0000,$0000,$7CC0,$0000,$0000,$80C0,$0000,$0000
                dc.w    $BF00,$0000,$0000,$C7C0,$0000,$0000,$6640,$0000
                dc.w    $0000,$9C00,$0000,$0000,$FFC0,$0000,$0000,$9FC0
                dc.w    $0000,$0000,$4380,$0000,$0000,$3F00,$0000,$0000
                dc.w    $7F80,$0000,$0000,$3F80,$0000,$0000,$0180,$0000
                dc.w    $0000,$7F80,$0000,$0000,$7F80,$0000,$0000,$7F80
                dc.w    $0000,$0000,$0000,$0000,$0000,$3F00,$0000,$0000
                dc.w    $3F00,$0000,$0000,$3F00,$0000,$0000,$07FF,$FFFF
                dc.w    $C000,$07FF,$FFFF,$C000,$07FF,$FFFF,$C000,$07FF
                dc.w    $FFFF,$C000,$1FFF,$FFFF,$F800,$1FFF,$FFFF,$F800
                dc.w    $1FFF,$FFFF,$F800,$1FFF,$FFFF,$F800,$3FFF,$FFFF
                dc.w    $FE00,$3FFF,$FFFF,$FE00,$3FFF,$FFFF,$FE00,$3FFF
                dc.w    $FFFF,$FE00,$7FFF,$FFFF,$FF80,$7FFF,$FFFF,$FF80
                dc.w    $7FFF,$FFFF,$FF80,$7FFF,$FFFF,$FF80,$7FFF,$FFFF
                dc.w    $FFC0,$7FFF,$FFFF,$FFC0,$7FFF,$FFFF,$FFC0,$7FFF
                dc.w    $FFFF,$FFC0,$FFFF,$FFFF,$FFE0,$FFFF,$FFFF,$FFE0
                dc.w    $FFFF,$FFFF,$FFE0,$FFFF,$FFFF,$FFE0,$FFFF,$FFFF
                dc.w    $FFF0,$FFFF,$FFFF,$FFF0,$FFFF,$FFFF,$FFF0,$FFFF
                dc.w    $FFFF,$FFF0,$FFFF,$FFFF,$FFF0,$FFFF,$FFFF,$FFF0
                dc.w    $FFFF,$FFFF,$FFF0,$FFFF,$FFFF,$FFF0,$FFE0,$0003
                dc.w    $FFF8,$FFE0,$0003,$FFF8,$FFE0,$0003,$FFF8,$FFE0
                dc.w    $0003,$FFF8,$FFC0,$0000,$7FF8,$FFC0,$0000,$7FF8
                dc.w    $FFC0,$0000,$7FF8,$FFC0,$0000,$7FF8,$FFC0,$0000
                dc.w    $3FFC,$FFC0,$0000,$3FFC,$FFC0,$0000,$3FFC,$FFC0
                dc.w    $0000,$3FFC,$FFC0,$0000,$1FFC,$FFC0,$0000,$1FFC
                dc.w    $FFC0,$0000,$1FFC,$FFC0,$0000,$1FFC,$FFC0,$0000
                dc.w    $1FFC,$FFC0,$0000,$1FFC,$FFC0,$0000,$1FFC,$FFC0
                dc.w    $0000,$1FFC,$FFC0,$0000,$1FFC,$FFC0,$0000,$1FFC
                dc.w    $FFC0,$0000,$1FFC,$FFC0,$0000,$1FFC,$FFC0,$0000
                dc.w    $3FF8,$FFC0,$0000,$3FF8,$FFC0,$0000,$3FF8,$FFC0
                dc.w    $0000,$3FF8,$FFC0,$0000,$7FF8,$FFC0,$0000,$7FF8
                dc.w    $FFC0,$0000,$7FF8,$FFC0,$0000,$7FF8,$FFC0,$0003
                dc.w    $FFF8,$FFC0,$0003,$FFF8,$FFC0,$0003,$FFF8,$FFC0
                dc.w    $0003,$FFF8,$FFC3,$FFFF,$FFF0,$FFC3,$FFFF,$FFF0
                dc.w    $FFC3,$FFFF,$FFF0,$FFC3,$FFFF,$FFF0,$FFC7,$FFFF
                dc.w    $FFE0,$FFC7,$FFFF,$FFE0,$FFC7,$FFFF,$FFE0,$FFC7
                dc.w    $FFFF,$FFE0,$FFC7,$FFFF,$FFC0,$FFC7,$FFFF,$FFC0
                dc.w    $FFC7,$FFFF,$FFC0,$FFC7,$FFFF,$FFC0,$FFC7,$FFFF
                dc.w    $FF80,$FFC7,$FFFF,$FF80,$FFC7,$FFFF,$FF80,$FFC7
                dc.w    $FFFF,$FF80,$FFC7,$FFFF,$FE00,$FFC7,$FFFF,$FE00
                dc.w    $FFC7,$FFFF,$FE00,$FFC7,$FFFF,$FE00,$FFC7,$FFFF
                dc.w    $F800,$FFC7,$FFFF,$F800,$FFC7,$FFFF,$F800,$FFC7
                dc.w    $FFFF,$F800,$FFC3,$FFFF,$C000,$FFC3,$FFFF,$C000
                dc.w    $FFC3,$FFFF,$C000,$FFC3,$FFFF,$C000,$FFC0,$0000
                dc.w    $0000,$FFC0,$0000,$0000,$FFC0,$0000,$0000,$FFC0
                dc.w    $0000,$0000,$FFC0,$0000,$0000,$FFC0,$0000,$0000
                dc.w    $FFC0,$0000,$0000,$FFC0,$0000,$0000,$FFC0,$0000
                dc.w    $0000,$FFC0,$0000,$0000,$FFC0,$0000,$0000,$FFC0
                dc.w    $0000,$0000,$FFC0,$0000,$0000,$FFC0,$0000,$0000
                dc.w    $FFC0,$0000,$0000,$FFC0,$0000,$0000,$FFC0,$0000
                dc.w    $0000,$FFC0,$0000,$0000,$FFC0,$0000,$0000,$FFC0
                dc.w    $0000,$0000,$FFC0,$0000,$0000,$FFC0,$0000,$0000
                dc.w    $FFC0,$0000,$0000,$FFC0,$0000,$0000,$FFC0,$0000
                dc.w    $0000,$FFC0,$0000,$0000,$FFC0,$0000,$0000,$FFC0
                dc.w    $0000,$0000,$FFC0,$0000,$0000,$FFC0,$0000,$0000
                dc.w    $FFC0,$0000,$0000,$FFC0,$0000,$0000,$FFC0,$0000
                dc.w    $0000,$FFC0,$0000,$0000,$FFC0,$0000,$0000,$FFC0
                dc.w    $0000,$0000,$FFC0,$0000,$0000,$FFC0,$0000,$0000
                dc.w    $FFC0,$0000,$0000,$FFC0,$0000,$0000,$FFC0,$0000
                dc.w    $0000,$FFC0,$0000,$0000,$FFC0,$0000,$0000,$FFC0
                dc.w    $0000,$0000,$FFC0,$0000,$0000,$FFC0,$0000,$0000
                dc.w    $FFC0,$0000,$0000,$FFC0,$0000,$0000,$FFC0,$0000
                dc.w    $0000,$FFC0,$0000,$0000,$FFC0,$0000,$0000,$FFC0
                dc.w    $0000,$0000,$FFC0,$0000,$0000,$FFC0,$0000,$0000
                dc.w    $FFC0,$0000,$0000,$FFC0,$0000,$0000,$FFC0,$0000
                dc.w    $0000,$FFC0,$0000,$0000,$FFC0,$0000,$0000,$FFC0
                dc.w    $0000,$0000,$7F80,$0000,$0000,$7F80,$0000,$0000
                dc.w    $7F80,$0000,$0000,$7F80,$0000,$0000,$7F80,$0000
                dc.w    $0000,$7F80,$0000,$0000,$7F80,$0000,$0000,$7F80
                dc.w    $0000,$0000,$3F00,$0000,$0000,$3F00,$0000,$0000
                dc.w    $3F00,$0000,$0000,$3F00,$0000,$0000,$0DC0,$0000
                dc.w    $0180,$0F1F,$FFFF,$FE40,$0F3F,$FFFF,$FEE0,$00DF
                dc.w    $FFFF,$FF00,$02C0,$0000,$00C0,$3F0F,$FFFF,$FF38
                dc.w    $3FBF,$FFFF,$FF78,$3C4F,$FFFF,$FF98,$0160,$0000
                dc.w    $00C0,$7F8F,$FFFF,$FF2C,$7FDF,$FFFF,$FF78,$7E2F
                dc.w    $FFFF,$FF88,$0160,$0000,$0180,$7FCF,$FFFF,$FE7C
                dc.w    $7FDF,$FFFF,$FEFC,$7E2F,$FFFF,$FF3C,$01F9,$FFFF
                dc.w    $FFA0,$FF81,$FFFF,$FFBC,$FFFE,$0000,$007C,$FFFF
                dc.w    $FFFF,$FFFC,$03F6,$0000,$0050,$FFC7,$FFFF,$FFDC
                dc.w    $FFF8,$0000,$0038,$FFFF,$FFFF,$FFF8,$03E9,$FFFF
                dc.w    $FF90,$FFCF,$FFFF,$FFF8,$FFF0,$0000,$0008,$FFFE
                dc.w    $0000,$0078,$07F6,$0000,$0060,$FFFF,$FFFF,$FFE0
                dc.w    $FFE1,$FFFF,$FF80,$FFF9,$FFFF,$FF80,$07E0,$0000
                dc.w    $0000,$FF20,$0000,$0000,$FFC0,$0000,$0000,$FFE0
                dc.w    $0000,$0000,$0740,$0000,$0000,$7E40,$0000,$0000
                dc.w    $FF80,$0000,$0000,$7FC0,$0000,$0000,$8680,$0000
                dc.w    $0000,$14C0,$0000,$0000,$7F00,$0000,$0000,$97C0
                dc.w    $0000,$0000,$EF40,$0000,$0000,$05C0,$0000,$0000
                dc.w    $9600,$0000,$0000,$6F80,$0000,$0000,$FF40,$0000
                dc.w    $0000,$05C0,$0000,$0000,$EE00,$0000,$0000,$1780
                dc.w    $0000,$0000,$FF40,$0000,$0000,$85C0,$0000,$0000
                dc.w    $FE00,$0000,$0000,$8780,$0000,$0000,$BF80,$0000
                dc.w    $0000,$A6C0,$0000,$0000,$FF00,$0000,$0000,$E7C0
                dc.w    $0000,$0000,$3FC0,$0000,$0000,$3F40,$0000,$0000
                dc.w    $FF80,$0000,$0000,$FFC0,$0000,$0000,$5F00,$0000
                dc.w    $0000,$7DE0,$0000,$0000,$9E00,$0000,$0000,$FFE0
                dc.w    $0000,$0000,$B6C0,$0000,$6400,$FFFF,$FFFF,$1800
                dc.w    $0C3F,$FFFF,$BC00,$CF3F,$FFFF,$4000,$4D00,$0000
                dc.w    $3200,$FBFF,$FFFF,$8D00,$34FF,$FFFF,$DD00,$B6FF
                dc.w    $FFFF,$A300,$9200,$0000,$3200,$FFFF,$FFFF,$8D80
                dc.w    $61FF,$FFFF,$DD00,$6DFF,$FFFF,$A300,$2C00,$0000
                dc.w    $6400,$FFFF,$FFFF,$1B80,$C3FF,$FFFF,$BF80,$D3FF
                dc.w    $FFFF,$4380,$57D5,$FFFF,$FC00,$FE1C,$FFFF,$FF80
                dc.w    $8FE3,$FFFF,$FF80,$AFFF,$FFFF,$FF80,$57AA,$FC3F
                dc.w    $1E00,$FF3E,$603F,$0F80,$8FC1,$FFC0,$FF00,$AFF7
                dc.w    $FFFF,$FF00,$A7D5,$7300,$6E00,$F99F,$03FF,$E200
                dc.w    $1FE0,$FC00,$1F00,$5FFB,$FFFF,$FE00,$47EA,$A4FF
                dc.w    $9000,$E8CF,$87FF,$F000,$3FF0,$7800,$0C00,$AFFD
                dc.w    $FF00,$7C00,$84A0,$0000,$0000,$F8E0,$0000,$0000
                dc.w    $7F00,$0000,$0000,$7FE0,$0000,$0000,$0540,$0000
                dc.w    $0000,$F9C0,$0000,$0000,$FE00,$0000,$0000,$FF80
                dc.w    $0000,$0000,$0280,$0000,$0000,$FBC0,$0000,$0000
                dc.w    $FC40,$0000,$0000,$FF40,$0000,$0000,$0280,$0000
                dc.w    $0000,$FBC0,$0000,$0000,$FC40,$0000,$0000,$FF40
                dc.w    $0000,$0000,$0540,$0000,$0000,$F9C0,$0000,$0000
                dc.w    $FE00,$0000,$0000,$FF80,$0000,$0000,$0480,$0000
                dc.w    $0000,$F8C0,$0000,$0000,$FF00,$0000,$0000,$FFC0
                dc.w    $0000,$0000,$07C0,$0000,$0000,$F8C0,$0000,$0000
                dc.w    $FF00,$0000,$0000,$FFC0,$0000,$0000,$07C0,$0000
                dc.w    $0000,$FE40,$0000,$0000,$FF80,$0000,$0000,$FFC0
                dc.w    $0000,$0000,$07E0,$0000,$0000,$FF20,$0000,$0000
                dc.w    $FFC0,$0000,$0000,$FFE0,$0000,$0000,$07E4,$0000
                dc.w    $0320,$FB07,$FFFF,$F8C0,$FFFB,$FFFF,$FDE0,$FFFB
                dc.w    $FFFF,$FA00,$02D8,$0000,$01B0,$E21F,$FFFF,$FC68
                dc.w    $FFE7,$FFFF,$FEE8,$E3F7,$FFFF,$FD18,$87B0,$0000
                dc.w    $01B0,$023F,$FFFF,$FC6C,$79CF,$FFFF,$FEE8,$87EF
                dc.w    $FFFF,$FD18,$CD38,$0000,$0360,$023F,$FFFF,$F8CC
                dc.w    $31C7,$FFFF,$FDDC,$CFF7,$FFFF,$FA2C,$7FF9,$FFFF
                dc.w    $FFA0,$0201,$FFFF,$FFBC,$05FE,$0000,$007C,$7FFF
                dc.w    $FFFF,$FFFC,$7E36,$0000,$0050,$0007,$FFFF,$FFDC
                dc.w    $0FF8,$0000,$0038,$7FFF,$FFFF,$FFF8,$3FE9,$FFFF
                dc.w    $FF90,$000F,$FFFF,$FFF8,$1FF0,$0000,$0008,$3FFE
                dc.w    $0000,$0078,$03F6,$0000,$0060,$0E1F,$FFFF,$FFE0
                dc.w    $09E1,$FFFF,$FF80,$0FF9,$FFFF,$FF80,$0FFF,$FFFF
                dc.w    $FFE0,$0FFF,$FFFF,$FFE0,$0FFF,$FFFF,$FFE0,$0FFF
                dc.w    $FFFF,$FFE0,$3FFF,$FFFF,$FFF8,$3FFF,$FFFF,$FFF8
                dc.w    $3FFF,$FFFF,$FFF8,$3FFF,$FFFF,$FFF8,$7FFF,$FFFF
                dc.w    $FFFC,$7FFF,$FFFF,$FFFC,$7FFF,$FFFF,$FFFC,$7FFF
                dc.w    $FFFF,$FFFC,$7FFF,$FFFF,$FFFC,$7FFF,$FFFF,$FFFC
                dc.w    $7FFF,$FFFF,$FFFC,$7FFF,$FFFF,$FFFC,$FFFF,$FFFF
                dc.w    $FFFC,$FFFF,$FFFF,$FFFC,$FFFF,$FFFF,$FFFC,$FFFF
                dc.w    $FFFF,$FFFC,$FFFF,$FFFF,$FFFC,$FFFF,$FFFF,$FFFC
                dc.w    $FFFF,$FFFF,$FFFC,$FFFF,$FFFF,$FFFC,$FFFF,$FFFF
                dc.w    $FFF8,$FFFF,$FFFF,$FFF8,$FFFF,$FFFF,$FFF8,$FFFF
                dc.w    $FFFF,$FFF8,$FFFF,$FFFF,$FFE0,$FFFF,$FFFF,$FFE0
                dc.w    $FFFF,$FFFF,$FFE0,$FFFF,$FFFF,$FFE0,$FFE0,$0000
                dc.w    $0000,$FFE0,$0000,$0000,$FFE0,$0000,$0000,$FFE0
                dc.w    $0000,$0000,$FFC0,$0000,$0000,$FFC0,$0000,$0000
                dc.w    $FFC0,$0000,$0000,$FFC0,$0000,$0000,$FFC0,$0000
                dc.w    $0000,$FFC0,$0000,$0000,$FFC0,$0000,$0000,$FFC0
                dc.w    $0000,$0000,$FFC0,$0000,$0000,$FFC0,$0000,$0000
                dc.w    $FFC0,$0000,$0000,$FFC0,$0000,$0000,$FFC0,$0000
                dc.w    $0000,$FFC0,$0000,$0000,$FFC0,$0000,$0000,$FFC0
                dc.w    $0000,$0000,$FFC0,$0000,$0000,$FFC0,$0000,$0000
                dc.w    $FFC0,$0000,$0000,$FFC0,$0000,$0000,$FFC0,$0000
                dc.w    $0000,$FFC0,$0000,$0000,$FFC0,$0000,$0000,$FFC0
                dc.w    $0000,$0000,$FFC0,$0000,$0000,$FFC0,$0000,$0000
                dc.w    $FFC0,$0000,$0000,$FFC0,$0000,$0000,$FFE0,$0000
                dc.w    $0000,$FFE0,$0000,$0000,$FFE0,$0000,$0000,$FFE0
                dc.w    $0000,$0000,$FFFF,$FFFF,$FC00,$FFFF,$FFFF,$FC00
                dc.w    $FFFF,$FFFF,$FC00,$FFFF,$FFFF,$FC00,$FFFF,$FFFF
                dc.w    $FF00,$FFFF,$FFFF,$FF00,$FFFF,$FFFF,$FF00,$FFFF
                dc.w    $FFFF,$FF00,$FFFF,$FFFF,$FF80,$FFFF,$FFFF,$FF80
                dc.w    $FFFF,$FFFF,$FF80,$FFFF,$FFFF,$FF80,$FFFF,$FFFF
                dc.w    $FF80,$FFFF,$FFFF,$FF80,$FFFF,$FFFF,$FF80,$FFFF
                dc.w    $FFFF,$FF80,$FFFF,$FFFF,$FF80,$FFFF,$FFFF,$FF80
                dc.w    $FFFF,$FFFF,$FF80,$FFFF,$FFFF,$FF80,$FFFF,$FFFF
                dc.w    $FF80,$FFFF,$FFFF,$FF80,$FFFF,$FFFF,$FF80,$FFFF
                dc.w    $FFFF,$FF80,$FFFF,$FFFF,$FF00,$FFFF,$FFFF,$FF00
                dc.w    $FFFF,$FFFF,$FF00,$FFFF,$FFFF,$FF00,$FFFF,$FFFF
                dc.w    $FC00,$FFFF,$FFFF,$FC00,$FFFF,$FFFF,$FC00,$FFFF
                dc.w    $FFFF,$FC00,$FFE0,$0000,$0000,$FFE0,$0000,$0000
                dc.w    $FFE0,$0000,$0000,$FFE0,$0000,$0000,$FFC0,$0000
                dc.w    $0000,$FFC0,$0000,$0000,$FFC0,$0000,$0000,$FFC0
                dc.w    $0000,$0000,$FFC0,$0000,$0000,$FFC0,$0000,$0000
                dc.w    $FFC0,$0000,$0000,$FFC0,$0000,$0000,$FFC0,$0000
                dc.w    $0000,$FFC0,$0000,$0000,$FFC0,$0000,$0000,$FFC0
                dc.w    $0000,$0000,$FFC0,$0000,$0000,$FFC0,$0000,$0000
                dc.w    $FFC0,$0000,$0000,$FFC0,$0000,$0000,$FFC0,$0000
                dc.w    $0000,$FFC0,$0000,$0000,$FFC0,$0000,$0000,$FFC0
                dc.w    $0000,$0000,$FFC0,$0000,$0000,$FFC0,$0000,$0000
                dc.w    $FFC0,$0000,$0000,$FFC0,$0000,$0000,$FFC0,$0000
                dc.w    $0000,$FFC0,$0000,$0000,$FFC0,$0000,$0000,$FFC0
                dc.w    $0000,$0000,$FFE0,$0000,$0000,$FFE0,$0000,$0000
                dc.w    $FFE0,$0000,$0000,$FFE0,$0000,$0000,$FFFF,$FFFF
                dc.w    $FFE0,$FFFF,$FFFF,$FFE0,$FFFF,$FFFF,$FFE0,$FFFF
                dc.w    $FFFF,$FFE0,$FFFF,$FFFF,$FFF8,$FFFF,$FFFF,$FFF8
                dc.w    $FFFF,$FFFF,$FFF8,$FFFF,$FFFF,$FFF8,$FFFF,$FFFF
                dc.w    $FFFC,$FFFF,$FFFF,$FFFC,$FFFF,$FFFF,$FFFC,$FFFF
                dc.w    $FFFF,$FFFC,$FFFF,$FFFF,$FFFC,$FFFF,$FFFF,$FFFC
                dc.w    $FFFF,$FFFF,$FFFC,$FFFF,$FFFF,$FFFC,$7FFF,$FFFF
                dc.w    $FFFC,$7FFF,$FFFF,$FFFC,$7FFF,$FFFF,$FFFC,$7FFF
                dc.w    $FFFF,$FFFC,$7FFF,$FFFF,$FFFC,$7FFF,$FFFF,$FFFC
                dc.w    $7FFF,$FFFF,$FFFC,$7FFF,$FFFF,$FFFC,$3FFF,$FFFF
                dc.w    $FFF8,$3FFF,$FFFF,$FFF8,$3FFF,$FFFF,$FFF8,$3FFF
                dc.w    $FFFF,$FFF8,$0FFF,$FFFF,$FFE0,$0FFF,$FFFF,$FFE0
                dc.w    $0FFF,$FFFF,$FFE0,$0FFF,$FFFF,$FFE0,$0001,$8000
                dc.w    $007C,$0000,$007E,$8000,$007D,$0000,$0000,$E000
                dc.w    $01FE,$0000,$01FF,$6000,$01FE,$8000,$0000,$7800
                dc.w    $07FF,$1800,$07FF,$B800,$07FF,$5800,$0000,$7800
                dc.w    $0FFF,$1800,$0FFF,$BC00,$0FFF,$5800,$0000,$7600
                dc.w    $1FFF,$1000,$1FFF,$BA00,$1FFF,$5400,$0000,$F700
                dc.w    $3FFE,$3100,$3FFF,$7B00,$3FFE,$B500,$0000,$EF00
                dc.w    $3FFC,$2300,$3FFF,$7700,$3FFC,$AB00,$001F,$FF80
                dc.w    $7FFE,$4780,$7FFE,$CF80,$7FFF,$7780,$007D,$FF80
                dc.w    $7FEF,$DF80,$7FFF,$FF80,$7FEF,$DF80,$00FC,$7FC0
                dc.w    $FF8F,$FFC0,$FFBF,$FFC0,$FFCF,$FFC0,$00BC,$FFC0
                dc.w    $FF8F,$FC00,$FFDF,$FFC0,$FFAF,$FFC0,$011D,$FFC0
                dc.w    $FFC7,$E000,$FFEF,$FFC0,$FFD7,$FFC0,$010F,$FFC0
                dc.w    $FDE7,$2000,$FFF7,$FFC0,$FDEF,$FFC0,$0107,$7FC0
                dc.w    $FDF7,$A000,$FFFE,$7FC0,$FDF6,$FFC0,$0106,$A0C0
                dc.w    $55FD,$E000,$FFFE,$3FC0,$55FF,$7FC0,$038F,$5C00
                dc.w    $28FE,$FC00,$FCFB,$43C0,$2BFF,$FFC0,$03BB,$E3C0
                dc.w    $10F3,$7FC0,$FDFD,$C000,$12FF,$DFC0,$437B,$9C80
                dc.w    $18E3,$FF80,$3DFD,$E000,$5A7F,$E380,$677F,$4300
                dc.w    $01FF,$FF80,$1BFE,$3C00,$647F,$BC80,$3F7E,$A000
                dc.w    $01F0,$FF00,$03FF,$1F00,$3C7F,$DF00,$3EFE,$A000
                dc.w    $03F0,$FF00,$1FFF,$1F00,$20FF,$DF00,$1CFE,$5000
                dc.w    $1FF0,$7E00,$1FFF,$8E00,$00FF,$EE00,$01FF,$6800
                dc.w    $0FF0,$7C00,$0FFF,$8400,$01FF,$F400,$03FF,$3000
                dc.w    $03E0,$3800,$03FF,$C000,$03FF,$F800,$00FF,$2000
                dc.w    $00E0,$2000,$00FF,$C000,$00FF,$E000,$003F,$0000
                dc.w    $0000,$0000,$003F,$8000,$003F,$8000,$007F,$8000
                dc.w    $007F,$8000,$007F,$8000,$007F,$8000,$01FF,$E000
                dc.w    $01FF,$E000,$01FF,$E000,$01FF,$E000,$07FF,$F800
                dc.w    $07FF,$F800,$07FF,$F800,$07FF,$F800,$0FFF,$FC00
                dc.w    $0FFF,$FC00,$0FFF,$FC00,$0FFF,$FC00,$1FFF,$FE00
                dc.w    $1FFF,$FE00,$1FFF,$FE00,$1FFF,$FE00,$3FFF,$FF00
                dc.w    $3FFF,$FF00,$3FFF,$FF00,$3FFF,$FF00,$3FFF,$FF00
                dc.w    $3FFF,$FF00,$3FFF,$FF00,$3FFF,$FF00,$7FFF,$FF80
                dc.w    $7FFF,$FF80,$7FFF,$FF80,$7FFF,$FF80,$7FFF,$FF80
                dc.w    $7FFF,$FF80,$7FFF,$FF80,$7FFF,$FF80,$FFFF,$FFC0
                dc.w    $FFFF,$FFC0,$FFFF,$FFC0,$FFFF,$FFC0,$FFFF,$FFC0
                dc.w    $FFFF,$FFC0,$FFFF,$FFC0,$FFFF,$FFC0,$FFFF,$FFC0
                dc.w    $FFFF,$FFC0,$FFFF,$FFC0,$FFFF,$FFC0,$FFFF,$FFC0
                dc.w    $FFFF,$FFC0,$FFFF,$FFC0,$FFFF,$FFC0,$FFFF,$FFC0
                dc.w    $FFFF,$FFC0,$FFFF,$FFC0,$FFFF,$FFC0,$FFFF,$FFC0
                dc.w    $FFFF,$FFC0,$FFFF,$FFC0,$FFFF,$FFC0,$FFFF,$FFC0
                dc.w    $FFFF,$FFC0,$FFFF,$FFC0,$FFFF,$FFC0,$FFFF,$FFC0
                dc.w    $FFFF,$FFC0,$FFFF,$FFC0,$FFFF,$FFC0,$7FFF,$FF80
                dc.w    $7FFF,$FF80,$7FFF,$FF80,$7FFF,$FF80,$7FFF,$FF80
                dc.w    $7FFF,$FF80,$7FFF,$FF80,$7FFF,$FF80,$3FFF,$FF00
                dc.w    $3FFF,$FF00,$3FFF,$FF00,$3FFF,$FF00,$3FFF,$FF00
                dc.w    $3FFF,$FF00,$3FFF,$FF00,$3FFF,$FF00,$1FFF,$FE00
                dc.w    $1FFF,$FE00,$1FFF,$FE00,$1FFF,$FE00,$0FFF,$FC00
                dc.w    $0FFF,$FC00,$0FFF,$FC00,$0FFF,$FC00,$03FF,$F800
                dc.w    $03FF,$F800,$03FF,$F800,$03FF,$F800,$00FF,$E000
                dc.w    $00FF,$E000,$00FF,$E000,$00FF,$E000,$003F,$8000
                dc.w    $003F,$8000,$003F,$8000,$003F,$8000,$2850,$E088
                dc.w    $D8D8,$D8D8,$2058,$2088,$00D0,$20D0,$00C0,$0090
                dc.w    $2058,$2058,$20A8,$00A0,$2008,$20A8,$2088,$0000
                dc.w    $2088,$2088,$F8D8,$F8D8,$F8D8,$F8D8,$20D8,$20D8
                dc.w    $20D8,$20D8,$20D8,$20D8,$20D8,$20D8,$20A8,$20A8
                dc.w    $20A8,$20A8,$2088,$2088,$2088,$2088,$6C78,$0FC0
                dc.w    $0000,$0000,$0000,$0310,$187A,$7FFF,$FFC1,$F1F8
                dc.w    $F8F0,$7E3F,$03FF,$FFFE,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$7380,$0000,$0000,$0000,$0000
                dc.w    $00E0,$0780,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0001,$8000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0068,$4100
                dc.w    $E108,$400A,$421F,$0082,$0A00,$007F,$FFF1,$E318
                dc.w    $C018,$423F,$0FFF,$FE00,$0000,$0000,$0000,$0002
                dc.w    $0000,$0000,$0000,$007F,$80F0,$0000,$0002,$0000
                dc.w    $0F01,$F000,$0000,$0001,$0210,$8012,$0001,$0000
                dc.w    $0000,$0000,$0001,$8318,$C01A,$4201,$8000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$8108,$400A,$4200,$8000,$0000,$0001,$F428
                dc.w    $8108,$7C08,$7E00,$942E,$8000,$0000,$BFF9,$8318
                dc.w    $FC1A,$7E01,$9FFF,$8000,$0001,$4000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0001,$F819,$8318,$FC1A,$7E01
                dc.w    $981C,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0002,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0007,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0007,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0030,$6000,$0000,$0000,$0000,$0000,$0000
                dc.w    $001F,$C000,$0000,$0000,$0000,$0000,$0000,$0025
                dc.w    $2000,$0000,$0000,$0000,$0000,$0000,$003D,$E000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0002,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0007,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0007,$0000,$0000,$0000,$0000,$0036
                dc.w    $E801,$4000,$7402,$FA80,$0000,$0000,$0004,$FFFF
                dc.w    $C7FA,$7FFF,$FF80,$0000,$0000,$003B,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$003F,$F000,$C002,$7801
                dc.w    $FC00,$0000,$0000,$0000,$0000,$0202,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0602,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0002,$0000,$0000,$0000,$0000,$0000
                dc.w    $EA02,$A40A,$EA0B,$A000,$0000,$0000,$0000,$0FFF
                dc.w    $87F8,$0FFE,$E000,$0000,$0000,$0000,$F000,$6002
                dc.w    $F001,$0000,$0000,$0000,$0000,$FC01,$E3FA,$FC07
                dc.w    $C000,$0000,$0000,$0000,$0000,$0008,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0018,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0004,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$001C,$0000,$0000,$0000,$0000,$0000
                dc.w    $0285,$43F8,$7528,$0000,$0000,$0000,$0000,$03FF
                dc.w    $0000,$07FC,$0000,$0000,$0000,$0000,$0000,$C7F8
                dc.w    $7800,$0000,$0000,$0000,$0000,$0303,$C7F8,$7E18
                dc.w    $0000,$0000,$7FFF,$FFC1,$F1F8,$F8F0,$7E3F,$03FF
                dc.w    $FFFE,$7FFF,$FFC1,$F1F8,$F8F0,$7E3F,$03FF,$FFFE
                dc.w    $7FFF,$FFC1,$F1F8,$F8F0,$7E3F,$03FF,$FFFE,$7FFF
                dc.w    $FFC1,$F1F8,$F8F0,$7E3F,$03FF,$FFFE,$0000,$0000
                dc.w    $0000,$0000,$0001,$8000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0001,$8000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0001,$8000,$0000,$0000,$0000,$0000,$0000,$0001
                dc.w    $8000,$0000,$007F,$FFF1,$E318,$C01A,$423F,$0FFF
                dc.w    $FE00,$007F,$FFF1,$E318,$C01A,$423F,$0FFF,$FE00
                dc.w    $007F,$FFF1,$E318,$C01A,$423F,$0FFF,$FE00,$007F
                dc.w    $FFF1,$E318,$C01A,$423F,$0FFF,$FE00,$0000,$0001
                dc.w    $8318,$C01A,$4201,$8000,$0000,$0000,$0001,$8318
                dc.w    $C01A,$4201,$8000,$0000,$0000,$0001,$8318,$C01A
                dc.w    $4201,$8000,$0000,$0000,$0001,$8318,$C01A,$4201
                dc.w    $8000,$0000,$0001,$FFF9,$8318,$FC1A,$7E01,$9FFF
                dc.w    $8000,$0001,$FFF9,$8318,$FC1A,$7E01,$9FFF,$8000
                dc.w    $0001,$FFF9,$8318,$FC1A,$7E01,$9FFF,$8000,$0001
                dc.w    $FFF9,$8318,$FC1A,$7E01,$9FFF,$8000,$0000,$0000
                dc.w    $0000,$0007,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0007,$0000,$0000,$0000,$0000,$0000,$0000,$0007
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0007,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$003F,$E000,$0000
                dc.w    $0000,$0000,$0000,$0000,$003F,$E000,$0000,$0000
                dc.w    $0000,$0000,$0000,$003F,$E000,$0000,$0000,$0000
                dc.w    $0000,$0000,$003F,$E000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0007,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0007,$0000,$0000,$0000,$0000,$0000,$0000,$0007
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0007,$0000
                dc.w    $0000,$0000,$0000,$003F,$FFFF,$C7FA,$7FFF,$FF80
                dc.w    $0000,$0000,$003F,$FFFF,$C7FA,$7FFF,$FF80,$0000
                dc.w    $0000,$003F,$FFFF,$C7FA,$7FFF,$FF80,$0000,$0000
                dc.w    $003F,$FFFF,$C7FA,$7FFF,$FF80,$0000,$0000,$0000
                dc.w    $0000,$0602,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0602,$0000,$0000,$0000,$0000,$0000,$0000,$0602
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0602,$0000
                dc.w    $0000,$0000,$0000,$0000,$FFFF,$E7FA,$FFFF,$E000
                dc.w    $0000,$0000,$0000,$FFFF,$E7FA,$FFFF,$E000,$0000
                dc.w    $0000,$0000,$FFFF,$E7FA,$FFFF,$E000,$0000,$0000
                dc.w    $0000,$FFFF,$E7FA,$FFFF,$E000,$0000,$0000,$0000
                dc.w    $0000,$001C,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $001C,$0000,$0000,$0000,$0000,$0000,$0000,$001C
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$001C,$0000
                dc.w    $0000,$0000,$0000,$0000,$03FF,$C7F8,$7FFC,$0000
                dc.w    $0000,$0000,$0000,$03FF,$C7F8,$7FFC,$0000,$0000
                dc.w    $0000,$0000,$03FF,$C7F8,$7FFC,$0000,$0000,$0000
                dc.w    $0000,$03FF,$C7F8,$7FFC,$0000,$0000,$FC17,$A000
                dc.w    $FA0F,$4000,$740E,$81E0,$688D,$0BD0,$516A,$0720
                dc.w    $22F4,$0F04,$45E8,$5E0A,$0AD0,$9D16,$1621,$5A2E
                dc.w    $2E02,$C41C,$5E05,$E8BC,$BD0B,$C170,$0005,$0000
                dc.w    $000B,$0000,$0016,$0000,$000D,$0000,$000A,$0000
                dc.w    $0004,$0000,$0009,$0000,$0002,$0000,$0005,$0000
                dc.w    $000B,$0000,$8006,$0000,$400D,$0000,$0025,$8000
                dc.w    $004B,$4000,$0090,$9000,$0020,$2000,$0000,$5000
                dc.w    $0000,$B000,$0009,$6000,$0012,$8000,$0024,$0000
                dc.w    $0040,$0000,$8096,$9000,$402D,$2000,$0025,$8000
                dc.w    $004B,$4000,$0090,$9000,$0020,$2000,$0000,$4000
                dc.w    $0004,$8000,$0009,$6000,$0000,$D000,$01A0,$A000
                dc.w    $0141,$4000,$8096,$8000,$402D,$0000,$0001,$A000
                dc.w    $0003,$4000,$0006,$8000,$000D,$2000,$0018,$4000
                dc.w    $0030,$A000,$0061,$6000,$00C0,$C000,$01A5,$A000
                dc.w    $014B,$4000,$8000,$8000,$4001,$2000,$0025,$A000
                dc.w    $004B,$4000,$0090,$0000,$0020,$0000,$005A,$4000
                dc.w    $00B4,$A000,$0161,$6000,$0000,$D000,$0000,$A000
                dc.w    $0141,$4000,$8096,$8000,$402D,$0000,$0025,$8000
                dc.w    $004B,$4000,$0090,$9000,$0020,$2000,$0050,$0000
                dc.w    $00B4,$8000,$0069,$6000,$00D0,$D000,$00A0,$A000
                dc.w    $0049,$4000,$8016,$8000,$402D,$0000,$004B,$4000
                dc.w    $0096,$9000,$0001,$2000,$0000,$4000,$0000,$8000
                dc.w    $0001,$4000,$0002,$8000,$0005,$8000,$000B,$0000
                dc.w    $0006,$0000,$800C,$0000,$401A,$0000,$0025,$8000
                dc.w    $004B,$4000,$0090,$8000,$0021,$2000,$005A,$4000
                dc.w    $00B4,$A000,$0161,$6000,$00C0,$D000,$01A0,$A000
                dc.w    $0141,$4000,$8096,$8000,$402D,$0000,$0025,$8000
                dc.w    $004B,$4000,$0090,$9000,$0020,$2000,$0058,$5000
                dc.w    $0034,$B000,$0029,$6000,$0000,$D000,$00A0,$A000
                dc.w    $0049,$4000,$8016,$8000,$402D,$0000,$0385,$A000
                dc.w    $074B,$4800,$0696,$1600,$010C,$0C00,$025A,$1A00
                dc.w    $0094,$1400,$0148,$0800,$02D2,$1200,$0184,$0400
                dc.w    $034B,$0A00,$8286,$9400,$4105,$2800,$0017,$E000
                dc.w    $000F,$E000,$000F,$C3E0,$008F,$CFD0,$016F,$CF20
                dc.w    $02FF,$DF00,$05FF,$DE00,$0AFF,$DD00,$167F,$DA00
                dc.w    $2E3F,$C400,$5F1F,$E800,$BF0F,$C000,$0005,$0000
                dc.w    $000B,$0000,$0017,$0000,$000F,$0000,$000F,$0000
                dc.w    $000F,$0000,$000F,$0000,$000F,$0000,$000F,$0000
                dc.w    $000F,$0000,$800E,$0000,$000D,$0000,$0005,$C000
                dc.w    $000B,$E000,$0011,$F000,$0020,$F000,$0000,$F000
                dc.w    $0003,$F000,$000F,$E000,$003F,$8000,$007C,$0000
                dc.w    $00F0,$0000,$80FE,$8000,$00FD,$0000,$0005,$C000
                dc.w    $000B,$E000,$0011,$F000,$0020,$F000,$0001,$E000
                dc.w    $000F,$C000,$000F,$E000,$0001,$D000,$01E0,$A000
                dc.w    $01F1,$4000,$80FE,$8000,$007D,$0000,$0001,$E000
                dc.w    $0003,$E000,$0007,$E000,$000F,$E000,$001D,$E000
                dc.w    $0039,$E000,$0071,$E000,$00E1,$C000,$01FF,$A000
                dc.w    $01FF,$4000,$8000,$8000,$0001,$0000,$0005,$E000
                dc.w    $000B,$E000,$0010,$0000,$0020,$0000,$005F,$C000
                dc.w    $00BF,$E000,$0161,$E000,$0000,$D000,$0000,$A000
                dc.w    $01E1,$4000,$80FE,$8000,$007D,$0000,$0005,$C000
                dc.w    $000B,$E000,$0011,$F000,$0020,$F000,$0050,$0000
                dc.w    $00BF,$C000,$007F,$E000,$00F9,$D000,$00F0,$A000
                dc.w    $00F9,$4000,$807E,$8000,$003D,$0000,$000B,$F000
                dc.w    $0017,$F000,$0001,$E000,$0001,$E000,$0003,$C000
                dc.w    $0003,$C000,$0007,$8000,$0007,$8000,$000F,$0000
                dc.w    $000E,$0000,$801C,$0000,$001A,$0000,$0005,$8000
                dc.w    $000B,$C000,$0011,$E000,$0021,$E000,$005F,$C000
                dc.w    $00BF,$E000,$0171,$E000,$00E0,$D000,$01E0,$A000
                dc.w    $01F1,$4000,$80FE,$8000,$007D,$0000,$0005,$C000
                dc.w    $000B,$E000,$0011,$F000,$0020,$F000,$0059,$F000
                dc.w    $003F,$F000,$003F,$E000,$0000,$D000,$00F0,$A000
                dc.w    $00F9,$4000,$807E,$8000,$003D,$0000,$0005,$F800
                dc.w    $000B,$FC00,$0017,$3E00,$000E,$1C00,$005E,$1A00
                dc.w    $009E,$1400,$015E,$0800,$02DE,$1000,$01DE,$0000
                dc.w    $03DF,$0000,$83CE,$8000,$03C5,$0000,$FE08,$0000
                dc.w    $FF10,$0000,$7F80,$0010,$7F40,$002C,$7E80,$001C
                dc.w    $7D00,$003E,$7A00,$013E,$7400,$023E,$6800,$053E
                dc.w    $5000,$0B3C,$A000,$07FC,$4000,$23F0,$000A,$0000
                dc.w    $0014,$0000,$0008,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$4001,$0000,$C002,$0000,$003A,$0000
                dc.w    $0074,$0000,$00E8,$0000,$00D0,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$4001,$7000,$C002,$F000,$003A,$0000
                dc.w    $0074,$0000,$00E8,$0000,$00D0,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$2000,$0000,$5000
                dc.w    $0000,$B000,$4001,$6000,$C002,$C000,$0002,$0000
                dc.w    $0004,$0000,$0008,$0000,$0010,$0000,$0020,$0000
                dc.w    $0040,$0000,$0080,$0000,$0100,$2000,$0000,$5000
                dc.w    $0000,$B000,$4001,$6000,$C000,$E000,$007A,$0000
                dc.w    $0074,$0000,$00E0,$0000,$00D0,$0000,$00A0,$0000
                dc.w    $0140,$0000,$0080,$1000,$0000,$2000,$0000,$5000
                dc.w    $0000,$B000,$4001,$6000,$C002,$C000,$003A,$0000
                dc.w    $0074,$0000,$00E8,$0000,$00D0,$0000,$00A0,$0000
                dc.w    $0040,$0000,$0080,$0000,$0000,$2000,$0000,$5000
                dc.w    $0000,$B000,$4001,$6000,$C002,$C000,$00F4,$0000
                dc.w    $00E8,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0001,$0000,$4002,$0000,$C004,$0000,$003A,$0000
                dc.w    $0074,$0000,$00E0,$0000,$00D0,$0000,$0020,$0000
                dc.w    $0040,$0000,$0080,$1000,$0100,$2000,$0000,$5000
                dc.w    $0000,$B000,$4001,$6000,$C002,$C000,$003A,$0000
                dc.w    $0074,$0000,$00E8,$0000,$00D0,$0000,$00A0,$0000
                dc.w    $0040,$0000,$0000,$1000,$0000,$2000,$0000,$5000
                dc.w    $0000,$B000,$4001,$6000,$C002,$C000,$03C2,$0000
                dc.w    $07C4,$0000,$07C8,$0000,$03D0,$0200,$0380,$0400
                dc.w    $0340,$0A00,$0280,$1600,$0100,$0E00,$0200,$1E00
                dc.w    $0000,$3E00,$4001,$7C00,$C002,$F800,$0102,$0405
                dc.w    $0607,$0809,$0B0C,$0D0E,$0F10,$1213,$1415,$1618
                dc.w    $191A,$1B1C,$1D1F,$2021,$2223,$2526,$2728,$292A
                dc.w    $2C2D,$2E2F,$3031,$3334,$3502,$0406,$0709,$0B0D
                dc.w    $0F11,$1315,$1618,$1A1C,$1E20,$2223,$2527,$292B
                dc.w    $2D2F,$3132,$3436,$383A,$3C3E,$3F41,$4345,$4749
                dc.w    $4B4D,$4E50,$5254,$0306,$090C,$0F13,$1619,$1C1F
                dc.w    $2225,$282B,$2E31,$3538,$3B3E,$4144,$474A,$4D50
                dc.w    $5356,$5A5D,$6063,$6669,$6C6F,$7275,$787C,$7F82
                dc.w    $8588,$8B04,$090D,$1115,$1A1E,$2227,$2B2F,$3338
                dc.w    $3C40,$4549,$4D51,$565A,$5E63,$676B,$7074,$787C
                dc.w    $8185,$898E,$9296,$9A9F,$A3A7,$ACB0,$B4B8,$BDC1
                dc.w    $050B,$1016,$1B21,$262C,$3137,$3C42,$474D,$5258
                dc.w    $5D63,$686E,$7379,$7E84,$898F,$949A,$9FA5,$AAB0
                dc.w    $B5BB,$C0C6,$CBD1,$D6DC,$E1E7,$ECF2,$F700,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000,$0000,$0000,$0000,$0000,$0000,$0000,$0000
                dc.w    $0000
