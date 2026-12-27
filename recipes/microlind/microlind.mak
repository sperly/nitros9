# microlind boot ROM and CompactFlash image (Level 1, HD6309)
#
#   make                  8 MHz crystal, console on serial channel A
#   make MHZ=3            12 MHz crystal
#   make CONSOLE=vdc      console on the VDC screen
#
# Run "make clean" before building with other options.  See README.md.

PORT = microlind
MACHINE = microlind
CPU = 6309
LEVEL = 1
.DEFAULT_GOAL := all
include ../rules.mak

# E clock in MHz: a quarter of the crystal
MHZ ?= 2
# Where /Term is: serial or vdc
CONSOLE ?= serial

ifeq ($(filter $(MHZ),2 3),)
  $(error MHZ must be 2 or 3)
endif

AFLAGS += -DH6309=1 -DEClkMHz=$(MHZ) -DTkPerSec=50
AFLAGS += -I. -I$(L1PD) -I$(L1PMD) -I$(L1MD) -I$(L1MD)/kernel

LIB_NAMES = libcoco.a libnet.a libalib.a
LFLAGS += -L$(LIBDIR) -lnet -lcoco -lalib

# Tracks (of 18 sectors) and sectors in the disk image: 32 MB.  The file is
# extended to its full size without storing the empty part.
DISKTRACKS = 7282
DISKSIZE = 131076
DSKIMAGE = NOS9_6309_L1_$(NITROS9VER)_microlind.dsk

# ---- modules --------------------------------------------------------------

ROM_MODULES = krn krnp2 init boot_mlcf

# /T0 and /T1 are serial channels A and B.  /Term is the console, and shares
# its device with /T0 or /V.  The VDC has no keyboard, so it takes input
# from the serial channel that is not the console's, or from channel A if
# it is the console itself.
ifeq ($(CONSOLE),vdc)
TERM = term_vdc.dt
V    = v_t0.dd
else ifeq ($(CONSOLE),serial)
TERM = term_serial.dt
V    = v_t1.dd
else
  $(error CONSOLE must be serial or vdc)
endif

BOOTFILE = ioman sysgo clock clock2_soft \
           rbf rbsuper.dr llide.dr ddi0.dd i0.dd i1.dd \
           scf sc88c92 scvdc $(TERM) t0.dd t1.dd $(V) \
           nil.dr nil.dd pipeman piper pipe shell_21

CMDS = asm attr backup bawk binex build cmp copy cputype \
       date dcheck debug ded deiniz del deldir devs dir dirsort disasm \
       display dmode dsave dump echo edit error exbin format free grep \
       help ident iniz irqs link list load login makdir megaread mdir \
       merge mfree more padrom park printerr procs prompt pwd pxd rename \
       save setime shellplus shell_21 sleep tee tmode touch tsmon \
       unlink verify xmode

HELPFILES = asm.hp attr.hp backup.hp binex.hp build.hp chd.hp chx.hp cmp.hp \
            copy.hp cputype.hp date.hp dcheck.hp debug.hp ded.hp deiniz.hp \
            del.hp deldir.hp devs.hp dir.hp dirsort.hp disasm.hp display.hp \
            dmode.hp dsave.hp dump.hp echo.hp edit.hp error.hp ex.hp \
            exbin.hp format.hp free.hp help.hp ident.hp iniz.hp irqs.hp \
            kill.hp link.hp list.hp load.hp login.hp makdir.hp mdir.hp \
            megaread.hp merge.hp mfree.hp padrom.hp park.hp procs.hp \
            prompt.hp pwd.hp pxd.hp rename.hp save.hp setime.hp setpr.hp \
            shell.hp sleep.hp tee.hp tmode.hp touch.hp tsmon.hp unlink.hp \
            verify.hp xmode.hp
SYSFILES = $(L1D)/sys/errmsg $(L1D)/sys/motd $(L1D)/sys/password helpmsg
vpath %.hp $(L1D)/sys

# ---- targets --------------------------------------------------------------

# The commands link against the libraries, and under make -j nothing else
# orders the two.
all:
	$(MAKE) libs
	$(MAKE) bootrom $(DSKIMAGE)

include ../libs.mak

$(MODDIR)/term_serial.dt: scdesc.asm | $(MODDIR)
	$(AS) $(AFLAGS) $< $(ASOUT)$@ -DDTerm=1
$(MODDIR)/term_vdc.dt: scdesc.asm | $(MODDIR)
	$(AS) $(AFLAGS) $< $(ASOUT)$@ -DDTerm=1 -DVDC=1 -DKbdNum=0
$(MODDIR)/t0.dd: scdesc.asm | $(MODDIR)
	$(AS) $(AFLAGS) $< $(ASOUT)$@ -DTNum=0
$(MODDIR)/t1.dd: scdesc.asm | $(MODDIR)
	$(AS) $(AFLAGS) $< $(ASOUT)$@ -DTNum=1 -DPort=0xF438
$(MODDIR)/v_t0.dd: scdesc.asm | $(MODDIR)
	$(AS) $(AFLAGS) $< $(ASOUT)$@ -DVDC=1 -DKbdNum=0
$(MODDIR)/v_t1.dd: scdesc.asm | $(MODDIR)
	$(AS) $(AFLAGS) $< $(ASOUT)$@ -DVDC=1 -DKbdNum=1

$(MODDIR)/rbsuper.dr: rbsuper.asm | $(MODDIR)
	$(AS) $(AFLAGS) $< $(ASOUT)$@
$(MODDIR)/llide.dr: llide.asm | $(MODDIR)
	$(AS) $(AFLAGS) $< $(ASOUT)$@
$(MODDIR)/ddi0.dd: cfdesc.asm | $(MODDIR)
	$(AS) $(AFLAGS) $< $(ASOUT)$@ -DDD=1
$(MODDIR)/i0.dd: cfdesc.asm | $(MODDIR)
	$(AS) $(AFLAGS) $< $(ASOUT)$@ -DPNum=0
$(MODDIR)/i1.dd: cfdesc.asm | $(MODDIR)
	$(AS) $(AFLAGS) $< $(ASOUT)$@ -DPNum=1

$(MODDIR)/nil.dr: nzdrv.asm | $(MODDIR)
	$(AS) $(AFLAGS) -DNIL=1 $< $(ASOUT)$@
$(MODDIR)/nil.dd: nzdesc.asm | $(MODDIR)
	$(AS) $(AFLAGS) -DNIL=1 $< $(ASOUT)$@

$(MODDIR)/tmode: xmode.asm | $(MODDIR)
	$(AS) $(AFLAGS) $< $(ASOUT)$@ -DTMODE=1
$(MODDIR)/xmode: xmode.asm | $(MODDIR)
	$(AS) $(AFLAGS) $< $(ASOUT)$@ -DXMODE=1
$(MODDIR)/pwd: pd.asm | $(MODDIR)
	$(AS) $(AFLAGS) $< $(ASOUT)$@ -DPWD=1
$(MODDIR)/pxd: pd.asm | $(MODDIR)
	$(AS) $(AFLAGS) $< $(ASOUT)$@ -DPXD=1

# ---- boot ROM -------------------------------------------------------------

# The VDC font: the Latin-1 font's glyphs for $20-$7F, then $A0-$FF.  The
# assembled font has an 11-byte header, and its glyphs 0-31 are $E0-$FF.
romfont: $(L2D)/sys/isolatin1font.asm
	$(ASROM) $< $(ASOUT)$@.raw
	tail -c +268 $@.raw | head -c 768 > $@
	tail -c +1292 $@.raw | head -c 512 >> $@
	tail -c +12 $@.raw | head -c 256 >> $@
	$(RM) $@.raw

start.rom: start.asm romfont microlind.mak
	$(ASROM) $(AFLAGS) $< $(ASOUT)$@

# 8K image for $E000-$FFFF: up to 5120 bytes of modules, 1K that the I/O
# region hides, and the start-up code at $F800.
bootrom: $(addprefix $(MODDIR)/,$(ROM_MODULES)) start.rom
	$(MERGE) $(addprefix $(MODDIR)/,$(ROM_MODULES)) > $@.tmp
	$(PADROM) 5120 $@.tmp
	$(PADROM) 6144 $@.tmp
	$(MERGE) start.rom >> $@.tmp
	@test $$(wc -c < $@.tmp) -eq 8192 || { echo "$@: wrong size"; exit 1; }
	$(MOVE) $@.tmp $@

# ---- CompactFlash image ---------------------------------------------------

bootfile: $(addprefix $(MODDIR)/,$(BOOTFILE))
	$(MERGE) $^ > $@

helpmsg: $(HELPFILES)
	$(MERGE) $^ > $@

$(DSKIMAGE): bootfile helpmsg $(addprefix $(MODDIR)/,sysgo $(CMDS)) $(L1PD)/startup
	$(RM) $@
	$(OS9) format -t$(DISKTRACKS) -ss -dd -q $@ -n"NitrOS-9/6309 Level 1"
	$(OS9GEN) -b=bootfile $@
	$(MAKDIR) $@,CMDS
	$(OS9COPY) $(addprefix $(MODDIR)/,$(CMDS)) $@,CMDS
	$(OS9ATTR_EXEC) $(foreach f,$(CMDS),$@,CMDS/$(f))
	$(OS9RENAME) $@,CMDS/shell_21 shell
	$(MAKDIR) $@,SYS
	$(CPL) $(SYSFILES) $@,SYS
	$(OS9ATTR_TEXT) $(foreach f,$(notdir $(SYSFILES)),$@,SYS/$(f))
	$(CPL) $(L1PD)/startup $@,startup
	$(OS9ATTR_TEXT) $@,startup
	dd if=/dev/null of=$@ bs=256 seek=$(DISKSIZE) 2>/dev/null

clean:
	$(RM) bootrom bootrom.tmp bootfile start.rom romfont romfont.raw
	$(RM) helpmsg buildinfo *.dsk
	$(RM) -r $(OBJDIR) $(LIBDIR) $(MODDIR)

.PHONY: all clean libs
