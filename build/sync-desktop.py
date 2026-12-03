#!/usr/bin/env python3
"""Check or refresh the Taoci snapshot from the Glaze source checkout."""

import argparse
from pathlib import Path
import shutil
import subprocess
import sys


DESKTOP_PATHS = (
    "Cargo.toml",
    "Cargo.lock",
    "apps",
    "crates",
    "packaging/sway",
    "scripts/build.sh",
    "scripts/vm",
)


def git_paths(directory, *args):
    output = subprocess.check_output(["git", "-C", str(directory), *args, "-z"])
    return {Path(path) for path in output.decode().split("\0") if path}


def main():
    release = Path(__file__).resolve().parents[1]
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", type=Path, default=release.parent / "glaze",
                        help="Glaze source checkout (default: sibling glaze directory)")
    parser.add_argument("--apply", action="store_true", help="Copy the changed tracked sources")
    args = parser.parse_args()
    source = args.source.resolve()
    snapshot = release / "glaze"
    if source == snapshot:
        parser.error("Use a separate Glaze source checkout")

    tracked = git_paths(source, "ls-files")
    roots = tuple(Path(item) for item in DESKTOP_PATHS)
    selected = {path for path in tracked if any(root == path or root in path.parents for root in roots)}
    if not {Path("Cargo.toml"), Path("apps/glaze-shell/Cargo.toml")} <= selected:
        parser.error("The source checkout must contain the tracked Glaze workspace and shell")
    release_tracked = git_paths(release, "ls-files")
    release_edits = git_paths(release, "diff", "--name-only", "HEAD")
    changed = []
    blockers = []
    for path in sorted(selected):
        src, dest = source / path, snapshot / path
        relative_dest = dest.relative_to(release)
        if not src.is_file() or src.is_symlink():
            blockers.append(f"Source is missing or is not a regular file: {path}")
            continue
        if dest.is_file() and not dest.is_symlink() and src.read_bytes() == dest.read_bytes():
            continue
        changed.append(path)
        if (relative_dest in release_edits or dest.is_symlink() or
                (dest.exists() and (not dest.is_file() or relative_dest not in release_tracked))):
            blockers.append(f"Review the independent release edit first: {relative_dest}")

    if blockers:
        print("\n".join(blockers), file=sys.stderr)
        return 1
    if changed and not args.apply:
        print("Release desktop snapshot differs:")
        print("\n".join(f"  glaze/{path}" for path in changed))
        return 1
    for path in changed:
        dest = snapshot / path
        dest.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(source / path, dest)
        print(f"Updated glaze/{path}")
    print("Release desktop sources match the Glaze checkout.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
