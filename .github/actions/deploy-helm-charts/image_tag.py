#!/usr/bin/env python3
"""Read or write the top-level image.tag in a Helm values file.

Only the first `image:` mapping at column 0 is touched, so nested tags such as
mysql.image.tag stay as they are. Used by write-tag.sh.
"""
from __future__ import annotations

import re
import sys

TAG_RE = re.compile(r"^[0-9]+\.[0-9]+\.[0-9]+$")
IMAGE_KEY_RE = re.compile(r"^image:\s*(?:#.*)?$")
TOP_LEVEL_RE = re.compile(r"^[^\s#]")
TAG_LINE_RE = re.compile(
    r"^(?P<indent>[ \t]+)tag:\s*(?P<quote>['\"]?)(?P<tag>[^'\"\s#]+)(?P=quote)(?P<rest>\s*(?:#.*)?)?$"
)


def die(message: str) -> None:
    print(f"::error::{message}", file=sys.stderr)
    raise SystemExit(1)


def find_image_tag_line(lines: list[str]) -> tuple[int, re.Match[str]]:
    in_image = False
    for index, raw in enumerate(lines):
        line = raw.rstrip("\n")
        if not in_image:
            if IMAGE_KEY_RE.match(line):
                in_image = True
            continue
        if line.strip() == "" or line.lstrip().startswith("#"):
            continue
        if TOP_LEVEL_RE.match(line):
            break
        match = TAG_LINE_RE.match(line)
        if match:
            return index, match
    die("values file has no top-level image.tag")
    raise AssertionError("unreachable")


def read_tag(path: str) -> str:
    with open(path, encoding="utf-8") as handle:
        lines = handle.readlines()
    _, match = find_image_tag_line(lines)
    tag = match.group("tag")
    if not TAG_RE.match(tag):
        die(f"image.tag {tag!r} is not an X.Y.Z version")
    return tag


def write_tag(path: str, new_tag: str) -> None:
    if not TAG_RE.match(new_tag):
        die(f"new tag {new_tag!r} is not an X.Y.Z version")
    with open(path, encoding="utf-8") as handle:
        lines = handle.readlines()
    index, match = find_image_tag_line(lines)
    newline = "\n" if lines[index].endswith("\n") else ""
    quote = match.group("quote") or ""
    rest = match.group("rest") or ""
    lines[index] = f"{match.group('indent')}tag: {quote}{new_tag}{quote}{rest}{newline}"
    with open(path, "w", encoding="utf-8") as handle:
        handle.writelines(lines)


def main(argv: list[str]) -> None:
    if len(argv) < 3 or argv[1] not in {"read", "write"}:
        die("usage: image_tag.py read <values-file> | write <values-file> <tag>")
    if argv[1] == "read":
        if len(argv) != 3:
            die("usage: image_tag.py read <values-file>")
        print(read_tag(argv[2]))
        return
    if len(argv) != 4:
        die("usage: image_tag.py write <values-file> <tag>")
    write_tag(argv[2], argv[3])


if __name__ == "__main__":
    main(sys.argv)
