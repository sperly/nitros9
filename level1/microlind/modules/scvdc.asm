********************************************************************
* scvdc - VDC 8563/8568 80x25 Text Console Driver
*
* The board has no keyboard of its own yet, so input comes from another
* SCF device.  The device descriptor names that device after its
* initialization table (see scdesc.asm); this driver attaches it when input
* is first asked for, and passes reads and input status calls on to it.
*
* VDC memory:
*
*     $0000   characters, 50 lines of 80
*     $1000   attributes, in the same arrangement
*     $2000   font, 256 glyphs of 16 bytes
*
* The screen is a 25-line window on the 50 lines.  Scrolling moves the
* window down a line, which takes no copying.  Whatever is written to line
* 26 or below also goes 26 lines higher up, so by the time the window has
* no more room the top of memory holds the same picture, and the window
* moves back there.
*
* Control codes:
*
*     $01        home                   $0A        line feed
*     $02 x y    move to (x-$20,y-$20)  $0B        erase to end of screen
*     $03        erase line             $0C        clear screen
*     $04        erase to end of line   $0D        carriage return
*     $05 $20    cursor off             $1B $32 n  foreground color
*     $05 $21    cursor on              $1F $20    reverse on    $21  off
*     $06        right                  $1F $22    underline on  $23  off
*     $07        bell (ignored)         $1F $24    blink on      $25  off
*     $08        left                   $1F $30    insert line
*     $09        up                     $1F $31    delete line
*
* Edt/Rev  YYYY/MM/DD  Modified by
* Comment
* ------------------------------------------------------------------
*   1      2026/12/27  microlind port
* Created.

                    nam       scvdc
                    ttl       VDC 80x25 Text Console Driver

                  IFP1
                    use       defsfile
                  ENDC

tylg                set       Drivr+Objct
atrv                set       ReEnt+rev
rev                 set       $00
edition             set       1

Cols                equ       80
Rows                equ       25
Mirror              equ       26        lines from here on have a copy this much higher
Text                equ       $0000     VDC memory layout
Attrs               equ       $1000
Font                equ       $2000

* VDC registers
R.CurMd             equ       10        cursor mode and first scan line
R.Start             equ       12        display start
R.Cur               equ       14        cursor position
R.Upd               equ       18        memory address for R.Data
R.Attr              equ       20        attribute start
R.RowIn             equ       27        row address increment
R.Count             equ       30        block length; writing it starts the block
R.Data              equ       31        memory data

CurOn               equ       $60       blinking cursor
CurOff              equ       $20       no cursor

* Attribute bits
At.Rev              equ       %01000000
At.Und              equ       %00100000
At.Blk              equ       %00010000
White               equ       $0F

* Device static storage
                    org       V.SCF
Top                 rmb       1         memory line at the top of the screen
Row                 rmb       1         cursor position on the screen
Col                 rmb       1
Attr                rmb       1         attribute for new characters
Handler             rmb       2         where the next character goes, 0 = Normal
Param               rmb       1         first parameter of a two-parameter code
Kbd                 rmb       2         device table entry of the input device
LineBuf             rmb       Cols      line being moved
size                equ       .

                    mod       eom,name,tylg,atrv,start,size

                    fcb       UPDAT.    access mode(s)

name                fcs       /scvdc/
                    fcb       edition

start               lbra      Init
                    lbra      Read
                    lbra      Write
                    lbra      GetStat
                    lbra      SetStat
                    lbra      Term

* Register set-up for 80x25 PAL text: register, value
VDCTbl              fcb       0,$7F,1,Cols,2,$66,3,$49
                    fcb       4,$26,5,$00,6,Rows,7,$20
                    fcb       8,$00,9,$07,R.CurMd,CurOn,11,$07
                    fcb       R.Start,0,R.Start+1,0
                    fcb       R.Attr,Attrs/256,R.Attr+1,0
                    fcb       23,$08,24,$20,25,$47,26,$F0
                    fcb       R.RowIn,0,28,Font/256,29,$07
                    fcb       34,$7D,35,$64,36,$05,22,$78
                    fcb       $FF

* Attribute color bits (red, green, blue, intensity) for colors 0-7
ColorTbl            fcb       $0F,$03,$00,$05 white, blue, black, green
                    fcb       $09,$0D,$0B,$07 red, yellow, magenta, cyan

;;; Init
;;;
;;; Check that there is a VDC, set it up, load the font from the boot ROM
;;; and clear the screen.
;;;
;;; Entry:   Y = Address of the device descriptor.
;;;          U = Address of the device memory area.
;;;
;;; Exit:   CC = Carry clear on success.
;;;
;;; Error:   B = E$NotRdy.
;;;         CC = Carry set if there is no VDC.
Init                ldx       V.PORT,u
                    ldd       #R.RowIn*256+$55 ; does a register hold two patterns?
                    bsr       Probe
                    bne       absent@
                    ldd       #R.RowIn*256+$AA
                    bsr       Probe
                    bne       absent@
                    leay      <VDCTbl,pcr
reg@                ldd       ,y++
                    cmpa      #$FF
                    beq       font@
                    lbsr      WrReg
                    bra       reg@
font@               lbsr      LoadFont
                    lda       #White
                    sta       Attr,u
                    lbsr      Clear
                    lbsr      ShowCur
                    clrb
                    rts
absent@             comb
                    ldb       #E$NotRdy
                    rts

* Write B to register A and compare it with what comes back.
Probe               lbsr      WrReg
                    pshs      b
                    sta       ,x
                    lbsr      Wait
                    ldb       1,x
                    cmpb      ,s+
                    rts

;;; Term
;;;
;;; Release the input device.
;;;
;;; Entry:   U = Address of the device memory area.
Term                ldx       Kbd,u
                    beq       done@
                    clra
                    clrb
                    std       Kbd,u
                    tfr       x,u
                    os9       I$Detach
done@               clrb
                    rts

;;; Read
;;;
;;; Return the next character from the input device.
;;;
;;; Entry:   Y = Address of the path descriptor.
;;;          U = Address of the device memory area.
;;;
;;; Exit:    A = Character.
;;;         CC = Carry clear on success.
;;;
;;; Error:   B = Error code.
;;;         CC = Carry set on error.
Read                bsr       GetKbd
                    bcs       ex@
                    lda       V.BUSY,u  ; the input driver sleeps for this process
                    ldu       V$STAT,x
                    sta       V.BUSY,u
                    pshs      u
                    ldb       #D$READ
                    bsr       CallKbd
                    puls      u
                    pshs      cc
                    clr       V.BUSY,u
                    puls      cc
ex@                 rts

* Attach the input device unless that is done, and hand it this device's
* signal and pause characters.  Returns its device table entry in X, or the
* carry set and an error code in B.
GetKbd              ldx       Kbd,u
                    bne       have@
                    pshs      u,y
                    ldx       PD.DEV,y
                    ldx       V$DESC,x
                    ldd       IT.XTYP+1,x ; offset of the input device's name
                    leax      d,x
                    lda       #READ.
                    os9       I$Attach
                    tfr       u,x
                    puls      u,y
                    bcs       ex@
                    stx       Kbd,u
have@               pshs      y
                    ldy       V$STAT,x
                    lda       V.LPRC,u
                    sta       V.LPRC,y
                    ldd       V.INTR,u  ; and V.QUIT
                    std       V.INTR,y
                    lda       V.PCHR,u
                    sta       V.PCHR,y
                    ldd       V.DEV2,u
                    std       V.DEV2,y
                    puls      y
                    clrb
ex@                 rts

* Call the input device's driver.  A = character or function code, B = entry
* offset, X = its device table entry, Y = path descriptor.
CallKbd             ldu       V$STAT,x
                    ldx       V$DRIV,x
                    ldw       M$Exec,x
                    addr      w,x
                    jmp       b,x

;;; GetStat
;;;
;;; Entry:   A = Function code.
;;;          Y = Address of the path descriptor.
;;;          U = Address of the device memory area.
;;;
;;; Error:   B = Error code.
;;;         CC = Carry set on error.
GetStat             cmpa      #SS.EOF
                    beq       StatOK
                    cmpa      #SS.Ready
                    bne       size@
                    ldb       #D$GSTA
Forward             pshs      d
                    bsr       GetKbd
                    bcs       ForwErr
                    puls      d
                    bra       CallKbd
ForwErr             leas      2,s       ; leaves the carry set
                    rts
size@               cmpa      #SS.ScSiz
                    bne       BadCall
                    ldx       PD.RGS,y
                    ldd       #Cols
                    std       R$X,x
                    ldb       #Rows
                    std       R$Y,x
StatOK              clrb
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
SetStat             cmpa      #SS.ComSt
                    beq       StatOK
                    cmpa      #SS.Open
                    beq       StatOK
                    ldb       #D$PSTA
                    cmpa      #SS.SSig
                    beq       Forward
                    cmpa      #SS.Relea
                    beq       relea@
                    cmpa      #SS.Close
                    bne       BadCall
relea@              ldx       Kbd,u     ; nothing to release if not attached
                    beq       StatOK
                    bra       Forward

;;; Write
;;;
;;; Put a character on the screen, or carry out a control code.
;;;
;;; Entry:   A = Character.
;;;          Y = Address of the path descriptor.
;;;          U = Address of the device memory area.
;;;
;;; Exit:   CC = Carry clear.
Write               ldx       Kbd,u     ; the interrupt key goes to the last
                    beq       go@       ; process that used the screen
                    ldx       V$STAT,x
                    ldb       V.LPRC,u
                    stb       V.LPRC,x
go@                 ldx       V.PORT,u  ; x = VDC from here on
                    ldy       Handler,u
                    bne       param@
                    bsr       Normal
show@               lbsr      ShowCur
                    clrb
                    rts
param@              clrw                ; back to normal, unless the handler
                    stw       Handler,u ; asks for another parameter
                    jsr       ,y
                    bra       show@

* Set the handler for the next character.
Next                macro
                    leay      >\1,pcr
                    sty       Handler,u
                    rts
                    endm

Normal              cmpa      #C$SPAC
                    blo       Control
                    ldb       Col,u     ; the last write filled the line?
                    cmpb      #Cols
                    blo       room@
                    pshs      a
                    clr       Col,u
                    lbsr      LineFeed
                    puls      a
room@               pshs      a
                    lbsr      CurAddr   ; w = place, carry set if mirrored
                    pshs      cc
                    bsr       PutCell
                    lda       ,s
                    bita      #Carry
                    beq       done@
                    subw      #Mirror*Cols
                    bsr       PutCell
done@               leas      1,s
                    inc       Col,u
                    puls      a,pc

* Write the character at 3,s and the current attribute to place W.
PutCell             lbsr      SetUpd
                    lda       #R.Data
                    ldb       3,s
                    lbsr      WrReg
                    adde      #Attrs/256
                    lbsr      SetUpd
                    lda       #R.Data
                    ldb       Attr,u
                    lbsr      WrReg
                    sube      #Attrs/256
                    rts

Control             cmpa      #$1B
                    beq       escape@
                    cmpa      #$1F
                    beq       style@
                    cmpa      #C$CR
                    bhi       Ignore
                    leay      <CtlTbl,pcr
                    asla
                    ldd       a,y
                    jmp       d,y
escape@             Next      Escape
style@              Next      Style

CtlTbl              fdb       Ignore-CtlTbl $00
                    fdb       Home-CtlTbl $01
                    fdb       Move-CtlTbl $02
                    fdb       EraLine-CtlTbl $03
                    fdb       EraEOL-CtlTbl $04
                    fdb       Cursor-CtlTbl $05
                    fdb       Right-CtlTbl $06
                    fdb       Ignore-CtlTbl $07
                    fdb       Left-CtlTbl $08
                    fdb       Up-CtlTbl $09
                    fdb       LineFeed-CtlTbl $0A
                    fdb       EraEOS-CtlTbl $0B
                    fdb       Clear-CtlTbl $0C
                    fdb       Return-CtlTbl $0D

Ignore              rts

Home                clr       Row,u
Return              clr       Col,u
                    rts

Right               lda       Col,u
                    cmpa      #Cols-1
                    bhs       Ignore
                    inc       Col,u
                    rts

Left                lda       Col,u
                    beq       wrap@
                    dec       Col,u
                    rts
wrap@               lda       Row,u     ; to the end of the line above
                    beq       Ignore
                    dec       Row,u
                    lda       #Cols-1
                    sta       Col,u
                    rts

Up                  lda       Row,u
                    beq       Ignore
                    dec       Row,u
                    rts

Move                Next      MoveX
MoveX               sta       Param,u
                    Next      MoveY
MoveY               suba      #C$SPAC
                    cmpa      #Rows
                    bhs       Ignore
                    ldb       Param,u
                    subb      #C$SPAC
                    cmpb      #Cols
                    bhs       Ignore
                    std       Row,u     ; and Col
                    rts

Cursor              Next      CursorP
CursorP             ldb       #CurOff
                    cmpa      #$20
                    beq       set@
                    ldb       #CurOn
                    cmpa      #$21
                    bne       Ignore
set@                lda       #R.CurMd
                    lbra      WrReg

Escape              cmpa      #$32
                    beq       color@
                    cmpa      #$33      ; background and border colors apply to
                    beq       skip@     ; the whole screen here, so leave them
                    cmpa      #$34
                    lbne      Ignore
skip@               Next      Ignore
color@              Next      Color
Color               anda      #%00000111
                    leay      >ColorTbl,pcr
                    ldb       Attr,u
                    andb      #%11110000
                    orb       a,y
                    stb       Attr,u
                    rts

Style               cmpa      #$30
                    lbeq      InsLine
                    cmpa      #$31
                    lbeq      DelLine
                    suba      #$20
                    cmpa      #5
                    lbhi      Ignore
                    leay      <StyleTbl,pcr
                    tfr       a,b
                    lsrb
                    ldb       b,y       ; the attribute bit
                    lsra                ; even = on
                    bcs       off@
                    orb       Attr,u
                    stb       Attr,u
                    rts
off@                comb
                    andb      Attr,u
                    stb       Attr,u
                    rts
StyleTbl            fcb       At.Rev,At.Und,At.Blk

* Down a line, scrolling at the bottom of the screen.
LineFeed            lda       Row,u
                    cmpa      #Rows-1
                    bhs       scroll@
                    inc       Row,u
                    rts
scroll@             lda       Top,u
                    inca
                    cmpa      #Mirror
                    blo       top@
                    clra                ; back to the copy
top@                sta       Top,u
                    ldb       #Rows-1   ; blank the new line before it shows
                    clra
                    bsr       Erase
                    lda       Top,u
                    ldb       #Cols
                    mul
                    tfr       d,w
                    lda       #R.Start
                    lbsr      WrPair
                    adde      #Attrs/256
                    lda       #R.Attr
                    lbra      WrPair

EraLine             clr       Col,u
EraEOL              lda       Col,u
                    ldb       Row,u
                    cmpa      #Cols
                    blo       Erase
                    rts

Clear               clra
                    clrb
                    std       Row,u     ; and Col
EraEOS              bsr       EraEOL
                    ldb       Row,u
line@               incb
                    cmpb      #Rows
                    bhs       done@
                    clra
                    bsr       Erase
                    bra       line@
done@               rts

* Blank screen row B from column A to its end.  Preserves D.
Erase               pshs      d
                    bsr       Address
                    pshs      cc
                    lda       #Cols-1   ; cells after the first
                    suba      1,s
                    bsr       Blank
                    puls      cc
                    bcc       done@
                    subw      #Mirror*Cols
                    lda       #Cols-1
                    suba      ,s
                    bsr       Blank
done@               puls      d,pc

* Blank the cell at W and the A cells after it.
Blank               pshs      a
                    bsr       SetUpd
                    ldb       #C$SPAC
                    bsr       fill@
                    adde      #Attrs/256
                    bsr       SetUpd
                    sube      #Attrs/256
                    ldb       Attr,u    ; color only
                    andb      #%00001111
                    bsr       fill@
                    puls      a,pc
fill@               lda       #R.Data
                    bsr       WrReg
                    ldb       2,s       ; the VDC repeats it
                    beq       one@
                    lda       #R.Count
                    bsr       WrReg
one@                rts

* W = memory offset of the cursor, or of row B, column A.  The carry is
* set if the line has a copy, which is Mirror lines higher up.
CurAddr             lda       Col,u
                    ldb       Row,u
Address             pshs      a
                    addb      Top,u
                    pshs      b
                    lda       #Cols
                    mul
                    addb      1,s
                    adca      #0
                    tfr       d,w
                    lda       #Mirror-1 ; carry if Mirror-1 < line
                    cmpa      ,s
                    puls      d,pc

* Put the cursor on the screen at its position.
ShowCur             bsr       CurAddr
                    lda       Col,u
                    cmpa      #Cols     ; waiting to wrap?
                    blo       set@
                    decw
set@                lda       #R.Cur
                    bra       WrPair

* Set the memory address for R.Data to W.
SetUpd              lda       #R.Upd
* Write W to register A and the one after it.
WrPair              tfr       e,b
                    bsr       WrReg
                    inca
                    tfr       f,b

;;; WrReg
;;;
;;; Write a VDC register.
;;;
;;; Entry:   A = Register.
;;;          B = Value.
;;;          X = VDC address.
;;;
;;; Preserves: All registers but CC.
WrReg               sta       ,x
                    bsr       Wait
                    stb       1,x
                    rts

* Wait until the VDC is ready, but not for ever.
Wait                tst       ,x
                    bpl       slow@
                    rts
slow@               pshs      y
                    ldy       #5000
wait@               tst       ,x
                    bmi       ok@
                    leay      -1,y
                    bne       wait@
ok@                 puls      y,pc

InsLine             ldb       #Rows-1
row@                cmpb      Row,u
                    bls       blank@
                    tfr       b,a
                    deca
                    bsr       CopyRow
                    decb
                    bra       row@
blank@              clra
                    lbra      Erase

DelLine             ldb       Row,u
row@                cmpb      #Rows-1
                    bhs       blank@
                    tfr       b,a
                    inca
                    bsr       CopyRow
                    incb
                    bra       row@
blank@              clra
                    lbra      Erase

* Copy screen row A to row B.  Preserves D and X.
CopyRow             pshs      d
                    clr       ,-s       ; characters first, then attributes
plane@              ldb       1,s
                    clra
                    bsr       Address
                    adde      ,s
                    bsr       SetUpd
                    lda       #R.Data
                    sta       ,x
                    leay      LineBuf,u
                    lda       #Cols
read@               bsr       Wait
                    ldb       1,x
                    stb       ,y+
                    deca
                    bne       read@
                    ldb       2,s
                    clra
                    lbsr      Address
                    pshs      cc
                    adde      1,s
                    bsr       PutLine
                    puls      cc
                    bcc       next@
                    subw      #Mirror*Cols
                    bsr       PutLine
next@               lda       #Attrs/256
                    eora      ,s
                    sta       ,s
                    bne       plane@
                    leas      1,s
                    puls      d,pc

* Write LineBuf at W.
PutLine             lbsr      SetUpd
                    lda       #R.Data
                    sta       ,x
                    leay      LineBuf,u
                    lda       #Cols
write@              ldb       ,y+
                    lbsr      Wait
                    stb       1,x
                    deca
                    bne       write@
                    rts

* Load the ROM's font.  It has no glyphs for $00-$1F and $80-$9F.
LoadFont            ldw       #Font
                    lbsr      SetUpd
                    lda       #R.Data
                    sta       ,x
                    ldy       #ROM.Font
                    bsr       half@
half@               ldd       #32*16    ; 32 blank glyphs
                    bsr       zero@
                    lda       #96       ; and 96 real ones
glyph@              pshs      a
                    lda       #8
row@                ldb       ,y+
                    lbsr      Wait
                    stb       1,x
                    deca
                    bne       row@
                    ldd       #8
                    bsr       zero@
                    puls      a
                    deca
                    bne       glyph@
                    rts
zero@               tfr       d,w
                    clrb                ; clr would read the register, which
zloop@              lbsr      Wait      ; also advances the address
                    stb       1,x
                    decw
                    bne       zloop@
                    rts

                    emod
eom                 equ       *
                    end
