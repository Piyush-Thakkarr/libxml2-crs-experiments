#!/usr/bin/env python3
# Builds the results table from the run logs and the OSS-CRS work dir.
# Usage: python3 scripts/summarize.py /workspaces/results /workspaces/oss-crs/.oss-crs-workdir
import os, re, sys, glob

res_dir, work_dir = sys.argv[1], sys.argv[2]
run_dirs = {}
for d in glob.glob(os.path.join(work_dir, 'crs_compose', '*', 'address', 'runs', '*')):
    m = re.match(r'(\d{10})', os.path.basename(d))
    if m:
        run_dirs[int(m.group(1))] = d

rows = []
for log in sorted(glob.glob(os.path.join(res_dir, 'lane*', 'bug*-run*.log'))):
    lane = os.path.basename(os.path.dirname(log))
    txt = open(log, errors='replace').read()
    st = re.search(r'START (\d+) .*?bug=(\d+) harness=(\w+) run=(\d+)', txt)
    if not st:
        continue
    start, bug, h, run = int(st.group(1)), st.group(2), st.group(3), st.group(4)
    ended = 'END ' in txt
    povs = re.search(r'POVs:\s*(\d+)', txt)
    # the run dir whose name starts with the epoch closest after START
    cands = [k for k in run_dirs if start - 5 <= k <= start + 300]
    rd = run_dirs[min(cands)] if cands else None
    seed_in, first, cov = '', '', ''
    if rd:
        for e in glob.glob(os.path.join(rd, 'crs', '*', '*', 'LOG_DIR', h, 'stderr.log')):
            et = open(e, errors='replace').read()
            m = re.search(r'INFO: -fork=\d+: (\d+) seed inputs', et)
            if m:
                seed_in = m.group(1)
            c = re.findall(r'cov: (\d+) ft: (\d+)', et)
            if c:
                cov = c[-1][0]
        pf = glob.glob(os.path.join(rd, 'crs', '*', '*', 'SUBMIT_DIR', h, 'povs', '*'))
        if pf:
            first = str(int(min(os.path.getmtime(p) for p in pf) - (min(cands))))
    rows.append((lane, bug, h, run, seed_in or '?', cov or '?', povs.group(1) if povs else '?',
                 first or '-', 'yes' if ended else 'cut off'))

print('| lane | bug | harness | run | seeds at start | coverage at end | POV files | first crash after (s) | finished |')
print('|---|---|---|---|---|---|---|---|---|')
for r in rows:
    print('| ' + ' | '.join(r) + ' |')
