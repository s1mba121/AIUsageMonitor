from pathlib import Path
from tempfile import TemporaryDirectory
import hashlib
import runpy

assemble = runpy.run_path(str(Path(__file__).resolve().parents[1] / "Scripts/assemble-release.py"))["assemble"]
with TemporaryDirectory() as work:
    mac, windows, dest = [Path(work) / x for x in ("mac", "windows", "dist")]
    version = "1.4.0"
    base = f"AI-Usage-{version}"
    zipname = f"{base}-universal.zip"
    for folder, files in [
        (mac, [zipname, f"{base}-universal.dmg"]),
        (windows, [f"{base}-win-x64-Setup.exe", f"{base}-win-arm64-Setup.exe",
                   "AI-Usage-win-x64.zip", "AI-Usage-win-arm64.zip"]),
    ]:
        folder.mkdir()
        entries = []
        for name in files:
            (folder / name).write_bytes(name.encode())
            entries.append(hashlib.sha256(name.encode()).hexdigest() + "  " + name)
        (folder / "SHA256SUMS.txt").write_bytes("\r\n".join(entries).encode())
    feed = mac / "appcast.xml"
    url = f"https://github.com/s1mba121/AIUsageMonitor/releases/download/v{version}/{zipname}"
    feed.write_text(f'<rss><channel><item><enclosure url="{url}" length="{len(zipname)}"/></item></channel></rss>')
    assemble(version, mac, windows, dest)
    assert len((dest / "SHA256SUMS.txt").read_text().splitlines()) == 7
    for target, bad in [(feed, b"<rss/>"), (mac / zipname, b"wrong"),
                        (windows / "SHA256SUMS.txt", b""), (windows / "AI-Usage-win-arm64.zip", b"wrong")]:
        original = target.read_bytes()
        target.write_bytes(bad)
        try:
            assemble(version, mac, windows, dest.parent / "invalid")
            raise AssertionError(f"Accepted invalid {target.name}")
        except ValueError:
            target.write_bytes(original)
print("Verified combined release, feed, missing and corrupt artifacts")
