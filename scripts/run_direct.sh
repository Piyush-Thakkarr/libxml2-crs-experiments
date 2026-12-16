#!/usr/bin/env bash
# Run a harness with plain libFuzzer, same flags as crs-libfuzzer's wrapper,
# but with the seeds copied into the corpus folder BEFORE libFuzzer starts.
# This avoids the --seed-dir timing problem, so a seed set can be compared fairly.
# usage: run_direct.sh <name> <image> <build out dir> <harness> <seconds> <log dir> [seed dir ...]
# env: CPUSET (default 0-3), FORK (default 4), MEM (default 6g)
set -eu
name=$1; image=$2; out=$3; harness=$4; secs=$5; logdir=$6; shift 6
work=$(mktemp -d /tmp/direct-$name-XXXX)
mkdir -p "$work/corpus" "$work/povs" "$logdir"
for d in "$@"; do cp "$d"/* "$work/corpus/"; done
echo "START $(date +%s) name=$name harness=$harness seeds=$(ls "$work/corpus" | wc -l)" | tee -a "$logdir/progress.txt"
docker run --rm --cpuset-cpus "${CPUSET:-0-3}" --memory "${MEM:-6g}" \
  -v "$out":/out:ro -v "$work/corpus":/corpus -v "$work/povs":/povs \
  "$image" timeout "$secs" /out/"$harness" /corpus \
    -artifact_prefix=/povs/ -fork="${FORK:-4}" -ignore_crashes=1 -ignore_timeouts=1 \
    -ignore_ooms=1 -detect_leaks=0 -close_fd_mask=3 -reload=1 \
  > "$logdir/$name.stdout.log" 2> "$logdir/$name.stderr.log" || true
mkdir -p "$logdir/$name-povs"
cp -p "$work/povs"/* "$logdir/$name-povs/" 2>/dev/null || true
first=$(stat -c %Y "$logdir/$name-povs"/* 2>/dev/null | sort -n | head -1)
echo "END $(date +%s) name=$name povs=$(ls "$logdir/$name-povs" | wc -l) first_pov_epoch=${first:--} corpus=$(ls "$work/corpus" | wc -l)" | tee -a "$logdir/progress.txt"
docker run --rm -v "$work":/w "$image" rm -rf /w/corpus /w/povs || true
rm -rf "$work" || true
