# microlind boot ROM and CompactFlash image

NitrOS-9 Level 1 for the [microlind](https://github.com/MicroLind-Developers),
a single board computer with an HD6309. The port needs the 6309; it does not
run on a 6809.

## Build

You need LWTOOLS and ToolShed.

```sh
make -C recipes/microlind
```

| Option | Meaning |
| --- | --- |
| `MHZ=2` | 8 MHz crystal (default) |
| `MHZ=3` | 12 MHz crystal |
| `CONSOLE=serial` | the console, `/Term`, is serial channel A (default) |
| `CONSOLE=vdc` | the console is the VDC screen; type on serial channel A |

Run `make clean` before you build with other options. `MHZ` only sets the
length of the 50 Hz clock tick. The serial speeds come from the DUART's own
3.6864 MHz crystal.

The build makes two files:

- `bootrom`, an 8 KB image for a 28C64 at `$E000`
- `NOS9_6309_L1_*_microlind.dsk`, a 32 MB image for a CompactFlash card

## Install

1. Program the EEPROM, and keep the old one or a copy of it:

   ```sh
   minipro -p AT28C64B -w bootrom
   ```

   Use the name of the part you have.

2. Copy the disk image to the start of the card. **This erases the card**, so
   check the device name first (`lsblk` on Linux):

   ```sh
   sudo dd if=NOS9_6309_L1_DEV_microlind.dsk of=/dev/sdX bs=1M conv=fsync
   ```

3. Connect a terminal to serial channel A: 115200 baud, 8 data bits, no
   parity, 1 stop bit.

4. Reset the board. The ROM always reports on channel A, whichever console
   you chose:

   ```
   microlind NitrOS-9 boot
   RAM OK
   ```

   NitrOS-9's own banner and the `OS9:` prompt follow on the console.

| Message | Look at |
| --- | --- |
| nothing at all | EEPROM contents, serial cable and speed |
| `RAM fault at $xxxx` | RAM, or the memory mapper |
| `No CompactFlash card` | the card is missing or does not answer |
| `CompactFlash read error` | the card, or a card without the disk image |
| `6309 trap before $xxxx` | an illegal instruction was executed there |

If the ROM reports `RAM OK` and nothing follows on a `CONSOLE=vdc` build, the
VDC was probably not found. The serial build starts without it.

## Devices

| Name | Device |
| --- | --- |
| `/Term` | the console |
| `/T0`, `/T1` | serial channels A and B |
| `/V` | the VDC screen, 80x25 |
| `/DD`, `/I0` | the first 512 MB of the card |
| `/I1` | the next 512 MB; format it before use |
| `/Nil`, `/Pipe` | the usual ones |

There is no keyboard driver yet, so the VDC takes its input from a serial
channel: channel A when the VDC is the console, channel B when it is not. With
the default build and a second terminal on channel B, this gives a second
shell on the screen:

```
OS9:shell i=/v&
```

The VDC driver's control codes are listed at the top of
[`scvdc.asm`](../../level1/microlind/modules/scvdc.asm). It shows ISO Latin-1
characters.

Serial channels run at 4800, 9600, 19200, 38400, 57600 or 115200 baud, set
with `xmode` (`xmode /t1 bau=6` is 9600). They use RTS/CTS and XON/XOFF.

## Memory

Level 1 uses the first 56 KB of RAM (`$0000-$DFFF`). The rest of the memory
is not used. The kernel, `Init` and `Boot` run from the ROM at `$E000`, which
has room for 5,120 bytes of modules; the start-up code and the VDC font are at
`$F800`.
