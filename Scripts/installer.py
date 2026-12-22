"""Write Finder metadata into a fresh, uncompressed hdiutil HFS+ image."""

import plistlib
import struct
import subprocess
import sys
from datetime import datetime
from pathlib import Path

TITLE = "AI Usage Installer"
BACKGROUND = ".background.tiff"
PLACEHOLDER = b"AI Usage Finder layout".ljust(8196, b"\0")


def ints(*values):
    return struct.pack(">" + "I" * len(values), *values)


def unicode_name(name):
    return struct.pack(">H", len(name)) + name.encode("utf-16be")


def background_alias(image):
    # The HFS+ volume header uses local time. File dates in the catalog use UTC.
    header = image.index(b"H+\x00\x04", 1024)
    created = struct.unpack_from(">I", image, header + 16)[0]
    key = ints(2) + unicode_name(BACKGROUND) + b"\0\x02"
    record = image.index(key) + len(key) - 2
    file_id, date = struct.unpack_from(">II", image, record + 8)
    if header % 512 or file_id < 16:
        raise ValueError("Invalid installer volume or background record")

    zone = int(datetime.fromtimestamp(date - 2082844800).astimezone().utcoffset().total_seconds())

    def tag(kind, data):
        return struct.pack(">hH", kind, len(data)) + data + bytes(len(data) % 2)

    # Finder's icvp backgroundImageAlias expects an Alias Manager v2 record.
    alias = bytearray(150)
    struct.pack_into(">HH28pI2sHI64pII", alias, 6, 2, 0, TITLE.encode(), created,
                     b"H+", 5, 2, BACKGROUND.encode(), file_id, date + zone)
    struct.pack_into(">hhI", alias, 130, -1, -1, 0x00000902)
    alias += tag(0, TITLE.encode())
    alias += tag(16, struct.pack(">Q", (created - zone) << 16))
    alias += tag(17, struct.pack(">Q", date << 16))
    alias += tag(1, b"")
    alias += tag(2, (TITLE + ":" + BACKGROUND).encode())
    alias += tag(14, unicode_name(BACKGROUND)) + tag(15, unicode_name(TITLE))
    alias += tag(18, ("/" + BACKGROUND).encode()) + tag(19, ("/Volumes/" + TITLE).encode())
    alias += tag(-1, b"")
    struct.pack_into(">H", alias, 4, len(alias))
    return bytes(alias)


def layout(alias):
    def blob(name, code, data):
        return ints(len(name)) + name.encode("utf-16be") + code + b"blob" + ints(len(data)) + data

    def settings(code, **values):
        return blob(".", code, plistlib.dumps(values, fmt=plistlib.FMT_BINARY))

    records = [
        settings(b"bwsp", WindowBounds="{{240, 160}, {660, 372}}", ShowToolbar=False,
                 ShowSidebar=False, ContainerShowSidebar=False, ShowStatusBar=False,
                 ShowPathbar=False, ShowTabView=False),
        settings(b"icvp", viewOptionsVersion=1, iconSize=128.0, textSize=13.0,
                 arrangeBy="none", labelOnBottom=True, showIconPreview=True,
                 showItemInfo=False, gridSpacing=100.0, gridOffsetX=0.0, gridOffsetY=0.0,
                 backgroundColorRed=1.0, backgroundColorGreen=1.0, backgroundColorBlue=1.0,
                 backgroundType=2, backgroundImageAlias=alias),
        ints(1) + b"\0.vSrnlong" + ints(1),
        ints(1) + b"\0.vstltypeicnv",
        blob("AI Usage.app", b"Iloc", ints(205, 230, 0xffffffff, 0xffff0000)),
        blob("Applications", b"Iloc", ints(455, 230, 0xffffffff, 0xffff0000)),
    ]
    # Single-leaf DS_Store with a 32-byte tree header and 2 KiB blocks.
    count = len(records)
    tree = ints(2, 0, count, 1, 4096)
    leaf = ints(0, count) + b"".join(records)
    allocator = ints(3, 0, 6144 | 11, 64 | 5, 4096 | 11).ljust(1032, b"\0")
    allocator += ints(1) + b"\x04DSDB" + ints(1)
    for power in range(32):
        free = {5: [32, 96]}.get(power, [1 << power] if 7 <= power <= 11 or power >= 13 else [])
        allocator += ints(len(free), *free)
    blocks = b"Bud1" + ints(6144, 2048, 6144, 4107)
    blocks = blocks.ljust(64, b"\0") + tree
    blocks = blocks.ljust(4096, b"\0") + leaf
    if len(blocks) > 6144:
        raise ValueError("Finder layout exceeds one leaf")
    return ints(1) + blocks.ljust(6144, b"\0") + allocator.ljust(2048, b"\0")


def create(volume, output):
    (volume / BACKGROUND).write_bytes(Path("Packaging/Installer.tiff").read_bytes())
    store = volume / ".DS_Store"
    store.write_bytes(PLACEHOLDER)
    subprocess.run(["hdiutil", "makehybrid", "-quiet", "-hfs", "-hfs-volume-name", TITLE,
                    "-hfs-openfolder", volume, "-o", output, volume], check=True)
    image = output.read_bytes()
    # Resolve the background against the final volume without mounting it or running Finder.
    if image.count(PLACEHOLDER) != 1:
        raise ValueError("Missing or fragmented Finder layout")
    data = layout(background_alias(image))
    if len(data) != len(PLACEHOLDER):
        raise ValueError("Unexpected Finder layout size")
    store.write_bytes(data)
    with output.open("r+b") as disk:
        disk.seek(image.index(PLACEHOLDER))
        disk.write(data)


if __name__ == "__main__":
    create(Path(sys.argv[1]), Path(sys.argv[2]))
