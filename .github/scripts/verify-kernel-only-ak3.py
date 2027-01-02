#!/usr/bin/env python3
"""Audit the A17 OP-OPEN AnyKernel3 ZIP for a kernel-only install."""

from __future__ import annotations

import argparse
import hashlib
import re
import sys
import zipfile
from pathlib import Path


DEFAULT_TAG = "OPLUS_ZRAM_OVERLAY_ACTIVE_20270102"
FORBIDDEN_PATH_TOKENS = (
    "vendor_dlkm",
    "vendor_boot",
    "system_dlkm",
    "dtbo",
    "e2fs",
    "oplus-vendor-dlkm",
    "oplus_bsp_hybridswap_zram.ko",
)
FORBIDDEN_ENTRYPOINT_PATTERN = re.compile(
    r"prepare_oplus_vendor_dlkm|oplus-vendor-dlkm|vendor_dlkm|"
    r"e2fsck|\bdebugfs\b|\blptools\b|\bhttools\b|vendor_file",
    re.IGNORECASE,
)


def fail(message: str) -> "NoReturn":
    print(f"error: {message}", file=sys.stderr)
    raise SystemExit(1)


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("zip", type=Path)
    parser.add_argument("--image", type=Path)
    parser.add_argument("--module", type=Path)
    parser.add_argument("--tag", default=DEFAULT_TAG)
    args = parser.parse_args()

    with zipfile.ZipFile(args.zip) as archive:
        bad = archive.testzip()
        if bad is not None:
            fail(f"corrupt ZIP entry: {bad}")
        names = archive.namelist()
        name_set = set(names)

        for name in names:
            lower = name.lower()
            if lower.startswith("__macosx/") or Path(name).name.startswith("._"):
                fail(f"macOS AppleDouble metadata entry present: {name}")
            if lower.endswith(".img") and Path(name).name != "Image":
                fail(f"non-kernel image entry present: {name}")
            for token in FORBIDDEN_PATH_TOKENS:
                if token in lower:
                    fail(f"forbidden vendor/installer path in ZIP: {name}")
            if lower.endswith(".ko"):
                fail(f"standalone kernel module present in ZIP: {name}")

        for required in ("Image", "anykernel.sh", "tools/ak3-core.sh"):
            if required not in name_set:
                fail(f"required AnyKernel3 entry missing: {required}")

        anykernel = archive.read("anykernel.sh").decode("utf-8", errors="replace")
        if not re.search(r"^do\.modules=0\s*$", anykernel, re.MULTILINE):
            fail("anykernel.sh does not disable module installation (do.modules=0)")
        entrypoint_match = FORBIDDEN_ENTRYPOINT_PATTERN.search(anykernel)
        if entrypoint_match:
            fail(
                "anykernel.sh still contains vendor_dlkm installer logic: "
                f"{entrypoint_match.group(0)!r}"
            )
        for line in anykernel.splitlines():
            if line.strip() and not line.lstrip().startswith("#"):
                if re.match(r"^\s*(write_boot|flash_generic)\b", line):
                    fail(
                        "anykernel.sh can still flash partitions other than boot: "
                        f"{line.strip()}"
                    )
        if not re.search(r"^\s*flash_boot\s*$", anykernel, re.MULTILINE):
            fail("anykernel.sh does not use the boot-only flash_boot path")

        unexpected_scripts = [
            name
            for name in names
            if lower_ends_with(name, (".sh",))
            and name not in ("anykernel.sh", "tools/ak3-core.sh")
        ]
        if unexpected_scripts:
            fail(f"unexpected installer script(s) present: {unexpected_scripts!r}")

        image = archive.read("Image")
        if args.image is not None:
            expected_image = args.image.read_bytes()
            if hashlib.sha256(image).hexdigest() != hashlib.sha256(
                expected_image
            ).hexdigest():
                fail("Image inside ZIP differs from the verified build Image")

        if args.module is not None:
            module = args.module.read_bytes()
            if module not in image:
                fail("packaged Image does not contain the rebuilt vendor module")
            if args.tag.encode("ascii") not in image:
                fail("packaged Image does not contain the overlay linkage tag")

    print(f"ZIP: {args.zip}")
    print(f"ZIP sha256: {hashlib.sha256(args.zip.read_bytes()).hexdigest()}")
    print(f"entries: {len(names)}")
    print("kernel-only Installer audit: PASS")


def lower_ends_with(name: str, suffixes: tuple[str, ...]) -> bool:
    lower = name.lower()
    return any(lower.endswith(suffix) for suffix in suffixes)


if __name__ == "__main__":
    main()
