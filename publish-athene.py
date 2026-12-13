from pathlib import Path
import shutil

build = Path("/data/data/com.termux/files/home/chessbu1ld/build")
site = Path("/data/data/com.termux/files/home/chessdr0id.github.io/docs")
release_dir = site / "downloads/device/athene"
stem = "chessdr0id-1.0-20261213-athene"
files = (
    f"{stem}.zip",
    f"{stem}.zip.sha256",
    f"{stem}-uninstall.zip",
    f"{stem}-uninstall.zip.sha256",
)
for filename in files:
    source = build / filename
    if not source.is_file():
        raise SystemExit(f"missing build artifact: {source}")

release_dir.mkdir(parents=True, exist_ok=True)
for filename in files:
    shutil.copy2(build / filename, release_dir / filename)

metadata = site / "downloads/device/devices_info.xml"
xml = metadata.read_text()
anchor = '''    <description>Snapdragon 617 · 2/3/4 GB RAM · 5.5-inch 1080p display</description>
  </device>
  <device id="bangkk">'''
replacement = '''    <description>Snapdragon 617 · 2/3/4 GB RAM · 5.5-inch 1080p display</description>
    <release version="1.0" date="2026-12-13" build="chess1.0-20261213-NIGHTLY-athene">
      <file name="chessdr0id-1.0-20261213-athene.zip" type="system package" sha256="72ed9e9a549201147dfa8e3520a8542ea1d1df0ad429643e10c3ba314c116263" />
      <file name="chessdr0id-1.0-20261213-athene-uninstall.zip" type="uninstaller" sha256="4ae1759040d37014aebd0d83973bc8b0a9c0be73c3ca2a8754eac3279de14ffc" />
    </release>
  </device>
  <device id="bangkk">'''
if xml.count(anchor) != 1:
    raise SystemExit("could not find the athene metadata insertion point")
metadata.write_text(xml.replace(anchor, replacement, 1))

page = site / "devices/athene.html"
content = page.read_text()
old = "no chessdr0id package has been published for this device yet."
new = "the chessdr0id 1.0 package for athene is available in the downloads section below."
if content.count(old) != 1:
    raise SystemExit("could not find the athene package notice")
page.write_text(content.replace(old, new, 1))
