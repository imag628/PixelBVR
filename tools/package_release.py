#!/usr/bin/env python3
"""Build a clean PixelBVR Windows release zip.

Release packages contain only the game executable, player docs, and licenses.
User preferences and generated runtime files are intentionally excluded:
  config/, keybindings.cfg, settings.cfg, config_errors.txt, user:// data, logs
The game creates defaults for config/ and keybindings.cfg on first run.

Usage:
  python tools/package_release.py --version v0.13
  python tools/package_release.py --version v0.13 --output D:\\tmp\\releases
"""
from __future__ import annotations

import argparse
import hashlib
import sys
import zipfile
from pathlib import Path


SCRIPT_DIR = Path(__file__).resolve().parent
PROJECT_ROOT = SCRIPT_DIR.parent
FORBIDDEN_NAMES = {
    "config", "config/", "keybindings.cfg", "settings.cfg", "config_errors.txt",
    "user://", "user_settings.cfg", "keybindings.cfg.bak",
}
FORBIDDEN_SUFFIXES = (".log", ".tmp", ".cfg")


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(1024 * 1024), b""):
            h.update(chunk)
    return h.hexdigest()


def collect_release_files(root: Path, exe: Path) -> list[tuple[Path, str]]:
    if not exe.is_file():
        raise FileNotFoundError(f"missing executable: {exe}")
    required = [
        ("README.txt", root / "README.txt"),
        ("updates.txt", root / "updates.txt"),
        ("LICENSE", root / "LICENSE"),
        ("licenses/Godot-LICENSE.txt", root / "licenses" / "Godot-LICENSE.txt"),
    ]
    for _, path in required:
        if not path.is_file():
            raise FileNotFoundError(f"missing release document: {path}")
    files: list[tuple[Path, str]] = [(exe, "PixelBVR.exe")]
    files.extend((path, arc) for arc, path in required)
    # Include every third-party license text that exists in licenses/.
    licenses_dir = root / "licenses"
    for path in sorted(licenses_dir.rglob("*")):
        if path.is_file():
            arc = path.relative_to(root).as_posix()
            if arc not in {a for _, a in files}:
                files.append((path, arc))
    return files


def validate_entries(entries: list[str]) -> None:
    for name in entries:
        lowered = name.lower()
        parts = lowered.split("/")
        base = parts[-1]
        if parts[0] == "config" or base in {"keybindings.cfg", "settings.cfg", "config_errors.txt"}:
            raise ValueError(f"forbidden user preference/config entry in release: {name}")
        if base == "user" or base.endswith(FORBIDDEN_SUFFIXES):
            raise ValueError(f"forbidden generated/config entry in release: {name}")


def package(version: str, exe: Path, output_dir: Path, force: bool) -> Path:
    version = version.strip()
    if not version or "/" in version or "\\" in version:
        raise ValueError("invalid version")
    output_dir.mkdir(parents=True, exist_ok=True)
    folder_name = f"PixelBVR_{version}_windows_x64"
    out_zip = output_dir / f"{folder_name}.zip"
    if out_zip.exists() and not force:
        raise FileExistsError(f"release zip already exists (use --force to replace): {out_zip}")
    files = collect_release_files(PROJECT_ROOT, exe)
    arcnames = [f"{folder_name}/{arc}" for _, arc in files]
    validate_entries(arcnames)
    tmp_zip = out_zip.with_suffix(".zip.tmp")
    with zipfile.ZipFile(tmp_zip, "w", compression=zipfile.ZIP_DEFLATED, compresslevel=9) as zf:
        for (path, arc), arcname in zip(files, arcnames):
            zf.write(path, arcname)
    tmp_zip.replace(out_zip)
    # Update/add this version's line in SHA256SUMS.txt without dropping other entries.
    sums_path = output_dir / "SHA256SUMS.txt"
    digest = sha256_file(out_zip)
    line = f"{digest}  {out_zip.name}"
    lines = sums_path.read_text(encoding="utf-8").splitlines() if sums_path.is_file() else []
    lines = [ln for ln in lines if not ln.endswith("  " + out_zip.name)]
    lines.insert(0, line)
    sums_path.write_text("\n".join(lines) + "\n", encoding="utf-8", newline="\n")
    return out_zip


def main() -> int:
    parser = argparse.ArgumentParser(description="Build a clean PixelBVR release zip (no user settings/configs)")
    parser.add_argument("--version", required=True, help="version used in zip/folder name, e.g. v0.13")
    parser.add_argument("--exe", type=Path, default=PROJECT_ROOT / "builds" / "windows" / "PixelBVR.exe")
    parser.add_argument("--output", type=Path, default=PROJECT_ROOT / "release")
    parser.add_argument("--force", action="store_true", help="replace an existing same-version zip")
    args = parser.parse_args()
    try:
        out = package(args.version, args.exe.resolve(), args.output.resolve(), args.force)
    except Exception as exc:
        print(f"[release] FAILED: {exc}", file=sys.stderr)
        return 1
    print(f"[release] built: {out}")
    print(f"[release] sha256: {sha256_file(out)}")
    with zipfile.ZipFile(out) as zf:
        print("[release] entries:")
        for name in zf.namelist():
            print("  " + name)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
