********************************************************************
* cfdesc - CompactFlash Device Descriptors for the microlind
*
* Two OS-9 sectors share each 512-byte card sector.
*
* Assembly options:
*
*     DD=1      name the device /DD
*     PNum=n    partition n, which starts n*512 MB into the card; the
*               device is /In without DD
*
* Edt/Rev  YYYY/MM/DD  Modified by
* Comment
* ------------------------------------------------------------------
*   1      2026/12/27  microlind port
* Created.

                    nam       cfdesc
                    ttl       CompactFlash Device Descriptors for the microlind

                  IFP1
                    use       defsfile
                    use       rbsuper.d
                    use       ide.d
                  ENDC

                    ifndef    DD
DD                  set       0
                  ENDC
                    ifndef    PNum
PNum                set       0
                  ENDC

tylg                set       Devic+Objct
atrv                set       ReEnt+rev
rev                 set       $00

                    mod       eom,name,tylg,atrv,mgrnam,drvnam

                    fcb       DIR.+SHARE.+PEXEC.+PREAD.+PWRIT.+EXEC.+UPDAT.
                    fcb       HW.Page   extended controller address
                    fdb       CFBase    physical controller address
                    fcb       initsize-*-1 initialization table size
                    fcb       DT.RBF    device type: RBF
                    fcb       PNum      drive number
                    fcb       0         step rate (not used)
                    fcb       $81       hard disk, 512-byte sectors
                    fcb       0         media density: ATA master
                    fdb       1024      number of cylinders
                    fcb       64        number of sides
                    fcb       $01       verify disk writes:0=on
                    fdb       32        sectors per track
                    fdb       32        sectors per track (track 0)
                    fcb       1         sector interleave factor
                    fcb       $10       minimum size of sector allocation
                    fcb       0         IT.TFM
                    fdb       0         IT.Exten
                    fcb       0         IT.STOff
                    fcb       PNum*$10  partition offset, bits 23-16
                    fcb       0         bits 15-8
                    fcb       0         bits 7-0
initsize            equ       *
                    fdb       lldrv     low-level driver
                    fcb       0         IT.MPI

                  IFNE    DD
name                fcs       /DD/
                  ELSE
name                fcc       /I/
                    fcb       $80+'0+PNum
                  ENDC

mgrnam              fcs       /RBF/
drvnam              fcs       /rbsuper/
lldrv               fcs       /llide/
                    fcb       0

                    emod
eom                 equ       *
                    end
