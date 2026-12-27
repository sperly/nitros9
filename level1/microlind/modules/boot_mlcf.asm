********************************************************************
* Boot - microlind CompactFlash Boot Module
* Provides HWInit, HWTerm, HWRead which are called by code in
* "use"d boot_common.asm
*
* The card runs in 8-bit mode with LBA addressing.  Each 512-byte sector
* holds two 256-byte OS-9 sectors, in the layout RBSuper uses.
*
* Edt/Rev  YYYY/MM/DD  Modified by
* Comment
* ------------------------------------------------------------------
*   1      2026/12/27  microlind port
* Created.

                    nam       Boot
                    ttl       microlind CompactFlash Boot Module

                  IFP1
                    use       defsfile
                    use       ide.d
                  ENDC

tylg                set       Systm+Objct
atrv                set       ReEnt+rev
rev                 set       $00
edition             set       1

                    mod       eom,name,tylg,atrv,start,size

* on-stack static storage
                    org       0
seglist             rmb       2         pointer to segment list
blockloc            rmb       2         pointer to memory requested
blockimg            rmb       2         duplicate of the above
bootsize            rmb       2         size in bytes
LSN0Ptr             rmb       2         LSN0 pointer (used by boot_common.asm)
size                equ       .

name                fcs       /Boot/
                    fcb       edition

* Common booter-required defines
LSN24BIT            equ       1
FLOPPY              equ       0

                    use       boot_common.asm

* HWInit - Initialize the device
*   Entry: Y = hardware address
*   Exit:  Carry Clear = OK, Set = Error
*          B = error (Carry Set)
HWInit              lda       #%11100000 ; master, LBA
                    sta       DevHead,y
                    bsr       WaitRdy
                    bcs       NoCard
                    lda       #1        ; 8-bit transfers
                    sta       Features,y
                    lda       #S$SETFEA
                    sta       Command,y
                    bsr       WaitRdy
                    bcs       NoCard
HWTerm              clrb
                    rts

* Wait for the card: not busy, and ready.
WaitRdy             ldd       #(BusyBit+DrdyBit)*256+DrdyBit
* Wait until the status, masked with A, equals B.
WaitFor             pshs      x,d
                    lde       #20       ; several seconds in all
                    ldx       #0
wait@               lda       Status,y
                    anda      ,s
                    cmpa      1,s
                    beq       ok@       ; leaves the carry clear
                    leax      -1,x
                    bne       wait@
                    dece
                    bne       wait@
                    comb
ok@                 puls      d,x,pc

NoCard              leax      >CardMsg,pcr
                    bra       Fail
ReadErr             leax      >ReadMsg,pcr
* Print the message at X, pause so that the kernel's retries are
* readable, and return an error.
Fail                jsr       >ROM.PutS
                    lde       #8
                    ldx       #0
pause@              leax      -1,x
                    bne       pause@
                    dece
                    bne       pause@
                    ldb       #E$NotRdy
                    coma
                    rts

* HWRead - Read a 256 byte sector from the device
*   Entry: Y = hardware address
*          B = bits 23-16 of LSN
*          X = bits 15-0  of LSN
*          blockloc,u = ptr to 256 byte sector
*   Exit:  X = ptr to data (i.e. ptr in blockloc,u)
*          Carry Clear = OK, Set = Error
HWRead              pshs      x,b
                    bsr       WaitRdy
                    bcs       bad@
                    lsr       ,s        ; lsn / 2 = card sector
                    ror       1,s
                    ror       2,s
                    tfr       cc,a      ; remember which half (carry)
                    sta       ,-s
                    lda       #1
                    sta       SectCnt,y
                    lda       3,s
                    sta       SectNum,y
                    lda       2,s
                    sta       CylLow,y
                    lda       1,s
                    sta       CylHigh,y
                    lda       #%11100000
                    sta       DevHead,y
                    lda       #S$READ
                    sta       Command,y
                    ldd       #BusyBit*256
                    bsr       WaitFor
                    bcs       bad1@
                    lda       Status,y
                    bita      #ErrBit
                    bne       bad1@
                    ldd       #DrqBit*256+DrqBit
                    bsr       WaitFor
                    bcs       bad1@
                    ldx       blockloc,u
                    clrb
                    lsr       ,s        ; second half?
                    bcc       copy@
skip@               lda       DataReg,y ; yes, read past the first
                    decb
                    bne       skip@
copy@               lda       DataReg,y
                    sta       ,x+
                    decb
                    bne       copy@
rest@               lda       Status,y  ; drain what is left
                    bita      #DrqBit
                    beq       done@
                    lda       DataReg,y
                    bra       rest@
done@               leas      4,s
                    ldx       blockloc,u
                    clrb
                    rts
bad1@               leas      1,s
bad@                leas      3,s
                    lbra      ReadErr

CardMsg             fcc       "No CompactFlash card"
                    fcb       C$CR,C$LF,0
ReadMsg             fcc       "CompactFlash read error"
                    fcb       C$CR,C$LF,0

Address             fdb       CFBase

                    emod
eom                 equ       *
                    end
