# libxml2 + OSS-CRS experiments

I wanted to see how OSS-CRS bug-finding CRSs do on real, already fixed libxml2 bugs, on a small machine. Everything here ran on a 4 core, 16 GB GitHub Codespace.

Versions used:

- OSS-CRS `39592dc`, Dec 1 2026
- crs-libfuzzer `dd60bdb` from Team-Atlanta/crs-libfuzzer
- libxml2 pinned to the commit right before each fix

## The two bugs

Both come from the ARVO dataset, which links OSS-Fuzz crashes to the commits that fixed them.

| ARVO id | harness | crash | fix commit |
|---|---|---|---|
| 435781342 | reader | heap use after free, read of 8 | `152fbb60` parser: Make sure to stop parser before checking max errors |
| 424242614 | schema | heap buffer overflow, write of 1 | `a3992815` |

For each bug I copied the OSS-Fuzz libxml2 project and changed the Dockerfile so it builds the commit just before the fix. See `scripts/make_target.sh`.

## What I compared

Same CRS, same machine, same 15 minute limit per run. Only the starting seeds change.

- **lane 1:** crs-libfuzzer as it ships. No seeds.
- **lane 1b:** crs-libfuzzer plus libxml2's own OSS-Fuzz seed corpus, passed with `--seed-dir`.
- **lane 3:** lane 1b plus a small set of hand made seeds aimed at the code each bug lives in. 12 for reader, 7 for schema. See `scripts/gen_seeds.py`.
- **lane 2:** crs-bug-finding-claude-code, the LLM based bug-finding CRS, same targets and limit.

## Results

| lane | bug | harness | run | seeds at start | POV files | first crash after (s) | finished |
|---|---|---|---|---|---|---|---|
| lane1 | 424242614 | schema | 1 | 0 | 0 | - | yes |
| lane1 | 435781342 | reader | 1 | 0 | 0 | - | yes |
| lane1 | 435781342 | reader | 2 | 0 | ? | - | cut off |
| lane1b | 424242614 | schema | 1 | 0 | 0 | - | yes |
| lane1b | 435781342 | reader | 1 | 321 | 1 | 355 | yes |
| lane3 | 424242614 | schema | 1 | 0 | 0 | - | yes |
| lane3 | 435781342 | reader | 1 | 330 | 9 | 465 | yes |

Runs are still going, this table gets updated as they finish.

"first crash after" is seconds from the start of the run to the first crash file. It includes container start up, so treat it as rough.

## What I found

**1. crs-libfuzzer skips the seed corpus of OSS-Fuzz projects.** The wrapper only copies `<harness>_seed_corpus` if it is a folder, but OSS-Fuzz builds ship it as a `.zip`. libxml2 ships 366 reader seeds and libFuzzer started with 0. This is already reported in crs-libfuzzer issue #2 and PR #3, so I did not open anything new. I worked around it with `--seed-dir`.

**2. Seeds passed with `--seed-dir` can arrive after libFuzzer has started.** The wrapper starts the seed fetch in the background and launches libFuzzer right away. For the reader runs, libFuzzer started with 321 of 366 seeds and 330 of 378. For the lane 1b schema run libFuzzer reported 0 seed inputs at start, yet all 233 unique schema seeds show up among the seeds the CRS submitted from its corpus folder, so they did reach that folder at some point during the run. I have not checked yet whether fork mode picks up files that arrive after start, so the schema comparison is weak.

**3. With seeds loaded, crs-libfuzzer found a crash for bug 435781342 that the no seed run did not.** The crash is not the use after free that ARVO recorded. It is libxml2's fuzzing only check for an internal error, raised from `xmlCtxtVErr`, the function the fix commit changed. To check it is the same bug I rebuilt libxml2 the same way at two commits and replayed the input:

| libxml2 commit | result |
|---|---|
| `149c04c0`, one before the fix | aborts with `Unexpected internal error` |
| `152fbb60`, the fix | runs clean in 44 ms |

So the input is fixed by the same commit. See `scripts/check_fix.sh` and the input in `povs/435781342/`.

## Limits

- Very few runs per cell, so none of this is statistically strong.
- 15 minutes is short for fuzzing.
- The Codespace stopped twice during runs. Runs that got cut off are marked and not counted.
- The fix check builds with the OSS-Fuzz `compile` script, not the OSS-CRS build path. Both sides of the check were built the same way.
- The bug 2 comparison is limited by finding 2.

## Reproduce

```
# OSS-CRS and oss-fuzz checked out under /workspaces
scripts/make_target.sh /workspaces/oss-fuzz /workspaces/targets/libxml2-vul-435781342 152fbb60a9e16cce502ce541f0fa63b2097d9a12
scripts/make_target.sh /workspaces/oss-fuzz /workspaces/targets/libxml2-vul-424242614 a3992815b3d4caa4a6709406ca085c9f93856809
cp configs/crs-libfuzzer-4cpu.yaml /workspaces/oss-crs/example/crs-libfuzzer/my-compose.yaml
cd /workspaces/oss-crs
uv run oss-crs prepare --compose-file ./example/crs-libfuzzer/my-compose.yaml
uv run oss-crs build-target --compose-file ./example/crs-libfuzzer/my-compose.yaml --fuzz-proj-path /workspaces/targets/libxml2-vul-435781342
uv run oss-crs build-target --compose-file ./example/crs-libfuzzer/my-compose.yaml --fuzz-proj-path /workspaces/targets/libxml2-vul-424242614

# seeds: unpack the zips from a build output, then add the hand made ones
scripts/extract_seed_corpus.py <build out>/reader_seed_corpus.zip /workspaces/seeds/own-reader
scripts/extract_seed_corpus.py <build out>/schema_seed_corpus.zip /workspaces/seeds/own-schema
cp -r /workspaces/seeds/own-reader /workspaces/seeds/xml-reader
cp -r /workspaces/seeds/own-schema /workspaces/seeds/xml-schema
scripts/gen_seeds.py /workspaces/seeds/xml-reader /workspaces/seeds/xml-schema

# one run
scripts/run_lane.sh lane1b 435781342 reader 1 /workspaces/seeds/own-reader

# table
scripts/summarize.py /workspaces/results /workspaces/oss-crs/.oss-crs-workdir
```

Raw logs for every run are in `results/`.
