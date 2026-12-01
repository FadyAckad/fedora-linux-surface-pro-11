#!/usr/bin/python3
"""Copy one board's data out of ath12k's board-2.bin.

The WCN7850's driver looks its board up by name in board-2.bin and, when the file has no entry of that name, loads
board.bin, which holds the data of one board. Fedora's board-2.bin has no entry for the Surface Pro 11, so the
support RPM's build copies the closest entry out as board.bin (docs/hardware.md, Wi-Fi).

Usage: wifi-board-entry.py BOARD-2.BIN[.xz] NAME OUTPUT
The file: the string "QCA-ATH12K-BOARD" with its NUL, padded to four bytes, then records of a little-endian id and
length and the body, each padded to four bytes. A record of id 0 is a board: inside it, records of id 0 are its
names and the record of id 1 is the data of the names before it (drivers/net/wireless/ath/ath12k/hw.h).
"""
import lzma
import struct
import sys

MAGIC = b'QCA-ATH12K-BOARD\0'


def records(buf, pos=0):
    while pos + 8 <= len(buf):
        ident, size = struct.unpack_from('<II', buf, pos)
        yield ident, buf[pos + 8:pos + 8 + size]
        pos += 8 + (size + 3 & ~3)


source, wanted, output = sys.argv[1:]
image = open(source, 'rb').read()
if source.endswith('.xz'):
    image = lzma.decompress(image)
if not image.startswith(MAGIC):
    sys.exit(f'{source}: not an ath12k board file')
seen = 0
for ident, board in records(image, len(MAGIC) + 3 & ~3):
    if ident != 0:
        continue
    names = []
    for kind, body in records(board):
        if kind == 0:
            names.append(body.decode())
        elif kind == 1:
            seen += len(names)
            if wanted in names:
                open(output, 'wb').write(body)
                print(f'{output}: {len(body)} bytes, the entry {wanted}')
                sys.exit(0)
            names = []
sys.exit(f'{source}: no entry {wanted} among its {seen} names')
