# libxml2 + OSS-CRS experiments

I wanted to see how OSS-CRS bug-finding CRSs do on real, already fixed libxml2 bugs, on a small machine, and then try a small CRS of my own. Everything here ran on a 4 core, 16 GB GitHub Codespace.

Versions used:

- OSS-CRS `39592dc`, Dec 1 2026
- crs-libfuzzer `dd60bdb` from Team-Atlanta/crs-libfuzzer
- Claude Code CLI 2.1.348
- libxml2 pinned to the commit right before each fix

## The two bugs

Both come from the ARVO dataset, which links OSS-Fuzz crashes to the commits that fixed them.

| ARVO id | harness | crash | fix commit |
|---|---|---|---|
| 435781342 | reader | heap use after free, read of 8 | `152fbb60` parser: Make sure to stop parser before checking max errors |
| 424242614 | schema | heap buffer overflow, write of 1 | `a3992815` |

For each bug I copied the OSS-Fuzz libxml2 project and changed the Dockerfile so it builds the commit just before the fix. See `scripts/make_target.sh`.

## What I compared

Same machine, same 15 minute limit per run.

- **lane 1:** crs-libfuzzer as it ships. No seeds.
- **lane 1b:** crs-libfuzzer plus libxml2's own OSS-Fuzz seed corpus, passed with `--seed-dir`.
- **lane 3:** lane 1b plus a small set of hand made seeds aimed at the code each bug lives in. 12 for reader, 7 for schema. See `scripts/gen_seeds.py`.
- **lane 2:** crs-bug-finding-claude-code, the LLM based bug-finding CRS.
- **lane 4:** crs-llmseed, a small CRS I wrote for this. See below and `crs-llmseed/`.

Lane 2 kept failing to build on this Codespace because of broken package downloads inside the docker builds, so its runs came last, after a few retries (`scripts/lane2_retry.sh`, `scripts/lane2_final.sh`, `scripts/lane2_last.sh`). Every attempt is logged in `results/lane2/`. Lane 2 runs show no seed count or coverage in the table because lane 2 does not run libFuzzer.

## Results

| lane | bug | harness | run | seeds at start | coverage at end | POV files | first crash after (s) | finished |
|---|---|---|---|---|---|---|---|---|
| lane1 | 424242614 | schema | 1 | 0 | 2176 | 0 | - | yes |
| lane1 | 424242614 | schema | 2 | 0 | 2000 | 0 | - | yes |
| lane1 | 435781342 | reader | 1 | 0 | 3242 | 0 | - | yes |
| lane1 | 435781342 | reader | 2 | 0 | 2960 | 0 | - | yes |
| lane1b | 424242614 | schema | 1 | 0 | 2201 | 0 | - | yes |
| lane1b | 435781342 | reader | 1 | 321 | 8440 | 1 | 355 | yes |
| lane1b | 435781342 | reader | 2 | 0 | 2932 | 0 | - | yes |
| lane2 | 424242614 | schema | 1 | ? | ? | 1 | 511 | yes |
| lane2 | 435781342 | reader | 1 | ? | ? | 0 | - | yes |
| lane3 | 424242614 | schema | 1 | 0 | 2022 | 0 | - | yes |
| lane3 | 435781342 | reader | 1 | 330 | 8569 | 9 | 465 | yes |
| lane3 | 435781342 | reader | 2 | 0 | 2941 | 0 | - | yes |
| lane4 | 424242614 | schema | 1 | 229 | 10219 | 0 | - | yes |
| lane4 | 435781342 | reader | 1 | 354 | 9252 | 2 | 623 | yes |
| lane4 | 424242614 | schema | 2 | ? | 10432 | 0 | - | yes |
| lane4 | 424242614 | schema | 3 | ? | 10949 | 0 | - | yes |
| lane4 | 435781342 | reader | 2 | ? | 9152 | 1 | 272 | yes |
| lane4 | 435781342 | reader | 3 | ? | 9312 | 1 | 159 | yes |

"first crash after" is seconds from the start of the run to the first crash file. It includes container start up, and for lane 4 the LLM step, so treat it as rough. The lane 2 schema crash is not the ARVO bug, see finding 6, and neither is the lane 4 reader run 3 crash file, see finding 5.

## What I found

**1. crs-libfuzzer skips the seed corpus of OSS-Fuzz projects.** The wrapper only copies `<harness>_seed_corpus` if it is a folder, but OSS-Fuzz builds ship it as a `.zip`. libxml2 ships 366 reader seeds and libFuzzer started with 0. This is already reported in crs-libfuzzer issue #2 and PR #3, so I did not open anything new. I worked around it with `--seed-dir`.

**2. Seeds passed with `--seed-dir` often arrive after libFuzzer has started, and then they don't count.** The crs-libfuzzer wrapper starts the seed fetch in the background and launches libFuzzer right away. Out of the 6 crs-libfuzzer runs I gave seeds to, only 2 started with them (321 of 366 and 330 of 378). The other 4 started with 0 seed inputs, even though the seeds did land in the corpus folder later (for the lane 1b schema run, all 233 unique schema seeds show up among the seeds the CRS submitted). The coverage shows late seeds were not used: those 4 runs ended at about the same coverage as runs with no seeds at all, around 2000 to 2200 edges on schema and around 2900 to 3200 on reader, while the 2 runs that started with seeds reached about 8500 on reader. Because of this I dropped the second schema run of lanes 1b and 3 and tested the schema seeds with plain libFuzzer instead, see finding 4.

Why it happens, from the code: libCRS `register-fetch-dir` forks into a daemon before its first copy, see `DaemonContext` in `libCRS/libCRS/cli/main.py`, so the command returns before any seed is copied, with or without the `&`. And libFuzzer in fork mode lists the corpus folder only once at start in `FuzzerFork.cpp`, and gives its jobs `-reload=0`, so `-reload=1` does not bring late seeds in. `scripts/fetch_race_test.sh` checks the first part without docker: 300 seeds in FETCH_DIR, 10 tries per mode, counting what is in the corpus folder right when the command returns. Output in `results/fetch_race_test.txt`:

| how the seeds are fetched | seeds there on return |
|---|---|
| `register-fetch-dir seed DIR &`, what the wrapper does now | 0 in all 10 tries |
| `register-fetch-dir seed DIR` without `&` | 0 in all 10 tries |
| `libCRS fetch seed DIR` | 300 in all 10 tries |

So the fix is a `libCRS fetch seed` that finishes before libFuzzer starts, keeping `register-fetch-dir` for seeds that come later. naksh00x also points at the background fetch in oss-crs PR #692.

**3. Whether the run starts with seeds decides whether bug 435781342 gets found.** Every reader run that started with seeds found it (3 of 3, including crs-llmseed), and every reader run that started with 0 seeds found nothing in 15 minutes (0 of 4). The crash is not the use after free that ARVO recorded. It is libxml2's fuzzing only check for an internal error, raised from `xmlCtxtVErr`, the function the fix commit changed. To check it is the same bug I rebuilt libxml2 the same way at two commits and replayed the input:

| libxml2 commit | result |
|---|---|
| `149c04c0`, one before the fix | aborts with `Unexpected internal error` |
| `152fbb60`, the fix | runs clean in 44 ms |

So the input is fixed by the same commit. See `scripts/check_fix.sh` and the input in `povs/435781342/`. The two crs-llmseed crashes on this bug, in `povs/435781342-lane4/`, have the same stack, `xmlAbort` from `xmlVRaiseError` from `xmlCtxtVErr`, and pass the same check: both abort at `149c04c0` and run clean at `152fbb60` (`results/fixcheck-lane4.txt`).

**4. Seeds written by an LLM reached more code, but did not find the schema bug in 15 minutes.** I gave Claude Code (model `claude-opus-5-5`, run with `claude -p`) only the libxml2 source at the commit before the fix, with the git history removed, and asked it to read the schema harness and write 40 small schema and document pairs aimed at complex parts of `xmlschemas.c`. The prompt is in `llm_seeds/prompt.txt`. It wrote 43, which I turned into harness inputs with `llm_seeds/encode_seeds.py`. Replaying them once did not crash anything. Then I ran plain libFuzzer twice side by side on the schema bug, with the same flags as crs-libfuzzer, 2 cores each, 15 minutes, and the seeds copied in before the start (`scripts/run_direct.sh`):

| seeds | inputs libFuzzer loaded | coverage at the end (cov / ft) | crashes |
|---|---|---|---|
| libxml2's own schema seeds | 198 | 9070 / 33175 | 0 |
| own seeds plus the 43 LLM seeds | 234 | 10643 / 36796 | 0 |

So the LLM seeds reached about 17% more code edges in the same time, but this is one run each and neither run found the bug. Logs are in `results/direct/`.

**5. crs-llmseed, my small CRS, found the reader bug in 2 of 3 runs and reached about 5 times the schema coverage of crs-libfuzzer, but it never found a schema crash.** It ran through the same OSS-CRS path with the same 4 cores and 15 minutes per run, and its LLM step counts against those 15 minutes. Run 1 of each bug is from the first batch, runs 2 and 3 were added later to check the numbers were not a fluke.

| bug | run | inputs at start | coverage at end | crash files | first crash after | replays as the ARVO bug |
|---|---|---|---|---|---|---|
| 435781342, reader | 1 | 354 | 9252 | 2 | 623 s | yes |
| 435781342, reader | 2 | ? | 9152 | 1 | 272 s | yes |
| 435781342, reader | 3 | ? | 9312 | 1 | 159 s | no |
| 424242614, schema | 1 | 229 | 10219 | 0 | - | - |
| 424242614, schema | 2 | ? | 10432 | 0 | - | - |
| 424242614, schema | 3 | ? | 10949 | 0 | - | - |

I did not record inputs at start for runs 2 and 3, so those cells are blank.

On the schema harness the three runs ended at 10219, 10432 and 10949 edges, a mean of about 10500. All four crs-libfuzzer schema runs ended between 2000 and 2201. So the gap is about 5 times, and it now rests on 3 runs against 4 instead of 1 against 4. None of the six schema runs found the ARVO heap buffer overflow.

On the reader harness the three runs ended at 9152 to 9312 edges, close to the seeded crs-libfuzzer runs at about 8500. Two of the three produced a crash file that replays as the ARVO bug, aborting with "Unexpected internal error" at 149c04c0 and running clean at 152fbb60. The run 3 file does not. It runs clean at both commits, taking 10.3 s before the fix and 0.115 s after, so it looks like a slow input that libFuzzer saved rather than the bug. Both checks are in `results/fixcheck-lane4-extra.txt`.

So this CRS fixes the seed problems from findings 1 and 2 and finds the reader bug repeatedly, 2 of 3 here plus 3 of 3 for seeded crs-libfuzzer runs in finding 3. Three runs per bug is still small, and the first crash times include container start up and the LLM step, which is why run 3 of the reader reads as 159 s. It does not show this CRS finds bugs faster than crs-libfuzzer, whose best seeded reader run was 355 s.

**6. The LLM agent CRS, crs-bug-finding-claude-code, found neither target bug, but it found a different crash in the schema harness twice.** It ran with Claude Code over OAuth (`configs/claude-code-oauth-4cpu.yaml`), 4 cores, 15 minutes per run. On the reader bug it wrote its own test inputs and found nothing. On the schema harness both runs I have ended with one crash each, and both replay as the same thing: an AddressSanitizer stack overflow from deep recursion in `xmlFAParseCharGroup` in `xmlregexp.c`, on inputs of about 195 to 200 KB. That is not the ARVO heap buffer overflow. One of the two schema runs overlapped with a build and another run on the same cores, so its log is kept apart in `results/lane2/failed/`. I have not checked whether this recursion still exists in current libxml2, so I am not publishing those inputs here.

So on these two bugs, seeds that actually load mattered more than anything else for the fuzzers, and the agent went a different way: it missed the reader bug and found a different crash on schema. Having both in one CRS is the direction I'd want to explore.

## crs-llmseed

`crs-llmseed/` is crs-libfuzzer with three changes:

1. It unpacks the OSS-Fuzz seed corpus zip (finding 1).
2. Before fuzzing, Claude Code reads the harness and the project source and writes a Python script that generates seeds in the exact byte format that harness expects. The build step ships the project source without its git history, so the model can't see later fixes.
3. libFuzzer starts only after all seeds are in the corpus folder (finding 2).

The LLM step counts against the 15 minutes. libFuzzer flags are the same as crs-libfuzzer. LLM seed generation is not a new idea: the OSS-CRS registry already has seed generation CRSs such as `buttercup-seed-gen`, `atlantis-c-deepgen` and `42-seedgen`. I have not compared against those yet.

## Limits

- Very few runs per cell, so none of this is statistically strong.
- 15 minutes is short for fuzzing.
- The Codespace stopped twice during earlier runs. Runs that got cut off are marked and not counted.
- The fix check builds with the OSS-Fuzz `compile` script, not the OSS-CRS build path. Both sides of the check were built the same way.
- Some image builds overlapped some runs on the same 4 cores.
- I only gave the LLM steps the harness and library source, no bug details, but I picked these two bugs, so a bigger and blind set of bugs is the real test.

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

# plain libFuzzer with seeds loaded before start
scripts/run_direct.sh own <image> <build out dir> schema 900 /workspaces/results/direct /workspaces/seeds/own-schema

# lane 4 (crs-llmseed) and lane 2 (crs-bug-finding-claude-code)
scripts/lane4.sh
scripts/lane2_last.sh

# seed fetch timing test, no docker needed
python3 -m venv /tmp/lv && /tmp/lv/bin/pip install -e /workspaces/oss-crs/libCRS
scripts/fetch_race_test.sh /tmp/lv/bin/libCRS 300 10

# table
scripts/summarize.py /workspaces/results /workspaces/oss-crs/.oss-crs-workdir
```

Raw logs for every run are in `results/`.
