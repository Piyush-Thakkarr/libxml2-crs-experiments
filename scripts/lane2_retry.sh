#!/usr/bin/env bash
# Lane 2 retry: the first prepare failed on a corrupt apt download (hash mismatch),
# so nothing was built. Retry prepare and builds, let lane 4 run first, then run lane 2.
set -u
export PATH="$HOME/.local/bin:$PATH"
cd /workspaces/oss-crs
set -a; . ./.env; set +a
C=./example/crs-bug-finding-claude-code/my-oauth.yaml
L=/workspaces/results/lane2
for i in 1 2 3; do
  echo "PREPARE RETRY $i START $(date -u +%s)" >> $L/progress.txt
  uv run oss-crs prepare --compose-file $C > $L/prepare-retry$i.log 2>&1
  if ! grep -q 'ERROR: failed to solve\|Command failed' $L/prepare-retry$i.log; then ok=1; break; fi
done
echo "PREPARE RETRY END $(date -u +%s) ok=${ok:-0}" >> $L/progress.txt
for b in 435781342 424242614; do
  uv run oss-crs build-target --compose-file $C --fuzz-proj-path /workspaces/targets/libxml2-vul-$b > $L/build-retry-$b.log 2>&1
  echo "BUILD RETRY $b END $(date -u +%s) exit=$?" >> $L/progress.txt
done
# lets lane 4 start its runs, now that no build is using the CPUs
echo "LANE2 FINISHED builds done, runs deferred until after lane 4 $(date -u +%s)" >> $L/progress.txt
until grep -q 'LANE4 FINISHED' /workspaces/results/lane4/progress.txt 2>/dev/null; do sleep 20; done
for x in "435781342 reader" "424242614 schema"; do
  set -- $x; b=$1; h=$2
  log=$L/bug$b-run1.log
  echo "START $(date -u +%s) lane=lane2 bug=$b harness=$h run=1" > $log
  uv run oss-crs run --compose-file $C --fuzz-proj-path /workspaces/targets/libxml2-vul-$b --target-harness $h --timeout 900 >> $log 2>&1
  echo "END $(date -u +%s)" >> $log
  echo "lane2 bug $b run 1 done: $(grep -E 'POVs:|Seeds:|Bug Candidates:' $log | tr -s ' ' | tr '\n' ' ')" >> $L/progress.txt
done
echo "LANE2 RUNS FINISHED $(date -u +%s)" >> $L/progress.txt
