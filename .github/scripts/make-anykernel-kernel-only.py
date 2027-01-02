#!/usr/bin/env python3
"""Restrict an unpacked AnyKernel3 tree so it only flashes the boot Image."""

from __future__ import annotations

import argparse
import re
import sys
from pathlib import Path


STANDARD_BOOT_BLOCK = """# boot install
split_boot

if [ -f "$SPLITIMG/ramdisk.cpio" ]; then
    unpack_ramdisk
    write_boot
else
    flash_boot
fi
"""

KERNEL_ONLY_BLOCK = """# boot install (kernel-only: flash_boot is the only write path)
split_boot

if [ -f "$SPLITIMG/ramdisk.cpio" ]; then
    unpack_ramdisk
    repack_ramdisk
fi
flash_boot
"""


def fail(message: str) -> "NoReturn":
    print(f"error: {message}", file=sys.stderr)
    raise SystemExit(1)


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("anykernel", type=Path)
    args = parser.parse_args()

    try:
        text = args.anykernel.read_text(encoding="utf-8")
    except OSError as exc:
        fail(str(exc))

    if KERNEL_ONLY_BLOCK in text:
        fail("anykernel.sh is already in kernel-only mode")
    if text.count(STANDARD_BOOT_BLOCK) != 1:
        fail(
            "the expected standard AnyKernel3 boot install block was not found "
            "exactly once; refusing to guess at a different entrypoint"
        )

    rewritten = text.replace(STANDARD_BOOT_BLOCK, KERNEL_ONLY_BLOCK, 1)
    script_lines = [
        line
        for line in rewritten.splitlines()
        if line.strip() and not line.lstrip().startswith("#")
    ]
    for line in script_lines:
        if re.match(r"^\s*(write_boot|flash_generic)\b", line):
            fail(f"a non-boot flash call remains in anykernel.sh: {line.strip()}")

    args.anykernel.write_text(rewritten, encoding="utf-8")
    print("rewrote anykernel.sh boot entrypoint to flash_boot-only")


if __name__ == "__main__":
    main()
