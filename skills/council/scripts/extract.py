#!/usr/bin/env python3
"""Print the lines of an agent transcript between two marker lines.

usage: extract.py <start-marker> <end-marker> <raw-file>
Takes the last line equal to the start marker and the first end marker after it.
Exit 3: no start marker. 4: no end marker after it. 5: empty body.
"""
import re
import sys

# Agents prefix lines with glyphs, bullets or bold markers; compare the bare text.
TRIM = re.compile(r"^[\s⏺•─│>*`#]+|[\s*`]+$")


def main() -> None:
    if len(sys.argv) != 4:
        print(__doc__, file=sys.stderr)
        sys.exit(2)
    start, end, path = sys.argv[1:4]
    with open(path, encoding="utf-8", errors="replace") as f:
        lines = f.read().splitlines()
    bare = [TRIM.sub("", line) for line in lines]
    starts = [i for i, line in enumerate(bare) if line == start]
    if not starts:
        sys.exit(3)
    s = starts[-1]
    e = next((i for i in range(s + 1, len(bare)) if bare[i] == end), None)
    if e is None:
        sys.exit(4)
    if not "\n".join(lines[s + 1:e]).strip():
        sys.exit(5)
    print("\n".join(lines[s:e + 1]))


main()
