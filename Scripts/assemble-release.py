"""Combine independently verified platform artifacts without overwriting either manifest."""
import hashlib
from pathlib import Path
import re
import shutil
import sys
import xml.etree.ElementTree as ET


def verify(folder, names):
    pending = set(names)
    for line in (folder / "SHA256SUMS.txt").read_text().splitlines():
        digest, _, name = line.partition("  ")
        if name not in pending or not re.fullmatch("[0-9a-f]{64}", digest):
            raise ValueError(f"Unexpected manifest entry in {folder}: {name}")
        pending.remove(name)
        if sha256(folder / name) != digest:
            raise ValueError(f"Checksum mismatch: {name}")
    if pending:
        raise ValueError(f"Missing checksums: {sorted(pending)}")


def sha256(path):
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def assemble(version, mac, windows, dest):
    if not re.fullmatch(r"[0-9]+\.[0-9]+\.[0-9]+", version):
        raise ValueError("Invalid version")
    base = f"AI-Usage-{version}"
    archive = f"{base}-universal.zip"
    darwin = [archive, f"{base}-universal.dmg"]
    win = [f"{base}-win-{arch}-Setup.exe" for arch in ("x64", "arm64")]
    win += ["AI-Usage-win-x64.zip", "AI-Usage-win-arm64.zip"]
    verify(mac, darwin)
    verify(windows, win)
    enclosure = ET.parse(mac / "appcast.xml").find("channel/item/enclosure")
    url = f"https://github.com/s1mba121/AIUsageMonitor/releases/download/v{version}/{archive}"
    if enclosure is None or enclosure.get("url") != url or int(enclosure.get("length", -1)) != (mac / archive).stat().st_size:
        raise ValueError("Sparkle feed does not match the release")
    dest.mkdir()
    with (dest / "SHA256SUMS.txt").open("w") as manifest:
        for folder, names in [(mac, darwin + ["appcast.xml"]), (windows, win)]:
            for name in names:
                shutil.copyfile(folder / name, dest / name)
                manifest.write(f"{sha256(dest / name)}  {name}\n")


if __name__ == "__main__":
    assemble(sys.argv[1], *map(Path, sys.argv[2:]))
