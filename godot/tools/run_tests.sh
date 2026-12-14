#!/bin/bash
# Test runner for Slime Chronicles / Marrowborn (Godot 4.7).
#
# Usage: tools/run_tests.sh [--quick] [--live]
#   --live    also run the windowed smoke test (needs a display)
#   --quick   skip the slow legacy tests (test_combat, test_story)
#
# Exits 0 only if every check passed.
# Requires: bash 3.2 compatible (no associative arrays, no mapfile).

set -u

# ---------------------------------------------------------------- setup ----

cd "$(dirname "$0")/.." || exit 1

QUICK=0
LIVE=0
for arg in "$@"; do
  case "$arg" in
    --live)
      LIVE=1
      ;;
    --quick)
      QUICK=1
      ;;
    -h|--help)
      echo "Usage: tools/run_tests.sh [--quick]"
      exit 0
      ;;
    *)
      echo "Unknown argument: $arg" >&2
      echo "Usage: tools/run_tests.sh [--quick]" >&2
      exit 2
      ;;
  esac
done

GODOT="${GODOT:-godot}"
LOG_ROOT="${TMPDIR:-/tmp}/marrowborn-tests"
mkdir -p "$LOG_ROOT" || exit 1

REAL_DATA="$HOME/Library/Application Support/Godot/app_userdata/Slime Chronicles"

# Problems that make a test fail. Note: deliberately does NOT match a bare
# "ERROR:", so diagnostics like "ObjectDB instances were leaked" or
# "resources still in use at exit" are ignored.
PROBLEM_RE='WATCHDOG|SCRIPT ERROR|Parse Error|^T FAIL|^C FAIL|failures: [1-9]|failures=[1-9]|ok=false|complete=false'

PASSED=0
FAILED=0
FAILED_NAMES=""

# ------------------------------------------------------------- helpers ----

if command -v perl >/dev/null 2>&1; then
  now() { perl -MTime::HiRes=time -e 'printf "%.3f\n", time'; }
else
  now() { printf '%s\n' "$SECONDS"; }
fi

elapsed() {
  awk -v a="$1" -v b="$2" 'BEGIN { printf "%.2f", (b - a) }'
}

print_problems() {
  # $1 = log file; prints up to 15 matching problem lines.
  local log="$1" out
  out=$(grep -nE "$PROBLEM_RE" "$log" 2>/dev/null | head -n 15)
  if [ -n "$out" ]; then
    printf '%s\n' "$out" | sed 's/^/    | /'
  fi
}

record_pass() {
  PASSED=$((PASSED + 1))
}

record_fail() {
  FAILED=$((FAILED + 1))
  FAILED_NAMES="$FAILED_NAMES $1"
}

# Real-save fingerprint: md5 of save.json (or "absent") + ls -l of saves/.
fingerprint() {
  local save="absent" listing=""
  if [ -f "$REAL_DATA/save.json" ]; then
    save=$(md5 -q "$REAL_DATA/save.json" 2>/dev/null) || save="unreadable"
  fi
  if [ -d "$REAL_DATA/saves" ]; then
    listing=$(ls -l "$REAL_DATA/saves" 2>/dev/null)
  fi
  printf 'save.json: %s\nsaves/:\n%s\n' "$save" "$listing"
}

# ------------------------------------------------- step 0: real-save guard --

FINGERPRINT_BEFORE=$(fingerprint)

# ------------------------------------------------------- step 1: defs ------

run_defs_check() {
  # $1 = name, $2 = "zero" (must exit 0) or "nonzero" (must exit non-zero)
  local name="$1" expect="$2" t0 t1 rc log
  shift 2
  log="$LOG_ROOT/$name.log"
  t0=$(now)
  "$@" >"$log" 2>&1
  rc=$?
  t1=$(now)

  if [ "$expect" = "zero" ] && [ "$rc" -eq 0 ]; then
    printf 'PASS %s (%ss)\n' "$name" "$(elapsed "$t0" "$t1")"
    record_pass
  elif [ "$expect" = "nonzero" ] && [ "$rc" -ne 0 ]; then
    printf 'PASS %s (%ss)\n' "$name" "$(elapsed "$t0" "$t1")"
    record_pass
  else
    printf 'FAIL %s (%ss) -> %s\n' "$name" "$(elapsed "$t0" "$t1")" "$log"
    printf '    expected exit %s, got %s\n' \
      "$([ "$expect" = "zero" ] && echo 0 || echo 'non-zero')" "$rc"
    print_problems "$log"
    record_fail "$name"
  fi
}

if command -v node >/dev/null 2>&1; then
  run_defs_check defs_build zero \
    node defs-src/build.mjs --check
  run_defs_check defs_broken_fixture nonzero \
    node defs-src/build.mjs --src defs-src/fixtures/broken --check
else
  printf 'FAIL defs_build (0s) -> node not found\n'
  record_fail defs_build
  printf 'FAIL defs_broken_fixture (0s) -> node not found\n'
  record_fail defs_broken_fixture
fi

# ------------------------------------------------- step 2: godot tests -----

run_godot_test() {
  # $1 = test scene name (without .tscn); remaining args are extra scene args.
  local name="$1" t0 t1 rc log
  shift
  log="$LOG_ROOT/$name.log"
  t0=$(now)
  # Watchdog: a script that fails to parse never calls quit(), so cap each run.
  "$GODOT" --headless "res://tools/$name.tscn" "$@" >"$log" 2>&1 &
  local pid=$!
  ( sleep "${TEST_TIMEOUT:-600}"; kill "$pid" 2>/dev/null && echo "WATCHDOG: killed after ${TEST_TIMEOUT:-600}s" >>"$log" ) &
  local watcher=$!
  wait "$pid"
  rc=$?
  kill "$watcher" 2>/dev/null
  wait "$watcher" 2>/dev/null
  t1=$(now)

  if [ "$rc" -ne 0 ]; then
    printf 'FAIL %s (%ss) -> %s\n' "$name" "$(elapsed "$t0" "$t1")" "$log"
    printf '    exit code %s\n' "$rc"
    print_problems "$log"
    record_fail "$name"
    return
  fi

  if grep -qE "$PROBLEM_RE" "$log" 2>/dev/null; then
    printf 'FAIL %s (%ss) -> %s\n' "$name" "$(elapsed "$t0" "$t1")" "$log"
    print_problems "$log"
    record_fail "$name"
    return
  fi

  printf 'PASS %s (%ss)\n' "$name" "$(elapsed "$t0" "$t1")"
  record_pass
}

run_godot_test compile
run_godot_test test_defs
run_godot_test test_sim
run_godot_test test_saves
run_godot_test test_assets
run_godot_test test_items
run_godot_test test_citizens
run_godot_test test_citizens_lod
run_godot_test test_jobs
run_godot_test test_forestry
run_godot_test test_timber
run_godot_test test_construction
run_godot_test test_agriculture
run_godot_test test_knowledge_irrigation
run_godot_test test_nav
run_godot_test test_save
run_godot_test test_aquabolt
run_godot_test test_pad
run_godot_test test_time
run_godot_test test_forage
run_godot_test test_alive
run_godot_test test_trees
run_godot_test test_save_progress
run_godot_test test_hall_build
run_godot_test test_village
run_godot_test test_npc_life
run_godot_test test_intro
run_godot_test test_immersion

if [ "$QUICK" -eq 1 ]; then
  printf 'SKIP test_combat (--quick)\n'
  printf 'SKIP test_story (--quick)\n'
else
  run_godot_test test_combat
  run_godot_test test_story -- spare
fi

# Windowed smoke test (real renderer): new game, sim realtime, save + continue, perf.
if [ "$LIVE" -eq 1 ]; then
  name=test_live; log="$LOG_ROOT/$name.log"; t0=$(now)
  "$GODOT" "res://tools/test_live.tscn" --resolution 1280x720 -- "$LOG_ROOT/live" >"$log" 2>&1
  rc=$?; t1=$(now)
  if [ "$rc" -ne 0 ] || grep -qE "$PROBLEM_RE" "$log"; then
    printf 'FAIL %s (%ss) -> %s\n' "$name" "$(elapsed "$t0" "$t1")" "$log"; print_problems "$log"; record_fail "$name"
  else
    printf 'PASS %s (%ss)  %s\n' "$name" "$(elapsed "$t0" "$t1")" "$(grep '^PERF' "$log")"; record_pass
  fi
fi

# ---------------------------------------------- step 3: real-save guard ----

FINGERPRINT_AFTER=$(fingerprint)

if [ "$FINGERPRINT_BEFORE" != "$FINGERPRINT_AFTER" ]; then
  printf 'FAIL real_save_guard\n'
  printf '    the real user data folder changed during the test run:\n'
  printf '    %s\n' "$REAL_DATA"
  record_fail real_save_guard
else
  printf 'PASS real_save_guard\n'
  record_pass
fi

# --------------------------------------------------------------- summary ---

printf '\n%s passed, %s failed\n' "$PASSED" "$FAILED"

if [ "$FAILED" -ne 0 ]; then
  printf 'failed:%s\n' "$FAILED_NAMES"
  printf 'logs: %s\n' "$LOG_ROOT"
  exit 1
fi

exit 0
