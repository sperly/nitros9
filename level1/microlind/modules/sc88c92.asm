********************************************************************
* sc88c92 - XR88C92 DUART Driver
*
* Each channel is a device of its own; the descriptor gives the address of
* the channel's registers.  Reception is interrupt driven through a
* 128-byte buffer.  Transmission is polled: the chip has an 8-byte FIFO,
* so the driver rarely waits.
*
* Both channels share the interrupt mask register, which cannot be read
* back.  The driver therefore always enables receive interrupts for both
* channels, and turns a channel off by disabling its receiver.
*
* Edt/Rev  YYYY/MM/DD  Modified by
* Comment
* ------------------------------------------------------------------
*   1      2026/12/27  microlind port
* Created.

                    nam       sc88c92
                    ttl       XR88C92 DUART Driver

                  IFP1
                    use       defsfile
                  ENDC

tylg                set       Drivr+Objct
atrv                set       ReEnt+rev
rev                 set       $00
edition             set       1

RxSize              equ       128       receive buffer size (a power of two)
RxHigh              equ       RxSize-24 send XOFF at this many characters
RxLow               equ       16        send XON when down to this many

* Device static storage
                    org       V.SCF
RxCnt               rmb       1         characters in the buffer
RxGet               rmb       1         offset of the next one to read
RxPut               rmb       1         offset of the next free place
TxHold              rmb       1         nonzero: XOFF received
RxHold              rmb       1         nonzero: XOFF sent
SigPID              rmb       1         SS.SSig process ID (MUST immediately precede SigCode)
SigCode             rmb       1         SS.SSig signal code
Setting             rmb       2         parity and baud bytes, as SS.ComSt takes them
RxBuf               rmb       RxSize
size                equ       .

                    mod       eom,name,tylg,atrv,start,size

                    fcb       UPDAT.    access mode(s)

name                fcs       /sc88c92/
                    fcb       edition

start               lbra      Init
                    lbra      Read
                    lbra      Write
                    lbra      GetStat
                    lbra      SetStat
                    lbra      Term

* Interrupt polling packets: flip, mask, priority
PktA                fcb       0,ISR.RxA,10
PktB                fcb       0,ISR.RxB,10

* Clock select code for each baud rate from B110 to B115200; 0 = unsupported.
BaudTbl             fcb       0,0,0,0,0 110, 300, 600, 1200, 2400
                    fcb       $99,$BB,$33 4800, 9600, 19200
                    fcb       $CC,$55,$66 38400, 57600, 115200
BaudCnt             equ       *-BaudTbl

;;; Init
;;;
;;; Set up a channel and its interrupt service.
;;;
;;; Entry:   Y = Address of the device descriptor.
;;;          U = Address of the device memory area.
;;;
;;; Exit:   CC = Carry clear on success.
;;;
;;; Error:   B = Error code.
;;;         CC = Carry set on error.
Init                ldd       IT.PAR,y  ; parity and baud from the descriptor
                    bsr       SetPort
                    bcs       InitEx
                    ldd       V.PORT,u
                    leax      <PktA,pcr
                    bitb      #UARTB-UARTA ; channel B?
                    beq       chana@
                    leax      <PktB,pcr
chana@              andb      #$F0      ; d = the DUART's base
                    orb       #U.ISR    ; d = its interrupt status register
                    leay      >IRQSvc,pcr
                    os9       F$IRQ
                    bcs       InitEx
                    ldx       V.PORT,u
                    lda       #CR.RxOn+CR.TxOn
                    sta       U.CR,x
                    lda       #ISR.RxA+ISR.RxB
                    sta       >UARTBase+U.IMR
                    clrb
InitEx              rts

;;; SetPort
;;;
;;; Program a channel's character format and speed.
;;;
;;; Entry:   A = Parity byte, as in IT.PAR.
;;;          B = Baud byte, as in IT.BAU.
;;;          U = Address of the device memory area.
;;;
;;; Error:   B = E$IllArg.
;;;         CC = Carry set if the speed is not supported.
;;;
;;; Preserves: Y and U.
SetPort             pshs      y,d
                    leay      <BaudTbl,pcr
                    andb      #%00001111 ; baud rate code
                    cmpb      #BaudCnt
                    bhs       bad@
                    lde       b,y       ; e = clock select code
                    beq       bad@
                    ldb       #MR1.RTS+%00010011 ; 8 bits, no parity
                    bita      #%00100000 ; parity on?
                    beq       word@
                    andb      #^%00011000 ; yes
                    bita      #%01000000 ; even?
                    bne       word@
                    orb       #%00000100 ; no, odd
word@               lda       1,s
                    bita      #%00100000 ; 7-bit words?
                    beq       stop@
                    decb
stop@               ldf       #MR2.CTS+$07 ; 1 stop bit
                    tsta                ; 2 stop bits?
                    bpl       set@
                    ldf       #MR2.CTS+$0F
set@                ldx       V.PORT,u
                    pshs      b
                    ldy       #5000     ; let the last characters out, for up
drain@              ldb       U.SR,x    ; to about 40 ms
                    bitb      #SR.TxEmt
                    bne       empty@
                    leay      -1,y
                    bne       drain@
empty@              puls      b
                    pshs      cc
                    orcc      #IntMasks
                    lda       #CR.RxOff+CR.TxOff
                    sta       U.CR,x
                    lda       #CR.RstRx
                    sta       U.CR,x
                    lda       #CR.RstTx
                    sta       U.CR,x
                    lda       #CR.RstEr
                    sta       U.CR,x
                    lda       #CR.MR0
                    sta       U.CR,x
                    lda       #MR0.Tbl
                    sta       U.MR,x
                    stb       U.MR,x
                    stf       U.MR,x
                    ste       U.CSR,x
                    lda       #CR.RxOn+CR.TxOn
                    sta       U.CR,x
                    puls      cc
                    puls      d
                    std       Setting,u
                    clrb
                    puls      y,pc
bad@                comb
                    puls      d
                    ldb       #E$IllArg
                    puls      y,pc

;;; Term
;;;
;;; Shut a channel down.
;;;
;;; Entry:   U = Address of the device memory area.
Term                ldx       V.PORT,u
                    lda       #CR.RxOff+CR.TxOff
                    sta       U.CR,x
                    tfr       x,d
                    andb      #$F0
                    orb       #U.ISR
                    ldx       #0        ; remove the polling table entry
                    leay      >IRQSvc,pcr
                    os9       F$IRQ
                    clrb
                    rts

;;; Read
;;;
;;; Return the next character, sleeping until there is one.
;;;
;;; Entry:   Y = Address of the path descriptor.
;;;          U = Address of the device memory area.
;;;
;;; Exit:    A = Character.
;;;         CC = Carry clear on success.
;;;
;;; Error:   B = Error code.
;;;         CC = Carry set on error.
Read                pshs      cc
again@              orcc      #IntMasks
                    ldb       V.ERR,u   ; line errors since the last read?
                    bne       error@
                    ldb       RxCnt,u
                    beq       wait@
                    dec       RxCnt,u
                    ldb       RxGet,u
                    leax      RxBuf,u
                    abx
                    lda       ,x
                    incb
                    andb      #RxSize-1
                    stb       RxGet,u
                    ldb       RxHold,u  ; did we stop the sender?
                    beq       done@
                    ldb       RxCnt,u   ; yes; is there room again?
                    cmpb      #RxLow
                    bhi       done@
                    bsr       TxWait
                    beq       done@     ; no room; try again at the next read
                    clr       RxHold,u
                    ldb       V.XON,u
                    stb       U.Data,x
done@               puls      cc
                    clrb
                    rts
error@              stb       PD.ERR,y
                    clr       V.ERR,u
                    puls      cc
                    comb
                    ldb       #E$Read
                    rts
* Nothing buffered.  Interrupts stay masked until the process is asleep,
* so a character arriving now still wakes it.
wait@               lda       V.BUSY,u
                    sta       V.WAKE,u
                    ldx       #0
                    os9       F$Sleep
                    ldx       >D.Proc
                    ldb       <P$Signal,x ; woken by a signal?
                    beq       state@
                    cmpb      #S$Intrpt
                    bls       signal@   ; one that ends the read
state@              ldb       P$State,x
                    bitb      #Condem
                    beq       again@
                    ldb       #E$PrcAbt
signal@             clr       V.WAKE,u
                    puls      cc
                    orcc      #Carry
                    rts

;;; Write
;;;
;;; Send a character, waiting for room in the transmit FIFO.
;;;
;;; Entry:   A = Character.
;;;          Y = Address of the path descriptor.
;;;          U = Address of the device memory area.
;;;
;;; Exit:   CC = Carry clear on success.
;;;
;;; Error:   B = Error code.
;;;         CC = Carry set on error.
Write               pshs      a
again@              ldb       TxHold,u  ; stopped by XOFF?
                    bne       sleep@
                    bsr       TxWait
                    bne       send@
* CTS or XOFF holds the line: let others run between attempts.
sleep@              ldx       #1
                    os9       F$Sleep
                    ldx       >D.Proc
                    ldb       <P$Signal,x
                    beq       state@
                    cmpb      #S$Intrpt
                    bls       signal@
state@              ldb       P$State,x
                    bitb      #Condem
                    beq       again@
                    ldb       #E$PrcAbt
signal@             coma
                    puls      a,pc
send@               puls      a
                    sta       U.Data,x
                    clrb
                    rts

* Wait up to about 10 ms, several characters at the lowest speed, for room
* in the transmit FIFO.  Returns the channel in X, and Z set if there is no
* room.  Preserves A.
TxWait              ldx       V.PORT,u
                    ldw       #1000
poll@               ldb       U.SR,x
                    bitb      #SR.TxRdy
                    bne       ex@
                    decw
                    bne       poll@
ex@                 rts

;;; GetStat
;;;
;;; Entry:   A = Function code.
;;;          Y = Address of the path descriptor.
;;;          U = Address of the device memory area.
;;;
;;; Error:   B = Error code.
;;;         CC = Carry set on error.
GetStat             ldx       PD.RGS,y
                    cmpa      #SS.EOF
                    beq       ok@
                    cmpa      #SS.Ready
                    bne       size@
                    ldb       RxCnt,u
                    beq       none@
                    stb       R$B,x
ok@                 clrb
                    rts
none@               comb
                    ldb       #E$NotRdy
                    rts
size@               cmpa      #SS.ScSiz
                    bne       comm@
                    ldy       PD.DEV,y
                    ldy       V$DESC,y
                    clra
                    ldb       IT.COL,y
                    std       R$X,x
                    ldb       IT.ROW,y
                    std       R$Y,x
                    clrb
                    rts
comm@               cmpa      #SS.ComSt
                    bne       BadCall
                    ldd       Setting,u
                    std       R$Y,x
                    clr       R$B,x     ; no carrier or DSR lines to report
                    clrb
                    rts

BadCall             comb
                    ldb       #E$UnkSvc
                    rts

;;; SetStat
;;;
;;; Entry:   A = Function code.
;;;          Y = Address of the path descriptor.
;;;          U = Address of the device memory area.
;;;
;;; Error:   B = Error code.
;;;         CC = Carry set on error.
SetStat             ldx       PD.RGS,y
                    cmpa      #SS.ComSt
                    bne       ssig@
                    ldd       R$Y,x
                    cmpd      Setting,u ; scf asks for this at every open
                    lbne      SetPort
                    clrb
                    rts
ssig@               cmpa      #SS.SSig
                    bne       relea@
                    lda       PD.CPR,y  ; process to signal
                    ldb       R$X+1,x   ; and the signal
                    pshs      cc
                    orcc      #IntMasks
                    tst       RxCnt,u   ; data there already?
                    bne       now@
                    std       SigPID,u  ; no, signal when some arrives
                    puls      cc
                    clrb
                    rts
now@                puls      cc
                    os9       F$Send
                    rts
relea@              cmpa      #SS.Relea
                    beq       clear@
                    cmpa      #SS.Close
                    bne       open@
clear@              lda       PD.CPR,y
                    cmpa      SigPID,u
                    bne       ok@
                    clr       SigPID,u
ok@                 clrb
                    rts
open@               cmpa      #SS.Open
                    beq       ok@
                    cmpa      #SS.Break
                    bne       BadCall
                    ldx       V.PORT,u
                    lda       #CR.BrkOn
                    sta       U.CR,x
                    ldx       #TkPerSec/2
                    os9       F$Sleep
                    ldx       V.PORT,u
                    lda       #CR.BrkOf
                    sta       U.CR,x
                    clrb
                    rts

;;; IRQSvc
;;;
;;; Move received characters to the buffer and wake the reader.
;;;
;;; Entry:   U = Address of the device memory area.
;;;
;;; Exit:   CC = Carry clear: the interrupt was served.
IRQSvc              ldx       V.PORT,u
                    lda       U.SR,x
                    bita      #SR.RxRdy
                    beq       wake@
                    bsr       Receive
                    bra       IRQSvc
wake@               lda       V.WAKE,u  ; anyone waiting?
                    beq       done@
                    clr       V.WAKE,u
                    ldb       #S$Wake
                    os9       F$Send
done@               clrb
                    rts

* Handle one character.  A = status, X = channel registers.
Receive             ldb       U.Data,x
                    exg       a,b       ; a = character, B = status
                    bitb      #SR.Brk+SR.Frm+SR.Par+SR.Ovr
                    beq       good@
                    lde       #CR.RstEr
                    ste       U.CR,x
                    bitb      #SR.Brk
                    beq       fault@
                    lda       V.QUIT,u  ; a break counts as the quit key
                    bra       good@
fault@              pshs      b
                    lsrb                ; to the V.ERR bits: 0 = parity,
                    lsrb                ; 1 = framing, 2 = overrun
                    lsrb
                    lsrb
                    lsrb
                    andb      #%00000011
                    bcc       noovr@
                    orb       #%00000100
noovr@              orb       V.ERR,u
                    stb       V.ERR,u
                    puls      b
                    bitb      #SR.Frm+SR.Par ; only an overrun leaves the
                    beq       good@     ; character good
                    rts
good@               tsta                ; nulls are never special
                    beq       store@
                    cmpa      V.INTR,u
                    bne       quit@
                    ldb       #S$Intrpt
                    bra       signal@
quit@               cmpa      V.QUIT,u
                    bne       pause@
                    ldb       #S$Abort
signal@             pshs      a
                    lda       V.LPRC,u  ; signal the last process here
                    beq       sent@
                    os9       F$Send
sent@               puls      a
                    bra       store@
pause@              cmpa      V.PCHR,u
                    bne       xon@
                    ldx       V.DEV2,u  ; pause the device that echoes
                    beq       store@
                    sta       V.PAUS,x
                    bra       store@
xon@                cmpa      V.XON,u
                    bne       xoff@
                    clr       TxHold,u
                    rts
xoff@               cmpa      V.XOFF,u
                    bne       store@
                    sta       TxHold,u
                    rts
store@              ldb       RxCnt,u
                    cmpb      #RxSize
                    blo       room@
                    lda       #%00000100 ; buffer overflow
                    ora       V.ERR,u
                    sta       V.ERR,u
                    rts
room@               inc       RxCnt,u
                    ldb       RxPut,u
                    leax      RxBuf,u
                    abx
                    sta       ,x
                    incb
                    andb      #RxSize-1
                    stb       RxPut,u
                    ldb       RxCnt,u   ; nearly full?
                    cmpb      #RxHigh
                    blo       notify@
                    ldb       V.XOFF,u
                    beq       notify@
                    lda       RxHold,u
                    bne       notify@
                    ldx       V.PORT,u  ; yes, ask the sender to stop
                    lda       U.SR,x
                    bita      #SR.TxRdy
                    beq       notify@
                    stb       U.Data,x
                    stb       RxHold,u
notify@             lda       SigPID,u  ; ss.SSig pending?
                    beq       ex@
                    ldb       SigCode,u
                    clr       SigPID,u
                    os9       F$Send
ex@                 rts

                    emod
eom                 equ       *
                    end
