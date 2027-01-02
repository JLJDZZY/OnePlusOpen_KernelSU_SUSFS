#!/usr/bin/env python3
"""Verify the rebuilt OPlus hybridswap zram module against A17 KMI metadata."""

import argparse
import struct
import sys


REQUIRED_SYMBOLS = (
    "comp_algorithm_store",
    "register_panel_event_notifier",
    "unregister_panel_event_notifier",
    "bright_fb_notifier_callback",
    "hybridswap_pre_init",
    "hybridswapd_ops_init",
    "hybridswap_enable_store",
    "hybridswap_core_enable_store",
    "hybridswap_bind",
    "hybridswap_track",
    "hybridswap_fault_out",
    "zcomp_create",
    "zcomp_available_algorithm",
)


def read_symvers(path):
    entries = {}
    with open(path, "r", encoding="utf-8") as f:
        for lineno, line in enumerate(f, 1):
            line = line.strip()
            if not line:
                continue
            fields = line.split("\t")
            if len(fields) < 4:
                raise ValueError(f"{path}:{lineno}: bad Module.symvers line")
            crc = int(fields[0], 16)
            name = fields[1]
            if name in entries:
                raise ValueError(f"{path}:{lineno}: duplicate symbol {name}")
            entries[name] = {
                "crc": crc,
                "module": fields[2],
                "export": fields[3],
                "namespace": fields[4] if len(fields) > 4 else "",
            }
    return entries


def parse_elf(path):
    with open(path, "rb") as f:
        data = f.read()

    if data[:4] != b"\x7fELF" or data[4] != 2 or data[5] != 1:
        raise ValueError("not a 64-bit little-endian ELF file")

    e_shoff = struct.unpack_from("<Q", data, 0x28)[0]
    e_shentsize, e_shnum, e_shstrndx = struct.unpack_from("<HHH", data, 0x3A)
    sections = []
    for i in range(e_shnum):
        off = e_shoff + i * e_shentsize
        fields = struct.unpack_from("<IIQQQQIIQQ", data, off)
        sections.append(
            {
                "nameoff": fields[0],
                "type": fields[1],
                "off": fields[4],
                "size": fields[5],
                "link": fields[6],
                "entsize": fields[9],
            }
        )

    shstr = sections[e_shstrndx]

    def section_name(off):
        start = shstr["off"] + off
        end = data.find(b"\0", start)
        return data[start:end].decode("utf-8", "replace")

    for section in sections:
        section["name"] = section_name(section["nameoff"])

    by_name = {section["name"]: section for section in sections}
    undefined = set()
    defined = set()

    for section in sections:
        if section["name"] != ".symtab":
            continue
        strtab = sections[section["link"]]
        count = section["size"] // 24
        for i in range(count):
            off = section["off"] + i * 24
            nameoff, _info, _other, shndx, _value, _size = struct.unpack_from(
                "<IBBHQQ", data, off
            )
            if nameoff == 0:
                continue
            start = strtab["off"] + nameoff
            end = data.find(b"\0", start)
            name = data[start:end].decode("utf-8", "replace")
            if shndx == 0:
                undefined.add(name)
            else:
                defined.add(name)

    versions = {}
    vers = by_name.get("__versions")
    if vers is None:
        raise ValueError("module has no __versions section")
    if vers["size"] % 64:
        raise ValueError("unexpected __versions size")
    for i in range(vers["size"] // 64):
        off = vers["off"] + i * 64
        crc = struct.unpack_from("<Q", data, off)[0]
        name = data[off + 8 : off + 64].split(b"\0", 1)[0].decode("utf-8")
        versions[name] = crc

    modinfo_section = by_name.get(".modinfo")
    if modinfo_section is None:
        raise ValueError("module has no .modinfo section")
    modinfo = {}
    raw_modinfo = data[
        modinfo_section["off"] : modinfo_section["off"] + modinfo_section["size"]
    ]
    for entry in raw_modinfo.split(b"\0"):
        if b"=" not in entry:
            continue
        key, value = entry.split(b"=", 1)
        modinfo.setdefault(key.decode("utf-8", "replace"), []).append(
            value.decode("utf-8", "replace")
        )

    return data, undefined, defined, versions, modinfo


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--module", required=True)
    parser.add_argument("--stock-symvers", required=True)
    parser.add_argument("--common-symvers")
    parser.add_argument("--expect-depends", required=True)
    parser.add_argument("--expect-vermagic-prefix", required=True)
    args = parser.parse_args()

    errors = []
    data, undefined, defined, versions, modinfo = parse_elf(args.module)
    stock = read_symvers(args.stock_symvers)

    missing_versions = sorted(set(stock) - set(versions))
    extra_versions = sorted(set(versions) - set(stock))
    crc_mismatches = sorted(
        (name, versions[name], stock[name]["crc"])
        for name in set(stock) & set(versions)
        if versions[name] != stock[name]["crc"]
    )
    if missing_versions:
        errors.append("missing __versions entries: " + ", ".join(missing_versions))
    if extra_versions:
        errors.append("unexpected __versions entries: " + ", ".join(extra_versions))
    if crc_mismatches:
        errors.append(
            "CRC mismatches: "
            + ", ".join(
                f"{name}(built=0x{built:08x}, stock=0x{expected:08x})"
                for name, built, expected in crc_mismatches
            )
        )

    expected_depends = {
        item.strip() for item in args.expect_depends.split(",") if item.strip()
    }
    actual_depends = set(
        item.strip()
        for item in modinfo.get("depends", [""])[0].split(",")
        if item.strip()
    )
    if actual_depends != expected_depends:
        errors.append(
            f"depends mismatch: built={sorted(actual_depends)} "
            f"stock={sorted(expected_depends)}"
        )

    name = modinfo.get("name", [""])[0]
    license_name = modinfo.get("license", [""])[0]
    vermagic = modinfo.get("vermagic", [""])[0]
    if name != "oplus_bsp_hybridswap_zram":
        errors.append(f"unexpected module name: {name!r}")
    if license_name != "Dual BSD/GPL":
        errors.append(f"unexpected license: {license_name!r}")
    if not vermagic.startswith(args.expect_vermagic_prefix):
        errors.append(
            f"vermagic prefix mismatch: {vermagic!r} does not start with "
            f"{args.expect_vermagic_prefix!r}"
        )

    missing_required = sorted(set(REQUIRED_SYMBOLS) - defined)
    if missing_required:
        errors.append(
            "missing required function symbols: " + ", ".join(missing_required)
        )

    if b"lz4k_oplus\0" not in data:
        errors.append("module does not contain the lz4k_oplus mapping string")

    if args.common_symvers:
        common = read_symvers(args.common_symvers)
        common_missing = []
        common_mismatch = []
        checked = 0
        for symbol, entry in stock.items():
            if entry["module"] != "vmlinux":
                continue
            checked += 1
            if symbol not in common:
                common_missing.append(symbol)
            elif common[symbol]["crc"] != entry["crc"]:
                common_mismatch.append(
                    f"{symbol}(image=0x{common[symbol]['crc']:08x}, "
                    f"stock=0x{entry['crc']:08x})"
                )
        if common_missing:
            errors.append(
                "symbols missing from Image Module.symvers: "
                + ", ".join(sorted(common_missing))
            )
        if common_mismatch:
            errors.append("Image KMI CRC mismatches: " + ", ".join(common_mismatch))
        print(
            f"Image KMI check: {checked} common symbols compared, "
            f"{len(common_missing)} missing, {len(common_mismatch)} mismatched"
        )
    else:
        print(
            "Image KMI check: skipped (no built Image Module.symvers available "
            "in validation mode)"
        )

    print(f"Module: {args.module}")
    print(f"vermagic: {vermagic}")
    print(f"depends: {','.join(sorted(actual_depends))}")
    print(f"undefined symbols: {len(undefined)}")
    print(f"version entries: {len(versions)} (stock: {len(stock)})")
    print(f"defined symbols: {len(defined)}")
    print("Key Hybridswap symbols and lz4k_oplus ABI mapping string: "
          + ("present" if not missing_required and b"lz4k_oplus\0" in data else "MISSING"))

    if errors:
        print("\nFAILED:", file=sys.stderr)
        for error in errors:
            print(" - " + error, file=sys.stderr)
        return 1

    print("PASS: rebuilt module matches the A17 stock symbol-version and dependency set")
    return 0


if __name__ == "__main__":
    sys.exit(main())
