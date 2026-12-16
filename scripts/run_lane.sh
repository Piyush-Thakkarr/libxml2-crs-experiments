#!/bin/bash
# Runs crs-libfuzzer once on a pinned target and logs the result.
# usage: run_lane.sh <lane> <bug id> <harness> <run no> [seed dir]
# env:   OSS_CRS   oss-crs checkout          (default /workspaces/oss-crs)
#        TARGETS   pinned target projects    (default /workspaces/targets)
#        RESULTS   where logs go             (default /workspaces/results)
#        COMPOSE   compose file              (default configs/crs-libfuzzer-4cpu.yaml copied into oss-crs)
#        TIMEOUT   seconds per run           (default 900)
set -uo pipefail
lane=$1; bug=$2; h=$3; r=$4; sd=${5:-}
OSS_CRS=${OSS_CRS:-/workspaces/oss-crs}
TARGETS=${TARGETS:-/workspaces/targets}
RESULTS=${RESULTS:-/workspaces/results}
TIMEOUT=${TIMEOUT:-900}
COMPOSE=${COMPOSE:-$OSS_CRS/example/crs-libfuzzer/my-compose.yaml}

cd "$OSS_CRS"
mkdir -p "$RESULTS/$lane"
avail=$(df --output=avail -BG / | tail -1 | tr -dc '0-9')
if [ "$avail" -lt 2 ]; then
  echo "SKIP $lane bug $bug run $r: only ${avail}G disk free"
  exit 0
fi

log=$RESULTS/$lane/bug$bug-run$r.log
echo "START $(date -u +%s) lane=$lane bug=$bug harness=$h run=$r" > "$log"
extra=()
[ -n "$sd" ] && extra=(--seed-dir "$sd")
uv run oss-crs run --compose-file "$COMPOSE" \
  --fuzz-proj-path "$TARGETS/libxml2-vul-$bug" \
  --target-harness "$h" --timeout "$TIMEOUT" "${extra[@]}" >> "$log" 2>&1
echo "END $(date -u +%s)" >> "$log"
echo "$lane bug $bug run $r done: $(grep -E 'POVs:|Seeds:|Bug Candidates:' "$log" | tr -s ' ' | tr '\n' ' ')"
