#!/usr/bin/env bash
# Lane 2 builds kept failing on flaky apt downloads ("Failed to fetch") inside docker builds.
# Retry each build up to 5 times, and only run when the build really succeeded.
set -u
export PATH="$HOME/.local/bin:$PATH"
cd /workspaces/oss-crs
set -a; . ./.env; set +a
C=./example/crs-bug-finding-claude-code/my-oauth.yaml
L=/workspaces/results/lane2
for x in "435781342 reader" "424242614 schema"; do
  set -- $x; b=$1; h=$2; ok=0
  for i in 1 2 3 4 5; do
    uv run oss-crs build-target --compose-file $C --fuzz-proj-path /workspaces/targets/libxml2-vul-$b > $L/build-last-$b-$i.log 2>&1
    if ! grep -q 'Command failed\|ERROR: failed to solve\|did not complete' $L/build-last-$b-$i.log; then ok=1; break; fi
    sleep 20
  done
  echo "BUILD LAST $b ok=$ok tries=$i $(date -u +%s)" >> $L/progress.txt
  [ $ok = 1 ] || continue
  log=$L/bug$b-run1.log
  echo "START $(date -u +%s) lane=lane2 bug=$b harness=$h run=1" > $log
  uv run oss-crs run --compose-file $C --fuzz-proj-path /workspaces/targets/libxml2-vul-$b --target-harness $h --timeout 900 >> $log 2>&1
  echo "END $(date -u +%s)" >> $log
  echo "lane2 bug $b run 1 done: $(grep -E 'POVs:|Seeds:|Bug Candidates:' $log | tr -s ' ' | tr '\n' ' ')" >> $L/progress.txt
done
echo "LANE2 RUNS FINISHED $(date -u +%s)" >> $L/progress.txt
