#!/bin/bash
# Rebuilds the libxml2 fuzzers at one commit using the OSS-Fuzz compile script
# inside the pinned project image, then replays one crash input.
# usage: check_fix.sh <project image> <libxml2 commit> <crash file> <harness>
# example:
#   check_fix.sh libxml2-vul-435781342:TAG 152fbb60a9e16cce502ce541f0fa63b2097d9a12 povs/435781342/crash reader
#   check_fix.sh libxml2-vul-435781342:TAG 152fbb60a9e16cce502ce541f0fa63b2097d9a12~1 povs/435781342/crash reader
set -euo pipefail
img=$1; commit=$2; pov=$3; h=$4
povdir=$(cd "$(dirname "$pov")" && pwd)
docker run --rm --cpus 1 -e SANITIZER=address -e FUZZING_ENGINE=libfuzzer \
  -e FUZZING_LANGUAGE=c++ -e ARCHITECTURE=x86_64 \
  -v "$povdir":/pov:ro "$img" bash -c "
    git checkout -q $commit && git log -1 --format='AT: %h %s' &&
    compile > /tmp/c.log 2>&1; echo COMPILE_EXIT=\$?;
    /out/$h /pov/$(basename "$pov") 2>&1 | grep -E 'ERROR: AddressSanitizer|Unexpected internal|Executed' | head -5"
