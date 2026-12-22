"""Read the packaged Finder layout without mounting the disk image."""

import plistlib
import struct
import subprocess
import sys
import tempfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "Scripts"))
from installer import app_finder_info

with tempfile.TemporaryDirectory() as folder:
    raw = Path(folder) / "installer.cdr"
    subprocess.run(["hdiutil", "convert", "-quiet", sys.argv[1], "-format", "UDTO", "-o", raw], check=True)
    image = raw.read_bytes()

app = Path(sys.argv[2]) if len(sys.argv) > 2 else Path("build/universal/AI Usage.app")
for offset, symlink in app_finder_info(image, app):
    expected = b"slnkrhap" + bytes(24) if symlink else bytes(32)
    if image[offset:offset + 32] != expected:
        raise ValueError("Unexpected com.apple.FinderInfo in the packaged app")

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
assert all(icons["backgroundColor" + channel] == 1.0 for channel in ("Red", "Green", "Blue"))
assert alias[42:44] == b"H+" and b"/.background.tiff" in alias
assert b"/Volumes/AI Usage Installer" in alias
filename = ".background.tiff".encode("utf-16be")
record = image.index(filename + b"\x00\x02") + len(filename)
assert alias[114:118] == image[record + 8:record + 12]
file_date = image[record + 12:record + 16]
assert struct.pack(">HHH", 17, 8, 0) + file_date + bytes(2) in alias
for item, x in [("AI Usage.app", 205), ("Applications", 455)]:
    assert struct.unpack_from(">II", entries[item, b"Iloc"]) == (x, 230)
print("Validated app Finder metadata, installer window, background alias and icon positions")
