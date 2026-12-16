#!/usr/bin/env bash
# Waits for the main queue, then runs the controlled schema comparison:
# own seeds vs own seeds plus LLM seeds, side by side on 2 cores each, 15 minutes.
set -u
until grep -q 'ALL FINISHED' /workspaces/results/rest-progress.txt; do sleep 30; done
IMG=libxml2-vul-424242614:5e5c34236aea
OUT=/workspaces/oss-crs/.oss-crs-workdir/crs_compose/43e5a06b0d32/address/builds/179741488531rkli/crs/crs-libfuzzer/libxml2-vul-424242614_5e5c34236aea/BUILD_OUT_DIR/build
LOG=/workspaces/results/direct
CPUSET=0-1 FORK=2 MEM=5g /workspaces/run_direct.sh own $IMG $OUT schema 900 $LOG /workspaces/seeds/own-schema &
CPUSET=2-3 FORK=2 MEM=5g /workspaces/run_direct.sh own_plus_llm $IMG $OUT schema 900 $LOG /workspaces/seeds/own-schema /workspaces/seeds/llm-schema &
wait
echo "DIRECT FINISHED $(date +%s)" >> $LOG/progress.txt
