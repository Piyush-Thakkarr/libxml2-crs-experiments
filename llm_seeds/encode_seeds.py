#!/usr/bin/env python3
"""Turn seeds.json into input files for libxml2's schema fuzz harness.

Format, from fuzz/schema.c and fuzz/fuzz.c in libxml2:
  4 bytes  failurePos, big endian. 0 means no injected malloc failures.
  then (url, content) pairs. Each string ends with a backslash and a newline,
  and a literal backslash inside a string is written as two backslashes.
  The first pair is the schema, the second is the document to validate.
usage: encode_seeds.py seeds.json out_dir
"""
import json, os, sys
import xml.dom.minidom


def esc(s):
    return s.encode("utf-8").replace(b"\\", b"\\\\") + b"\\\n"


def encode(entities):
    out = b"\0\0\0\0"
    for url, content in entities:
        out += esc(url) + esc(content)
    return out


def well_formed(text):
    try:
        xml.dom.minidom.parseString(text.encode("utf-8"))
        return True
    except Exception:
        return False


def main():
    seeds = json.load(open(sys.argv[1]))
    out_dir = sys.argv[2]
    os.makedirs(out_dir, exist_ok=True)
    ok = bad = 0
    for i, s in enumerate(seeds):
        ents = s["entities"]
        if len(ents) < 2:
            print("skip, fewer than 2 entities:", s.get("name"))
            bad += 1
            continue
        if not all(well_formed(c) for _, c in ents):
            print("note, not well formed XML:", s.get("name"))
        with open(os.path.join(out_dir, "llm_%03d" % i), "wb") as f:
            f.write(encode(ents))
        ok += 1
    print("written", ok, "skipped", bad)


if __name__ == "__main__":
    main()
