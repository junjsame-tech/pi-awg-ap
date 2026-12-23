#!/usr/bin/env python3
"""Patch an AmneziaWG config for split routing through table 100.

The existing private/public/preshared keys and obfuscation parameters are
preserved. Only the routing-related keys are replaced.
"""
import re
import sys


def main() -> int:
    if len(sys.argv) != 2:
        print("usage: patch-awg.py /path/to/awg0.conf", file=sys.stderr)
        return 2

    path = sys.argv[1]
    with open(path, "r", encoding="utf-8") as fh:
        lines = fh.read().splitlines()

    postup = (
        "/usr/sbin/ip -4 rule del fwmark 0x1 lookup 100 2>/dev/null || true; "
        "/usr/sbin/ip -4 rule add fwmark 0x1 lookup 100; "
        "/usr/sbin/ip -4 route replace default dev awg0 table 100"
    )
    predown = (
        "/usr/sbin/ip -4 rule del fwmark 0x1 lookup 100 2>/dev/null || true; "
        "/usr/sbin/ip -4 route flush table 100 2>/dev/null || true"
    )

    out: list[str] = []
    section = None
    interface_seen = False
    inserted = False

    for raw in lines:
        line = raw.rstrip()
        stripped = line.strip()
        header = re.match(r"^\[(.+?)\]\s*$", stripped)
        if header:
            section = header.group(1).strip().lower()
            out.append(line)
            if section == "interface" and not inserted:
                out.extend(["Table = off", f"PostUp = {postup}", f"PreDown = {predown}"])
                inserted = True
                interface_seen = True
            continue

        if section == "interface" and stripped and not stripped.startswith("#") and "=" in stripped:
            key = stripped.split("=", 1)[0].strip()
            if key in {"Table", "PostUp", "PreDown"}:
                continue
            if key == "DNS":
                out.append("# " + line.lstrip())
                continue

        out.append(line)

    if not interface_seen:
        print("ERROR: [Interface] section not found", file=sys.stderr)
        return 1

    with open(path, "w", encoding="utf-8") as fh:
        fh.write("\n".join(out).rstrip() + "\n")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
