#!/bin/bash
# Checks how many seeds are in the corpus folder right after each way of
# fetching them returns. No docker or fuzzer needed, only libCRS and rsync.
#
# Setup, from an oss-crs checkout at 39592dc:
#   python3 -m venv /tmp/lv && /tmp/lv/bin/pip install -e libCRS
# Run:
#   ./fetch_race_test.sh /tmp/lv/bin/libCRS [seeds] [tries]
set -u

LIBCRS="${1:?path to libCRS}"
SEEDS="${2:-300}"
TRIES="${3:-10}"

export OSS_CRS_RUN_ENV_TYPE=local
BASE=$(mktemp -d)
export OSS_CRS_FETCH_DIR="$BASE/fetch"
mkdir -p "$OSS_CRS_FETCH_DIR/seeds"
for i in $(seq 1 "$SEEDS"); do
  head -c 64 /dev/urandom > "$OSS_CRS_FETCH_DIR/seeds/seed_$i"
done

one_try() {
  dir="$BASE/corpus_$1_$2"
  mkdir -p "$dir"
  case "$1" in
    # what the crs-libfuzzer wrapper does now
    bg)    "$LIBCRS" register-fetch-dir seed "$dir" >/dev/null 2>&1 & ;;
    # same command without the &
    no_bg) "$LIBCRS" register-fetch-dir seed "$dir" >/dev/null 2>&1 ;;
    # one-shot fetch that returns when the copy is done
    fetch) "$LIBCRS" fetch seed "$dir" >/dev/null 2>&1 ;;
  esac
  ls "$dir" | wc -l
}

echo "seeds in FETCH_DIR: $SEEDS, tries per mode: $TRIES"
for mode in bg no_bg fetch; do
  counts=""
  for t in $(seq 1 "$TRIES"); do
    counts="$counts $(one_try "$mode" "$t")"
  done
  echo "$mode:$counts"
done

# stop the fetch daemons this test started
pkill -f "register-fetch-dir seed $BASE/" || true
rm -rf "$BASE"
