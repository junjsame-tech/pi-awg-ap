#!/usr/bin/env python3
"""Render a simple __TOKEN__ template."""
import sys


def main() -> int:
    if len(sys.argv) < 3:
        print("usage: render-template.py SRC DST KEY=VALUE...", file=sys.stderr)
        return 2

    src, dst = sys.argv[1], sys.argv[2]
    replacements = {}
    for item in sys.argv[3:]:
        key, sep, value = item.partition("=")
        if not sep:
            print(f"invalid replacement: {item}", file=sys.stderr)
            return 2
        replacements[key] = value

    with open(src, "r", encoding="utf-8") as fh:
        data = fh.read()

    for key, value in replacements.items():
        data = data.replace(f"__{key}__", value)

    with open(dst, "w", encoding="utf-8") as fh:
        fh.write(data)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
