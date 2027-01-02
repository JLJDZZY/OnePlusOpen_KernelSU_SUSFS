#!/usr/bin/env python3
"""Verify that the final Image links the rebuilt vendor module bytes."""

from __future__ import annotations

import argparse
import hashlib
import sys
from pathlib import Path


DEFAULT_TAG = "OPLUS_ZRAM_OVERLAY_ACTIVE_20270102"


def fail(message: str) -> "NoReturn":
    print(f"error: {message}", file=sys.stderr)
    raise SystemExit(1)


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--image", required=True, type=Path)
    parser.add_argument("--module", required=True, type=Path)
    parser.add_argument("--tag", default=DEFAULT_TAG)
    args = parser.parse_args()

    try:
        image = args.image.read_bytes()
        module = args.module.read_bytes()
    except OSError as exc:
        fail(str(exc))

    if not module:
        fail("module is empty")
    if not image:
        fail("Image is empty")

    offset = image.find(module)
    if offset < 0:
        fail(
            "complete rebuilt module byte sequence is not present in the final Image"
        )

    tag = args.tag.encode("ascii")
    tag_count = image.count(tag)
    if tag_count == 0:
        fail(f"overlay linkage tag {args.tag!r} is not present in the final Image")

    image_sha = hashlib.sha256(image).hexdigest()
    module_sha = hashlib.sha256(module).hexdigest()
    print(f"Image: {args.image}")
    print(f"Image bytes: {len(image)}")
    print(f"Image sha256: {image_sha}")
    print(f"module bytes: {len(module)}")
    print(f"module sha256: {module_sha}")
    print(f"embedded module offset: {offset} (0x{offset:x})")
    print(f"overlay tag occurrences: {tag_count}")
    print("embedded module verification: PASS")


if __name__ == "__main__":
    main()
