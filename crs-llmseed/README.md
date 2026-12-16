# crs-llmseed

A small bug-finding CRS for [OSS-CRS](https://github.com/ossf/oss-crs). It is crs-libfuzzer with three changes:

1. It unpacks the OSS-Fuzz seed corpus zip into the corpus. crs-libfuzzer only copies it when it is a folder, so OSS-Fuzz projects start with no seeds (see Team-Atlanta/crs-libfuzzer issue #2).
2. Before fuzzing, it asks Claude Code to read the harness and the project source and write seeds in the exact byte format that harness expects, aimed at complex code the harness reaches. The build step ships the project source without its git history, so the model can't look at later fixes.
3. It starts libFuzzer only after all seeds are in the corpus folder, instead of starting the seed fetch in the background at the same time.

The LLM step counts against the run's time limit, so a 15 minute run is LLM time plus fuzzing time.

libFuzzer flags are the same as crs-libfuzzer `dd60bdb`.

## Use

```
cp compose-4cpu.yaml /workspaces/oss-crs/example/crs-llmseed.yaml   # set local_path to this folder
cd /workspaces/oss-crs
uv run oss-crs prepare --compose-file ./example/crs-llmseed.yaml
uv run oss-crs build-target --compose-file ./example/crs-llmseed.yaml --fuzz-proj-path <oss-fuzz project>
uv run oss-crs run --compose-file ./example/crs-llmseed.yaml --fuzz-proj-path <oss-fuzz project> --target-harness <harness> --timeout 900
```

Optional env: `LLM_SEED_TIMEOUT` (seconds, default 420), `LLM_SEED_COUNT` (default 40), `LLM_SEED_MODEL` (default opus).

Run logs, the model's `gen.py` and its JSON output end up in the run's log folder.
