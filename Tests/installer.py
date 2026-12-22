"""Read the packaged Finder layout without mounting the disk image."""

import plistlib
import struct
import subprocess
import sys
import tempfile
from pathlib import Path

with tempfile.TemporaryDirectory() as folder:
    raw = Path(folder) / "installer.cdr"
    subprocess.run(["hdiutil", "convert", "-quiet", sys.argv[1], "-format", "UDTO", "-o", raw], check=True)
    image = raw.read_bytes()

assert Path("Packaging/Installer.tiff").read_bytes() in image
assert "Install AI Usage.txt".encode("utf-16be") not in image
base = image.index(b"Bud1")
root = struct.unpack_from(">I", image, base + 4)[0]
leaf = struct.unpack_from(">I", image, base + root + 16)[0] & ~31
offset = base + leaf
child, count = struct.unpack_from(">II", image, offset)
assert child == 0 and count == 6
offset += 8
entries = {}
for _ in range(count):
    size = 2 * struct.unpack_from(">I", image, offset)[0]
    offset += 4
    name = image[offset:offset + size].decode("utf-16be")
    offset += size
    code, kind, value = struct.unpack_from(">4s4sI", image, offset)
    offset += 12
    if kind == b"blob":
        entries[name, code] = image[offset:offset + value]
        offset += value

window = plistlib.loads(entries[".", b"bwsp"])
icons = plistlib.loads(entries[".", b"icvp"])
assert not window["ShowToolbar"] and "{660, 372}" in window["WindowBounds"]
assert icons["iconSize"] == 128 and icons["backgroundType"] == 2
alias = icons["backgroundImageAlias"]
assert b"/Volumes/AI Usage Installer" in alias
filename = ".background.tiff".encode("utf-16be")
record = image.index(filename + b"\x00\x02") + len(filename)
assert alias[114:122] == image[record + 8:record + 16]
for item, x in [("AI Usage.app", 205), ("Applications", 455)]:
    assert struct.unpack_from(">II", entries[item, b"Iloc"]) == (x, 230)
print("Validated installer window, background alias and icon positions")
