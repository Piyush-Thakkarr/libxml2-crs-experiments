#!/bin/bash
# crs-llmseed: crs-libfuzzer plus three changes.
#  1. The OSS-Fuzz seed corpus zip is unpacked into the corpus (crs-libfuzzer skips it).
#  2. Before fuzzing, Claude Code reads the harness and project source and writes seeds
#     in the harness's input format. This time counts against the run's time limit.
#  3. libFuzzer starts only after the seeds are in the corpus folder.
# Everything else (libFuzzer flags, submit dirs) is the same as crs-libfuzzer.
set -eu

HARNESS_NAME="${1:-$OSS_CRS_TARGET_HARNESS}"
CORPUS_OUT="/artifacts/corpus"
POV_OUT="/artifacts/povs"
LOG_DIR="${OSS_CRS_LOG_DIR:-/work}"
mkdir -p "$CORPUS_OUT" "$POV_OUT" "$LOG_DIR" /work/llm_seeds
STAGE_LOG="$LOG_DIR/llmseed.log"
log() { echo "[crs-llmseed] $(date -u +%s) $*" | tee -a "$STAGE_LOG"; }

libCRS download-build-output build /out
libCRS download-build-output src /work/src
libCRS register-submit-dir pov "$POV_OUT"
libCRS register-submit-dir seed "$CORPUS_OUT"
log "harness=$HARNESS_NAME"

# 1. OSS-Fuzz seed corpus, folder or zip
SEED_CORPUS="/out/${HARNESS_NAME}_seed_corpus"
if [ -d "$SEED_CORPUS" ]; then
  cp -r "$SEED_CORPUS"/* "$CORPUS_OUT"/ 2>/dev/null || true
elif [ -f "$SEED_CORPUS.zip" ]; then
  python3 -c "import sys,zipfile,os
z=zipfile.ZipFile(sys.argv[1]); n=0
for i in z.infolist():
    if i.is_dir(): continue
    open(os.path.join(sys.argv[2],'oss_%05d'%n),'wb').write(z.read(i)); n+=1" "$SEED_CORPUS.zip" "$CORPUS_OUT"
fi
log "own seeds in corpus: $(ls "$CORPUS_OUT" | wc -l)"

# 2. LLM written seeds
if [ -n "${CLAUDE_CODE_OAUTH_TOKEN:-}${ANTHROPIC_API_KEY:-}" ]; then
  sed -e "s/HARNESS_NAME/$HARNESS_NAME/g" -e "s/SEED_COUNT/${LLM_SEED_COUNT:-40}/g" \
    /usr/local/share/llm_seed_prompt.txt > /work/prompt.txt
  log "llm start"
  ( cd /work && timeout "${LLM_SEED_TIMEOUT:-420}" claude -p "$(cat /work/prompt.txt)" \
      --model "${LLM_SEED_MODEL:-opus}" \
      --allowedTools 'Read,Write,Glob,Grep,Bash(python3:*),Bash(ls:*)' \
      --output-format json > "$LOG_DIR/llm.json" 2> "$LOG_DIR/llm.err" ) || log "llm exit $?"
  cp /work/gen.py "$LOG_DIR/" 2>/dev/null || true
  n=0
  for f in /work/llm_seeds/*; do
    [ -f "$f" ] || continue
    cp "$f" "$CORPUS_OUT/llm_$(printf %03d $n)"; n=$((n+1))
  done
  log "llm seeds added: $n"
else
  log "no LLM credentials, skipping LLM seeds"
fi

# 3. share the corpus with other CRSs only now that it is filled
libCRS register-fetch-dir seed "$CORPUS_OUT" &

FORK_JOBS="${FORK_JOBS:-$(nproc)}"
STDOUT_LOG="$LOG_DIR/stdout.log"
STDERR_LOG="$LOG_DIR/stderr.log"
log "libfuzzer start, corpus=$(ls "$CORPUS_OUT" | wc -l) fork=$FORK_JOBS"
"/out/${HARNESS_NAME}" \
    "$CORPUS_OUT" \
    -artifact_prefix="${POV_OUT}/" \
    -fork="$FORK_JOBS" \
    -ignore_crashes=1 \
    -ignore_timeouts=1 \
    -ignore_ooms=1 \
    -detect_leaks=0 \
    -close_fd_mask=3 \
    -reload=1 \
    >>"$STDOUT_LOG" 2>>"$STDERR_LOG" || true
