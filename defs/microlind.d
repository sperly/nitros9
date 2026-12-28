                    ifne      MICROLIND.D-1
MICROLIND.D         set       1

********************************************************************
* microlind.d - NitrOS-9 System Definitions for the microlind
*
* The microlind is a 6309 single board computer.  Hardware reference:
*     https://github.com/MicroLind-Developers/microlind-hw
*
* Memory map as set up by the boot ROM for NitrOS-9 Level 1:
*
*     $0000----> ==================================
*               |      NitrOS-9 Globals/Stack      |
*     $0500---->|==================================|
*               |   RAM available for allocation   |
*               |       by NitrOS-9 and Apps       |
*     $E000---->|==================================|
*               |  ROM: Krn, KrnP2, Init, Boot     |
*     $F400---->|==================================|
*               |    Memory Mapped I/O Region      |
*     $F800---->|==================================|
*               |  ROM: start-up, font, vectors    |
*               |==================================|
*
* Edt/Rev  YYYY/MM/DD  Modified by
* Comment
* ------------------------------------------------------------------
*          2026/12/27  microlind port
* Started

                    nam       microlind.d
                    ttl       NitrOS-9 System Definitions for the microlind

**********************************
* Ticks per second
*
                    IFNDEF    TkPerSec
TkPerSec            SET       50
                    ENDC

********************************************************************
* Boot ROM
*
HW.Page             set       $00                 Device descriptor hardware page

Bt.Start            equ       $E000               start of the module area in ROM
Bt.Size             equ       $1400               size of the module area
Bt.Track            equ       0
Bt.Sec              equ       0

ROM.Start           equ       $F800               start-up code
ROM.PutC            equ       ROM.Start+3         print the character in A
ROM.PutS            equ       ROM.Start+6         print the null-terminated string at X
ROM.Font            equ       $F900               8x8 glyphs: $20-$7F, then $A0-$FF
ROM.FontE           equ       ROM.Font+(192*8)    end of the font

********************************************************************
* Memory mapper: four write/read registers, one for each 16K window.
* The last window shows only its lower 8K ($C000-$DFFF).
*
MMUBase             equ       $F400

********************************************************************
* Interrupt priority controller.  Bits 7-4 hold the filter level: only
* requests above it reach the CPU.  Its output drives FIRQ; the VIA
* drives IRQ directly.
*
IRQCtl              equ       $F404
IRQ.All             equ       $00                 let every request through
IRQ.None            equ       $F0                 block every request

********************************************************************
* CompactFlash card in 8-bit mode
*
CFBase              equ       $F418

********************************************************************
* 65C22 VIA; timer 1 provides the system tick
*
VIABase             equ       $F420
VIA.T1CL            equ       VIABase+4           timer 1 counter low (read clears IRQ)
VIA.T1CH            equ       VIABase+5           timer 1 counter high (write starts it)
VIA.T1LL            equ       VIABase+6           timer 1 latch low
VIA.T1LH            equ       VIABase+7           timer 1 latch high
VIA.ACR             equ       VIABase+11          auxiliary control
VIA.IFR             equ       VIABase+13          interrupt flags
VIA.IER             equ       VIABase+14          interrupt enable

VIA.T1              equ       %01000000           timer 1 bit in IFR and IER
VIA.Free            equ       %01000000           ACR: timer 1 runs continuously

* EClkMHz is the CPU's E clock in MHz: a quarter of the crystal, so 2 for
* an 8 MHz crystal and 3 for a 12 MHz one.  The recipe sets it.
                    IFNDEF    EClkMHz
EClkMHz             equ       2
                    ENDC
TickCnt             equ       (EClkMHz*20000)-2   the timer period is the latch plus 2

********************************************************************
* XR88C92 DUART.  Each channel has its own four registers; the rest are
* shared.
*
UARTBase            equ       $F430
UARTA               equ       UARTBase            channel A (USB console)
UARTB               equ       UARTBase+8          channel B (RS-232)

* Channel registers, relative to the channel
U.MR                equ       0                   mode registers MR0, MR1, MR2 in turn
U.SR                equ       1                   status (read)
U.CSR               equ       1                   clock select (write)
U.CR                equ       2                   command (write)
U.Data              equ       3                   receive (read) / transmit (write) FIFO

* Shared registers, relative to the DUART
U.ACR               equ       4                   auxiliary control (write)
U.ISR               equ       5                   interrupt status (read)
U.IMR               equ       5                   interrupt mask (write)
U.OPCR              equ       13                  output port configuration (write)
U.SOPR              equ       14                  set output port bits (write)
U.SPCR              equ       15                  stop counter/timer (read)

* Status register bits
SR.RxRdy            equ       %00000001           receive data available
SR.TxRdy            equ       %00000100           room in the transmit FIFO
SR.TxEmt            equ       %00001000           transmitter has sent everything
SR.Ovr              equ       %00010000           receive overrun
SR.Par              equ       %00100000           parity error
SR.Frm              equ       %01000000           framing error
SR.Brk              equ       %10000000           break received

* Interrupt status/mask bits
ISR.RxA             equ       %00000010           channel A receive data available
ISR.RxB             equ       %00100000           channel B receive data available

* Commands
CR.RxOn             equ       %00000001
CR.RxOff            equ       %00000010
CR.TxOn             equ       %00000100
CR.TxOff            equ       %00001000
CR.RstRx            equ       $20                 reset the receiver
CR.RstTx            equ       $30                 reset the transmitter
CR.RstEr            equ       $40                 clear the error status
CR.BrkOn            equ       $60                 start sending a break
CR.BrkOf            equ       $70                 stop sending a break
CR.MR0              equ       $B0                 next mode access goes to MR0

* MR0 bit 2 selects the chip's second extended baud rate table, which has
* every rate from 4800 to 115200.  Channel A's bit governs both channels.
MR0.Tbl             equ       %00000100
MR1.RTS             equ       %10000000           receiver drives RTS
MR2.CTS             equ       %00010000           transmitter obeys CTS
CSR.115             equ       $66                 115200 in that table

********************************************************************
* VDC 8563/8568 80-column video
*
VDCBase             equ       $F440

                    endc
