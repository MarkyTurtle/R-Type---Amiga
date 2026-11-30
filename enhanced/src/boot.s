;==============================================================================
; R-Type (Amiga) enhanced - the bootblock of the AmigaDOS (OFS, DOS\0) disk
; (Kickstart 1.3 boots only DOS\0 floppies)
;
; As the original (original/src/bootblock.s), with the OS still running:
;  1. bitplane/copper DMA off, COLOR00 black
;  2. the largest block of fast/slow memory for the game's file cache
;     (AvailMem/AllocMem, MemBase 64K aligned, MemLimit its end); with none,
;     after the boot file is read (step 4), the largest block of chip memory,
;     the part above $80000 (the game uses the first 512K): a basic A1200's
;     1.5MB, a 1MB-chip A500's or A600's 512K
;  3. the drive booted from: trackdisk.device's units 3..0 are opened in turn
;     (an IORequest on the stack) until one is the boot IORequest's unit (DF0
;     if none is).  Kickstart 1.3 boots only from DF0; 2.0 and later from any
;     drive (the early startup menu).  Every later read (stage 2, the game)
;     uses that drive.
;  4. reads the boot file (the packed title picture + font, then stage 2)
;     with trackdisk CMD_READ, into memory claimed from exec (AllocAbs): its blocks - stored in one run from block 2 -
;     go to BOOT_RAW, so that they end at $7A7A0 (where the original's boot
;     read ended), then the motor off, and the OFS block headers are
;     squeezed out: the file's bytes moved up to end at $7A7A0
;  5. the CPU caches off (Kickstart 2.0+: CacheControl): the game's code
;     modifies itself (the TFMX player patches its own jmp targets), which a
;     68020's instruction cache would run stale (the A1200 reset as the music
;     started).  Kickstart 1.3 turns no caches on.
;  6. jumps to stage 2 (STAGE2_ORG) with d0 = MemBase, d1 = MemLimit,
;     d2 = the drive, d3 = exec's AttnFlags (the CPU: stage 2 sets the VBR)
;
; BOOT_RAW, BOOT_BLOCKS, BOOT_LAST (bytes in its last block) and STAGE2_ORG
; come from the build (build/layout.i).
;==============================================================================
                include "layout.i"

_LVOAllocMem    equ     -198
_LVOAllocAbs    equ     -204
_LVOAvailMem    equ     -216
_LVODoIO        equ     -456
_LVOCacheControl equ    -648            ; (exec 37+)
LIB_VERSION     equ     $14
AttnFlags       equ     $128
_LVOOpenDevice  equ     -444
MEMF_CHIP       equ     $00002
MEMF_FAST       equ     $00004
GAME_TOP        equ     $80000          ; the game's memory ends here
MEMF_LARGEST    equ     $20000
IO_DEVICE       equ     $14
IO_UNIT         equ     $18
IO_COMMAND      equ     $1C
IO_LENGTH       equ     $24
IO_DATA         equ     $28
IO_OFFSET       equ     $2C
CMD_READ        equ     2
TD_MOTOR        equ     9
DMACON          equ     $DFF096
COLOR00         equ     $DFF180
BOOT_LOAD_OFS   equ     $400            ; block 2
BOOT_END        equ     $7A7A0          ; the boot file ends here

                org     0
                dc.b    "DOS",0         ; OFS
                dc.l    0               ; checksum (the build tool)
                dc.l    880             ; root block

BootEntry:
                move.w  #$0180,DMACON           ; bitplane and copper DMA off
                clr.w   COLOR00
                movea.l a1,a5                   ; the boot IORequest
        ; --- memory for the game's cache, as the original -------------------
                movea.l ($4).l,a6
                move.l  #MEMF_FAST|MEMF_LARGEST,d1
                jsr     _LVOAvailMem(a6)
                move.l  d0,d6                   ; size
                move.l  #MEMF_FAST,d1
                jsr     _LVOAllocMem(a6)        ; -> address (0: none)
                add.l   d0,d6                   ; MemLimit
                clr.w   d0
                move.l  d0,d5                   ; MemBase (64K aligned) or 0
        ; --- the drive booted from (as the GnG enhanced bootblock) ----------
                movea.l IO_UNIT(a5),a3          ; the boot unit
                movea.l IO_DEVICE(a5),a4
                movea.l $A(a4),a4               ; the device's name
                lea     -$30(a7),a7             ; an IORequest
                moveq   #3,d7
.unit:          movea.l a4,a0
                movea.l a7,a1
                move.l  d7,d0
                moveq   #0,d1
                movem.l d5-d7/a3-a5,-(a7)
                jsr     _LVOOpenDevice(a6)
                movem.l (a7)+,d5-d7/a3-a5
                tst.b   d0
                bne.b   .next
                cmpa.l  IO_UNIT(a7),a3          ; the one booted from?
                beq.b   .found
.next:          dbra    d7,.unit
                moveq   #0,d7                   ; none: DF0
.found:         lea     $30(a7),a7
        ; --- read the boot file ---------------------------------------------
        ; its blocks go to a fixed place while the OS still runs: claim it from
        ; exec first (AllocAbs), so nothing of the OS is there.  (On a 512K
        ; Kickstart 1.3 machine it is free anyway; Kickstart 3.1 on 2MB lays
        ; its memory out differently, and the A1200 crashed with an OS task's
        ; illegal instruction.)  If it can't be had, read there as before.
                move.l  #BOOT_BLOCKS*512,d0
                lea     BOOT_RAW,a1
                movem.l d5-d7,-(a7)
                jsr     _LVOAllocAbs(a6)
                movem.l (a7)+,d5-d7
                movea.l a5,a1
                move.w  #CMD_READ,IO_COMMAND(a1)
                move.l  #BOOT_RAW,IO_DATA(a1)
                move.l  #BOOT_BLOCKS*512,IO_LENGTH(a1)
                move.l  #BOOT_LOAD_OFS,IO_OFFSET(a1)
                movem.l d5-d7,-(a7)
                jsr     _LVODoIO(a6)
                movea.l a5,a1
                move.w  #TD_MOTOR,IO_COMMAND(a1)
                clr.l   IO_LENGTH(a1)           ; motor off
                jsr     _LVODoIO(a6)
                movem.l (a7)+,d5-d7
        ; --- no fast or slow memory: chip memory above the game's 512K ------
        ; only now, with the drive opened and the boot file read: taking the
        ; largest chip block leaves the OS little or none, and Kickstart 1.x's
        ; trackdisk.device allocates chip buffers when a unit is opened without
        ; checking (a 512K A500 halted, purple screen)
                tst.l   d5
                bne.b   .mem_done
                move.l  #MEMF_CHIP|MEMF_LARGEST,d1
                jsr     _LVOAvailMem(a6)
                move.l  d0,d6                   ; size
                move.l  #MEMF_CHIP,d1
                jsr     _LVOAllocMem(a6)        ; -> address (0: none)
                tst.l   d0
                beq.b   .no_mem
                add.l   d0,d6                   ; its end: MemLimit
                cmpi.l  #GAME_TOP,d0
                bcc.b   .above
                move.l  #GAME_TOP,d0            ; (the part below is the game's)
.above:         addi.l  #$FFFF,d0               ; 64K aligned, up: inside the block
                clr.w   d0
                cmp.l   d6,d0
                bcc.b   .no_mem                 ; nothing above $80000 (512K chip)
                move.l  d0,d5                   ; MemBase
                bra.b   .mem_done
.no_mem:        moveq   #0,d5                   ; no cache
                moveq   #0,d6
.mem_done:
        ; --- the caches off (Kickstart 2.0 and later) --------------------
                cmpi.w  #37,LIB_VERSION(a6)
                bcs.b   .nocache
                moveq   #0,d0                   ; no cache bits on,
                moveq   #-1,d1                  ; for every cache
                jsr     _LVOCacheControl(a6)
.nocache:       move.w  AttnFlags(a6),d4        ; the CPU, for stage 2
        ; --- the block headers out: each block's bytes moved up -------------
                lea     BOOT_RAW+(BOOT_BLOCKS-1)*512+24+BOOT_LAST,a0
                lea     BOOT_END,a1
                move.w  #BOOT_BLOCKS-1,d0
                move.w  #BOOT_LAST,d1
.blk:           subq.w  #1,d1
.cp:            move.b  -(a0),-(a1)
                dbra    d1,.cp
                lea     -24(a0),a0              ; skip the block's header
                move.w  #488,d1
                dbra    d0,.blk
                move.l  d5,d0                   ; MemBase
                move.l  d6,d1                   ; MemLimit
                move.l  d7,d2                   ; the drive
                moveq   #0,d3
                move.w  d4,d3                   ; AttnFlags
                jmp     STAGE2_ORG

                ifgt    *-1024
                fail    "the bootblock is over 1024 bytes"
                endc
                dcb.b   1024-*,0
