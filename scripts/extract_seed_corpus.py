#!/usr/bin/env python3
# Unpacks an OSS-Fuzz <harness>_seed_corpus.zip into a flat folder for oss-crs --seed-dir.
# usage: extract_seed_corpus.py <zip> <out dir>
import os
import sys
import zipfile

z, out = sys.argv[1], sys.argv[2]
os.makedirs(out, exist_ok=True)
zf = zipfile.ZipFile(z)
n = 0
for i, name in enumerate(zf.namelist()):
    if name.endswith('/'):
        continue
    with open(os.path.join(out, '%04d_%s' % (i, os.path.basename(name))), 'wb') as f:
        f.write(zf.read(name))
    n += 1
print(n, 'seed files ->', out)
