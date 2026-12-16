#!/usr/bin/env bash
# Lane 2: crs-bug-finding-claude-code on both bugs, 15 minutes each.
# Prepare and build overlap with the controlled schema runs (they affect both of
# those runs the same way); the lane 2 runs themselves start only after those finish.
set -u
export PATH="$HOME/.local/bin:$PATH"
cd /workspaces/oss-crs
set -a; . ./.env; set +a
C=./example/crs-bug-finding-claude-code/my-oauth.yaml
L=/workspaces/results/lane2
mkdir -p $L
until grep -q 'name=own_plus_llm' /workspaces/results/direct/progress.txt 2>/dev/null; do sleep 20; done
echo "PREPARE START $(date -u +%s)" >> $L/progress.txt
uv run oss-crs prepare --compose-file $C > $L/prepare.log 2>&1; echo "PREPARE END $(date -u +%s) exit=$?" >> $L/progress.txt
for b in 435781342 424242614; do
  uv run oss-crs build-target --compose-file $C --fuzz-proj-path /workspaces/targets/libxml2-vul-$b > $L/build-$b.log 2>&1
  echo "BUILD $b END $(date -u +%s) exit=$?" >> $L/progress.txt
done
until grep -q 'DIRECT FINISHED' /workspaces/results/direct/progress.txt; do sleep 20; done
for x in "435781342 reader" "424242614 schema"; do
  set -- $x; b=$1; h=$2
  log=$L/bug$b-run1.log
  echo "START $(date -u +%s) lane=lane2 bug=$b harness=$h run=1" > $log
  uv run oss-crs run --compose-file $C --fuzz-proj-path /workspaces/targets/libxml2-vul-$b --target-harness $h --timeout 900 >> $log 2>&1
  echo "END $(date -u +%s)" >> $log
  echo "lane2 bug $b run 1 done: $(grep -E 'POVs:|Seeds:|Bug Candidates:' $log | tr -s ' ' | tr '\n' ' ')" >> $L/progress.txt
done
echo "LANE2 FINISHED $(date -u +%s)" >> $L/progress.txt
