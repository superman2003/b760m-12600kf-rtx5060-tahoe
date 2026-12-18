#!/usr/bin/env python3
"""Build a self-contained launcher archive. No private EFI or user data is read."""
import argparse
import hashlib
import json
import os
import stat
import subprocess
import tempfile
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
RELEASE = "B760M-Tahoe-Kit-1.1.0"
WIRELESS = "AX201-25G429-PR176-source-and-kexts.zip"
TARGETS = {"windows": "tahoe-kit.exe", "darwin": "tahoe-kit-mac", "linux": "tahoe-kit-linux"}


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def build(destination, wifi):
    pins = json.loads((ROOT / "assets/sources.json").read_text("utf-8"))
    wifi_hash = next(p["sha256"] for p in pins if p["name"] == WIRELESS)
    if digest(wifi) != wifi_hash:
        raise ValueError("Wrong wireless bundle. Use the pinned release archive.")
    destination.mkdir(parents=True, exist_ok=True)
    archive = destination / (RELEASE + ".zip")
    if archive.exists():
        raise FileExistsError("Choose an empty destination")
    with tempfile.TemporaryDirectory(prefix="b760-bin-") as td:
        built = Path(td)
        items = {"Cache/" + WIRELESS: wifi}
        for platform, filename in TARGETS.items():
            env = dict(os.environ, CGO_ENABLED="0", GOOS=platform, GOARCH="amd64", GOAMD64="v1")
            exe = built / filename
            subprocess.run(["go", "build", "-buildvcs=false", "-trimpath", "-ldflags=-s -w -buildid=",
                            "-o", str(exe), "."], cwd=ROOT, check=True, env=env)
            items[filename] = exe
        for name in ("README.md", "LICENSE", "THIRD_PARTY.md", "docs/hardware.md",
                     "docs/wireless-source.md", "docs/wifi-recovery.md", "docs/build.md",
                     "docs/guide.md", "docs/english.md",
                     "extras/WiFi.command", "extras/Check-03.command",
                     "assets/files.json", "assets/sources.json"):
            items[name] = ROOT / name
        for folder in ("licenses", "launchers"):
            for p in (ROOT / folder).iterdir():
                if p.is_file() and not p.is_symlink() and not p.name.startswith("."):
                    items[("licenses/" if folder == "licenses" else "") + p.name] = p
        checksums = []
        with zipfile.ZipFile(archive, "x") as z:
            def put(name, data, executable=False):
                info = zipfile.ZipInfo(RELEASE + "/" + name, (2026, 12, 18, 3, 0, 0))
                info.create_system = 3
                info.external_attr = (stat.S_IFREG | (0o755 if executable else 0o644)) << 16
                method = zipfile.ZIP_STORED if name.endswith(".zip") else zipfile.ZIP_DEFLATED
                z.writestr(info, data, compress_type=method, compresslevel=9)
            for name, p in sorted(items.items()):
                data = p.read_bytes()
                if name.endswith(".cmd"):
                    data = data.replace(b"\r\n", b"\n").replace(b"\n", b"\r\n")
                put(name, data, name in TARGETS.values() or name.endswith((".sh", ".command")))
                checksums.append(hashlib.sha256(data).hexdigest() + "  " + name)
            put("FILES.sha256", ("\n".join(checksums) + "\n").encode("utf-8"))
        with zipfile.ZipFile(archive) as z:
            if z.testzip() is not None:
                raise ValueError("Corrupt archive")
        print(digest(archive), archive.name)


if __name__ == "__main__":
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--wireless", required=True, type=Path, help="Exact source-and-kexts asset")
    ap.add_argument("--out", required=True, type=Path)
    args = ap.parse_args()
    build(args.out.resolve(), args.wireless.resolve())
