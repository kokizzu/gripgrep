#!/usr/bin/env python3
"""Plan and remove one unchanged, private gripgrep run, benchmark, or reviewed selector scratch tree."""

from __future__ import annotations

import argparse
import hashlib
import json
import os
import re
import shutil
import stat
import sys
from pathlib import Path
from typing import Any


SCRATCH_PATH = re.compile(r"^/tmp/gripgrep-(?:run|bench|r-o-selector|pcre2-debug)\.[A-Za-z0-9._-]+$")
PLAN_PATH = re.compile(r"^/tmp/gripgrep-clean-plan\.[A-Za-z0-9._-]+\.json$")
FORMAT_VERSION = 1


class CleanupError(Exception):
    pass


def validate_paths(scratch_text: str, plan_text: str) -> tuple[Path, Path]:
    if not SCRATCH_PATH.fullmatch(scratch_text):
        raise CleanupError(
            f"unexpected scratch path (expected gripgrep-run, gripgrep-bench, gripgrep-r-o-selector, or gripgrep-pcre2-debug): {scratch_text}"
        )
    if not PLAN_PATH.fullmatch(plan_text):
        raise CleanupError(f"unexpected cleanup plan path: {plan_text}")
    scratch = Path(scratch_text)
    plan = Path(plan_text)
    if scratch == plan:
        raise CleanupError("scratch and cleanup plan paths must differ")
    return scratch, plan


def identity(info: os.stat_result) -> dict[str, int]:
    return {
        "device": info.st_dev,
        "inode": info.st_ino,
        "mode": stat.S_IMODE(info.st_mode),
        "uid": info.st_uid,
        "gid": info.st_gid,
    }


def check_owner_and_device(path: Path, info: os.stat_result, root_device: int) -> None:
    if info.st_uid != os.geteuid():
        raise CleanupError(f"refusing entry owned by uid {info.st_uid}: {path}")
    if info.st_dev != root_device:
        raise CleanupError(f"refusing nested filesystem: {path}")


def snapshot_tree(scratch: Path) -> tuple[dict[str, int], list[dict[str, Any]]]:
    try:
        root_info = scratch.lstat()
    except FileNotFoundError as exc:
        raise CleanupError(f"scratch directory is absent: {scratch}") from exc
    if not stat.S_ISDIR(root_info.st_mode):
        raise CleanupError(f"scratch root is not a real directory: {scratch}")
    if root_info.st_uid != os.geteuid():
        raise CleanupError(f"refusing scratch owned by uid {root_info.st_uid}: {scratch}")
    if stat.S_IMODE(root_info.st_mode) & 0o077:
        raise CleanupError(f"refusing scratch accessible by group or others: {scratch}")

    root_id = identity(root_info)
    records: list[dict[str, Any]] = []

    def visit(directory: Path, relative: str) -> None:
        try:
            with os.scandir(directory) as entries:
                children = sorted(entries, key=lambda item: os.fsencode(item.name))
        except OSError as exc:
            raise CleanupError(f"cannot inspect {directory}: {exc}") from exc
        for child in children:
            path = Path(child.path)
            rel = f"{relative}/{child.name}" if relative else child.name
            try:
                info = path.lstat()
            except OSError as exc:
                raise CleanupError(f"cannot inspect {path}: {exc}") from exc
            check_owner_and_device(path, info, root_info.st_dev)
            row: dict[str, Any] = {
                "path": rel,
                **identity(info),
                "size": info.st_size,
                "mtime_ns": info.st_mtime_ns,
            }
            if stat.S_ISDIR(info.st_mode):
                row["kind"] = "directory"
                records.append(row)
                visit(path, rel)
            elif stat.S_ISREG(info.st_mode):
                if info.st_nlink != 1:
                    raise CleanupError(f"refusing hard-linked file: {path}")
                row["kind"] = "file"
                digest = hashlib.sha256()
                flags = os.O_RDONLY | getattr(os, "O_NOFOLLOW", 0)
                try:
                    fd = os.open(path, flags)
                    with os.fdopen(fd, "rb") as source:
                        opened = os.fstat(source.fileno())
                        if (opened.st_dev, opened.st_ino, opened.st_size, opened.st_mtime_ns) != (
                            info.st_dev,
                            info.st_ino,
                            info.st_size,
                            info.st_mtime_ns,
                        ):
                            raise CleanupError(f"file changed while planning cleanup: {path}")
                        for block in iter(lambda: source.read(1024 * 1024), b""):
                            digest.update(block)
                except OSError as exc:
                    raise CleanupError(f"cannot hash {path}: {exc}") from exc
                row["sha256"] = digest.hexdigest()
                records.append(row)
            elif stat.S_ISLNK(info.st_mode):
                row["kind"] = "symlink"
                try:
                    row["target"] = os.readlink(path)
                except OSError as exc:
                    raise CleanupError(f"cannot read symlink {path}: {exc}") from exc
                records.append(row)
            else:
                raise CleanupError(f"refusing special file: {path}")

    visit(scratch, "")
    records.sort(key=lambda row: os.fsencode(row["path"]))
    return root_id, records


def tree_digest(root_id: dict[str, int], records: list[dict[str, Any]]) -> str:
    payload = json.dumps([root_id, records], ensure_ascii=True, sort_keys=True, separators=(",", ":"))
    return hashlib.sha256(payload.encode("ascii")).hexdigest()


def print_preview(scratch: Path, root_id: dict[str, int], records: list[dict[str, Any]]) -> None:
    total_bytes = sum(row["size"] for row in records if row["kind"] == "file")
    print(f"Reviewed private scratch root: {scratch} ({total_bytes} file bytes; {len(records)} entries)")
    print(f"  D {scratch}")
    for row in records:
        path = scratch / row["path"]
        if row["kind"] == "directory":
            print(f"  D {path}")
        elif row["kind"] == "symlink":
            print(f"  L {path} -> {row['target']}")
        else:
            print(f"  F {row['size']} {path}")
    print(f"Root owner uid: {root_id['uid']}; mode: {root_id['mode']:04o}")


def write_plan(plan: Path, scratch: Path, root_id: dict[str, int], records: list[dict[str, Any]]) -> None:
    if os.path.lexists(plan):
        raise CleanupError(f"cleanup plan already exists: {plan}")
    document = {
        "format_version": FORMAT_VERSION,
        "uid": os.geteuid(),
        "scratch": str(scratch),
        "root_identity": root_id,
        "records": records,
        "tree_sha256": tree_digest(root_id, records),
    }
    encoded = (json.dumps(document, ensure_ascii=True, sort_keys=True, indent=2) + "\n").encode("ascii")
    flags = os.O_WRONLY | os.O_CREAT | os.O_EXCL | getattr(os, "O_NOFOLLOW", 0)
    try:
        fd = os.open(plan, flags, 0o600)
        with os.fdopen(fd, "wb") as destination:
            destination.write(encoded)
            destination.flush()
            os.fsync(destination.fileno())
    except OSError as exc:
        raise CleanupError(f"cannot write private cleanup plan {plan}: {exc}") from exc
    print(f"Cleanup plan written with mode 0600: {plan}")


def read_plan(plan: Path) -> dict[str, Any]:
    try:
        info = plan.lstat()
    except FileNotFoundError as exc:
        raise CleanupError(f"cleanup plan is absent: {plan}") from exc
    if not stat.S_ISREG(info.st_mode) or info.st_uid != os.geteuid():
        raise CleanupError(f"refusing non-private cleanup plan: {plan}")
    if stat.S_IMODE(info.st_mode) != 0o600:
        raise CleanupError(f"refusing cleanup plan without mode 0600: {plan}")
    if info.st_size > 16 * 1024 * 1024:
        raise CleanupError(f"refusing unexpectedly large cleanup plan: {plan}")
    try:
        fd = os.open(plan, os.O_RDONLY | getattr(os, "O_NOFOLLOW", 0))
        with os.fdopen(fd, "r", encoding="ascii") as source:
            opened = os.fstat(source.fileno())
            if (opened.st_dev, opened.st_ino, opened.st_size, opened.st_mtime_ns) != (
                info.st_dev,
                info.st_ino,
                info.st_size,
                info.st_mtime_ns,
            ):
                raise CleanupError(f"cleanup plan changed while reading: {plan}")
            document = json.load(source)
    except (OSError, UnicodeError, json.JSONDecodeError) as exc:
        raise CleanupError(f"cannot read cleanup plan {plan}: {exc}") from exc
    if document.get("format_version") != FORMAT_VERSION or document.get("uid") != os.geteuid():
        raise CleanupError(f"cleanup plan has an unsupported format or owner: {plan}")
    records = document.get("records")
    root_id = document.get("root_identity")
    if not isinstance(records, list) or not isinstance(root_id, dict):
        raise CleanupError(f"cleanup plan is malformed: {plan}")
    if document.get("tree_sha256") != tree_digest(root_id, records):
        raise CleanupError(f"cleanup plan integrity check failed: {plan}")
    return document


def matches_reviewed_tree(
    planned_root: dict[str, int], planned_records: list[dict[str, Any]],
    current_root: dict[str, int], current_records: list[dict[str, Any]],
) -> bool:
    root_keys = ("device", "inode", "mode", "uid", "gid")
    if any(planned_root.get(key) != current_root.get(key) for key in root_keys):
        return False
    planned_by_path = {row["path"]: row for row in planned_records}
    for row in current_records:
        previous = planned_by_path.get(row["path"])
        if previous is None:
            return False
        if row["kind"] == "directory":
            keys = ("kind", "device", "inode", "mode", "uid", "gid")
        else:
            keys = tuple(row)
        if any(previous.get(key) != row.get(key) for key in keys):
            return False
    return True


def apply_plan(scratch: Path, plan: Path) -> None:
    document = read_plan(plan)
    if document.get("scratch") != str(scratch):
        raise CleanupError(f"cleanup plan is for a different scratch root: {plan}")
    if not os.path.lexists(scratch):
        print(f"Reviewed scratch root is already absent: {scratch}")
        try:
            plan.unlink()
        except OSError as exc:
            raise CleanupError(f"scratch is absent but cleanup plan remains at {plan}: {exc}") from exc
        print(f"Removed completed cleanup plan: {plan}")
        return

    root_id, records = snapshot_tree(scratch)
    planned_root = document["root_identity"]
    planned_records = document["records"]
    if not matches_reviewed_tree(planned_root, planned_records, root_id, records):
        raise CleanupError(f"scratch changed since the cleanup plan; preserving it: {scratch}")
    print_preview(scratch, root_id, records)
    print(f"Removing unchanged reviewed scratch tree: {scratch}")
    try:
        shutil.rmtree(scratch)
    except OSError as exc:
        raise CleanupError(f"cleanup stopped; plan retained at {plan}: {exc}") from exc
    if os.path.lexists(scratch):
        raise CleanupError(f"scratch root remains after cleanup: {scratch}")
    try:
        plan.unlink()
    except OSError as exc:
        raise CleanupError(f"scratch is absent but cleanup plan remains at {plan}: {exc}") from exc
    if os.path.lexists(plan):
        raise CleanupError(f"cleanup plan remains after removal: {plan}")
    print("Verified scratch root and cleanup plan are absent.")


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("mode", choices=("plan", "apply"))
    parser.add_argument("--scratch", required=True)
    parser.add_argument("--plan", required=True)
    args = parser.parse_args()
    try:
        scratch, plan = validate_paths(args.scratch, args.plan)
        if args.mode == "plan":
            root_id, records = snapshot_tree(scratch)
            print_preview(scratch, root_id, records)
            write_plan(plan, scratch, root_id, records)
            print("Review the exact preview above before apply.")
        else:
            apply_plan(scratch, plan)
        return 0
    except CleanupError as exc:
        print(f"cleanup refused: {exc}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    raise SystemExit(main())
