#!/bin/bash
# Rebuilds the libxml2 fuzzers at one commit using the OSS-Fuzz compile script
# inside the pinned project image, then replays crash inputs.
# usage: check_fix.sh <project image> <libxml2 commit> <crash file or folder> <harness>
# example:
#   check_fix.sh libxml2-vul-435781342:TAG 152fbb60a9e16cce502ce541f0fa63b2097d9a12 povs/435781342 reader
#   check_fix.sh libxml2-vul-435781342:TAG 152fbb60a9e16cce502ce541f0fa63b2097d9a12~1 povs/435781342 reader
set -euo pipefail
img=$1; commit=$2; pov=$3; h=$4
if [ -d "$pov" ]; then povdir=$(cd "$pov" && pwd); files='/pov/*'
else povdir=$(cd "$(dirname "$pov")" && pwd); files="/pov/$(basename "$pov")"; fi
docker run --rm --cpus 2 -e SANITIZER=address -e FUZZING_ENGINE=libfuzzer \
  -e FUZZING_LANGUAGE=c++ -e ARCHITECTURE=x86_64 \
  -v "$povdir":/pov:ro "$img" bash -c "
    git checkout -q $commit && git log -1 --format='AT: %h %s' &&
    compile > /tmp/c.log 2>&1; echo COMPILE_EXIT=\$?;
    for f in $files; do echo \"INPUT: \$(basename \$f)\";
      /out/$h \$f 2>&1 | grep -E 'ERROR: AddressSanitizer|Unexpected internal|Executed' | head -3; done"
