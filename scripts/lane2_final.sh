#!/usr/bin/env bash
# Lane 2, last try. The retries kept failing because docker reused a cached image layer
# where the Node.js install had silently failed (npm: not found). After lane 4 finishes,
# clear the unused build cache, rebuild, then run lane 2 on both bugs.
set -u
export PATH="$HOME/.local/bin:$PATH"
cd /workspaces/oss-crs
set -a; . ./.env; set +a
C=./example/crs-bug-finding-claude-code/my-oauth.yaml
L=/workspaces/results/lane2
until grep -q 'LANE4 FINISHED' /workspaces/results/lane4/progress.txt 2>/dev/null; do sleep 20; done
docker builder prune -f > $L/builder-prune.log 2>&1
echo "PREPARE FINAL START $(date -u +%s)" >> $L/progress.txt
uv run oss-crs prepare --compose-file $C > $L/prepare-final.log 2>&1
if grep -q 'ERROR: failed to solve\|Command failed' $L/prepare-final.log; then
  echo "PREPARE FINAL FAILED $(date -u +%s)" >> $L/progress.txt; exit 1
fi
for b in 435781342 424242614; do
  uv run oss-crs build-target --compose-file $C --fuzz-proj-path /workspaces/targets/libxml2-vul-$b > $L/build-final-$b.log 2>&1
  echo "BUILD FINAL $b END $(date -u +%s) exit=$?" >> $L/progress.txt
done
for x in "435781342 reader" "424242614 schema"; do
  set -- $x; b=$1; h=$2
  log=$L/bug$b-run1.log
  echo "START $(date -u +%s) lane=lane2 bug=$b harness=$h run=1" > $log
  uv run oss-crs run --compose-file $C --fuzz-proj-path /workspaces/targets/libxml2-vul-$b --target-harness $h --timeout 900 >> $log 2>&1
  echo "END $(date -u +%s)" >> $log
  echo "lane2 bug $b run 1 done: $(grep -E 'POVs:|Seeds:|Bug Candidates:' $log | tr -s ' ' | tr '\n' ' ')" >> $L/progress.txt
done
echo "LANE2 RUNS FINISHED $(date -u +%s)" >> $L/progress.txt
