#!/usr/bin/env bash
# Lane 4: crs-llmseed on both bugs, 15 minutes each, same machine and limits as the other lanes.
# Builds after lane 2's builds; runs after lane 2's runs, so no two runs share the CPUs.
set -u
export PATH="$HOME/.local/bin:$PATH"
cd /workspaces/oss-crs
set -a; . ./.env; set +a
C=./example/crs-llmseed.yaml
L=/workspaces/results/lane4
mkdir -p $L
until grep -q 'BUILD 424242614 END' /workspaces/results/lane2/progress.txt 2>/dev/null; do sleep 20; done
for b in 435781342 424242614; do
  uv run oss-crs build-target --compose-file $C --fuzz-proj-path /workspaces/targets/libxml2-vul-$b > $L/build-$b.log 2>&1
  echo "BUILD $b END $(date -u +%s) exit=$?" >> $L/progress.txt
done
until grep -q 'LANE2 FINISHED' /workspaces/results/lane2/progress.txt 2>/dev/null; do sleep 20; done
for x in "435781342 reader" "424242614 schema"; do
  set -- $x; b=$1; h=$2
  log=$L/bug$b-run1.log
  echo "START $(date -u +%s) lane=lane4 bug=$b harness=$h run=1" > $log
  uv run oss-crs run --compose-file $C --fuzz-proj-path /workspaces/targets/libxml2-vul-$b --target-harness $h --timeout 900 >> $log 2>&1
  echo "END $(date -u +%s)" >> $log
  echo "lane4 bug $b run 1 done: $(grep -E 'POVs:|Seeds:|Bug Candidates:' $log | tr -s ' ' | tr '\n' ' ')" >> $L/progress.txt
done
echo "LANE4 FINISHED $(date -u +%s)" >> $L/progress.txt
