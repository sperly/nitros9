********************************************************************
* scdesc - Terminal Device Descriptors for the microlind
*
* Assembly options:
*
*     VDC=1     describe the VDC screen instead of a serial channel
*     Port=n    device address (default: serial channel A, or the VDC)
*     DTerm=1   name the device /Term
*     TNum=n    name a serial channel /Tn; the VDC is /V without DTerm
*     KbdNum=n  the VDC takes its input from serial channel /Tn
*
* Edt/Rev  YYYY/MM/DD  Modified by
* Comment
* ------------------------------------------------------------------
*   1      2026/12/27  microlind port
* Created.

                    nam       scdesc
                    ttl       Terminal Device Descriptors for the microlind

                  IFP1
                    use       defsfile
                  ENDC

                    ifndef    VDC
VDC                 set       0
                  ENDC
                    ifndef    DTerm
DTerm               set       0
                  ENDC
                    ifndef    TNum
TNum                set       0
                  ENDC
                    ifndef    KbdNum
KbdNum              set       0
                  ENDC
                    ifndef    Port
                  IFNE    VDC
Port                set       VDCBase
                  ELSE
Port                set       UARTA
                  ENDC
                  ENDC

tylg                set       Devic+Objct
atrv                set       ReEnt+rev
rev                 set       $00

                    mod       eom,name,tylg,atrv,mgrnam,drvnam

                    fcb       UPDAT.    mode byte
                    fcb       HW.Page   extended controller address
                    fdb       Port      physical controller address
                    fcb       initsize-*-1 initialization table size
                    fcb       DT.SCF    device type:0=scf,1=rbf,2=pipe,3=scf
                    fcb       0         case:0=up&lower,1=upper only
                    fcb       1         backspace:0=bsp,1=bsp then sp & bsp
                    fcb       0         delete:0=bsp over line,1=return
                    fcb       1         echo:0=no echo
                    fcb       1         auto line feed:0=off
                    fcb       0         end of line null count
                    fcb       0         pause:0=no end of page pause
                    fcb       25        lines per page
                    fcb       C$BSP     backspace character
                    fcb       C$DEL     delete line character
                    fcb       C$CR      end of record character
                    fcb       C$EOF     end of file character
                    fcb       C$RPRT    reprint line character
                    fcb       C$RPET    duplicate last line character
                    fcb       C$PAUS    pause character
                    fcb       C$INTR    interrupt character
                    fcb       C$QUIT    quit character
                    fcb       C$BSP     backspace echo character
                    fcb       C$BELL    line overflow character (bell)
                    fcb       PARNONE   parity
                    fcb       STOP1+WORD8+B115200 stop bits/word size/baud rate
                    fdb       name      copy of descriptor name address
                    fcb       C$XON     xon char
                    fcb       C$XOFF    xoff char
                    fcb       80        number of columns for display
                    fcb       25        number of rows for display
                    fcb       0         0 = not extended type
initsize            equ       *

                  IFNE    VDC
                    fdb       KbdName   the device that input comes from
KbdName             fcc       /T/
                    fcb       $80+'0+KbdNum
                  ENDC

                  IFNE    DTerm
name                fcs       /Term/
                  ELSE
                  IFNE    VDC
name                fcs       /V/
                  ELSE
name                fcc       /T/
                    fcb       $80+'0+TNum
                  ENDC
                  ENDC

mgrnam              fcs       /SCF/
                  IFNE    VDC
drvnam              fcs       /scvdc/
                  ELSE
drvnam              fcs       /sc88c92/
                  ENDC

                    emod
eom                 equ       *
                    end
