#!/usr/bin/env python3
"""card-recall: card frontmatter triggers 매칭. stdin=메시지, args=[notes_dir, prompt, cwd]."""
import os
import re
import sys


def main() -> int:
    notes_dir, lp, lc = sys.argv[1], sys.argv[2], sys.argv[3]
    haystack = lp + " || " + lc
    results = []
    for root, _, files in os.walk(notes_dir):
        for name in files:
            if not name.endswith(".md"):
                continue
            if name in ("README.md", "INDEX.md", "TEMPLATE.md"):
                continue
            path = os.path.join(root, name)
            try:
                with open(path, "r", encoding="utf-8") as fh:
                    text = fh.read()
            except OSError:
                continue
            m = re.match(r"^---\s*\n(.*?)\n---\s*\n(.*)", text, re.DOTALL)
            if not m:
                continue
            fm, body = m.group(1), m.group(2)
            triggers = []
            tline = re.search(r"^triggers:\s*\[(.*?)\]\s*$", fm, re.MULTILINE)
            if tline:
                triggers = [t.strip().strip("\"'") for t in tline.group(1).split(",") if t.strip()]
            else:
                block = re.search(r"^triggers:\s*\n((?:\s+-\s+.+\n?)+)", fm, re.MULTILINE)
                if block:
                    triggers = [
                        re.sub(r"^\s*-\s*", "", l).strip().strip("\"'")
                        for l in block.group(1).splitlines()
                        if l.strip()
                    ]
            if not triggers:
                continue
            matched = [t for t in triggers if t.lower() and t.lower() in haystack]
            if not matched:
                continue
            title_m = re.search(r"^#\s+(.+)$", body, re.MULTILINE)
            title = title_m.group(1).strip() if title_m else os.path.splitext(name)[0]
            rel = os.path.relpath(path, notes_dir)
            results.append((len(matched), rel, title, matched))
    results.sort(key=lambda r: -r[0])
    for _, rel, title, matched in results[:5]:
        print("- `notes/{}` — {}  (matched: {})".format(rel, title, ", ".join(matched)))
    return 0


if __name__ == "__main__":
    sys.exit(main())
