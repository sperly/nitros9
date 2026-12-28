********************************************************************
* start - Boot ROM start-up code for the microlind
*
* Assembles to the raw 2K at $F800-$FFFF of the boot ROM.  It sets up the
* memory mapper and channel A of the DUART, tests the RAM, and starts the
* kernel, which is in the ROM at $E000.
*
* Edt/Rev  YYYY/MM/DD  Modified by
* Comment
* ------------------------------------------------------------------
*   1      2026/12/27  microlind port
* Created.

                    nam       start
                    ttl       Boot ROM start-up code

                  IFP1
                    use       defsfile
                  ENDC

                    org       ROM.Start

* Fixed entry points; see microlind.d.
                    jmp       >Reset
                    jmp       >PutC
                    jmp       >PutS

Reset               orcc      #IntMasks
                    ldmd      #$03      ; native mode; FIRQ saves all registers
                    clra
                    tfr       a,dp
* Quiet every interrupt source.
                    lda       #IRQ.None
                    sta       >IRQCtl
                    lda       #$7F
                    sta       >VIA.IER
                    clr       >UARTBase+U.IMR
* Map RAM blocks 0-3.  The mapper powers up with random contents, so
* there is no stack before this.
                    ldx       #MMUBase
                    clra
map@                sta       a,x
                    inca
                    cmpa      #4
                    blo       map@
                    lds       #$0500
* Set up channel A as 115200 baud, 8N1.
                    ldx       #UARTBase
                    leay      <UARTTbl,pcr
uart@               lda       ,y+       ; register, or negative to stop
                    bmi       uartok@
                    ldb       ,y+
                    stb       a,x
                    bra       uart@
uartok@             lda       U.SPCR,x  ; stop the counter/timer
                    leax      >Banner,pcr
                    bsr       PutS
* Test the RAM a page at a time, preserving nothing but the stack.
                    ldx       #$0500
ram@                ldd       #$55AA
                    std       ,x
                    cmpd      ,x
                    bne       badram@
                    comd
                    std       ,x
                    cmpd      ,x
                    bne       badram@
                    leax      $0100,x
                    cmpx      #Bt.Start
                    blo       ram@
                    leax      >RAMOK,pcr
                    bsr       PutS
* Enter the kernel through its module header.
                    ldx       #Bt.Start
                    ldd       ,x
                    cmpd      #M$ID12
                    bne       badrom@
                    ldd       M$Exec,x
                    jmp       d,x
badram@             tfr       x,y
                    leax      >BadRAM,pcr
                    bsr       PutS
                    tfr       y,d
                    bsr       PutHex
                    tfr       b,a
                    bsr       PutHex
                    bra       halt@
badrom@             leax      >BadROM,pcr
                    bsr       PutS
halt@               bra       halt@

* DUART set-up: register offset, value
UARTTbl             fcb       U.CR,CR.RstRx
                    fcb       U.CR,CR.RstTx
                    fcb       U.CR,CR.RstEr
                    fcb       U.CR,CR.MR0
                    fcb       U.MR,MR0.Tbl
                    fcb       U.MR,MR1.RTS+$13 8 data bits, no parity
                    fcb       U.MR,MR2.CTS+$07 1 stop bit
                    fcb       U.CSR,CSR.115
                    fcb       U.ACR,0
                    fcb       U.OPCR,0
                    fcb       U.SOPR,%00000011 assert RTS on both channels
                    fcb       U.CR,CR.RxOn+CR.TxOn
                    fcb       $FF

;;; PutC
;;;
;;; Print a character on channel A.
;;;
;;; Entry:   A = Character.
;;;
;;; Preserves: All registers but CC.
PutC                pshs      b
wait@               ldb       >UARTA+U.SR
                    bitb      #SR.TxRdy
                    beq       wait@
                    sta       >UARTA+U.Data
                    puls      b,pc

;;; PutS
;;;
;;; Print a null-terminated string on channel A.
;;;
;;; Entry:   X = Address of the string.
;;;
;;; Preserves: All registers but CC.
PutS                pshs      a,x
loop@               lda       ,x+
                    beq       done@
                    bsr       PutC
                    bra       loop@
done@               puls      a,x,pc

* Print A as two hexadecimal digits.
PutHex              pshs      a
                    lsra
                    lsra
                    lsra
                    lsra
                    bsr       digit@
                    lda       ,s
                    bsr       digit@
                    puls      a,pc
digit@              anda      #$0F
                    adda      #'0
                    cmpa      #'9
                    bls       PutC
                    adda      #7
                    bra       PutC

* Fault detected by the 6309: illegal instruction or division by zero.
* Report the address after the fault and stop.
Trap                leax      >TrapMsg,pcr
                    bsr       PutS
                    lda       12,s      ; pc in a native mode frame
                    bsr       PutHex
                    lda       13,s
                    bsr       PutHex
stop@               bra       stop@

* The font must match ROM.Font in microlind.d.
                    fill      $FF,ROM.Font-*
                    includebin romfont

Banner              fcb       C$CR,C$LF
                    fcc       "microlind NitrOS-9 boot"
                    fcb       C$CR,C$LF,0
RAMOK               fcc       "RAM OK"
                    fcb       C$CR,C$LF,0
BadRAM              fcc       "RAM fault at $"
                    fcb       0
BadROM              fcc       "No kernel in ROM"
                    fcb       0
TrapMsg             fcb       C$CR,C$LF
                    fcc       "6309 trap before $"
                    fcb       0

* Hardware vectors: OS-9 takes them through its table at $0100.
                    fill      $FF,$FFF0-*
                    fdb       Trap      illegal instruction, division by zero
                    fdb       $0100     SWI3
                    fdb       $0103     SWI2
                    fdb       $010F     FIRQ
                    fdb       $010C     IRQ
                    fdb       $0106     SWI
                    fdb       $0109     NMI
                    fdb       Reset

                    end
