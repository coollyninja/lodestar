#!/usr/bin/env bash
# spawn-agent.sh — one-command agent bring-up (and respawn) for Lodestar.
#
# Validates the bus layout + the given goal file, then prints the exact
# paste-ready /goal invocation and the recommended /loop line. With --tmux it
# opens a detached tmux session running `claude` already primed with the goal.
# Respawn-after-reset is the same command — agents reconstitute from the bus.
#
# Usage:
#   bash lodestar/spawn-agent.sh <goal-file> [--tmux <session-name>]
#   OPS=ops bash lodestar/spawn-agent.sh infra          # custom ops dir
#
# <goal-file> is a path, or a name resolved under <OPS>/goals/
# (`infra` → <OPS>/goals/infra-goal-prompt.md).
#
# Loop cadence: put `LOOP_MODE: 5m` on any line of the goal file (an HTML
# comment works: `<!-- LOOP_MODE: 5m -->`) to recommend a fixed cadence;
# absent or `dynamic` → self-pacing `/loop`.
#
set -euo pipefail

OPS="${OPS:-specs/active/ops}"
ROOT="$(pwd)"

say() { printf '[spawn] %s\n' "$*"; }
die() { say "ERROR: $*" >&2; exit 1; }

# --- args ---
[ $# -ge 1 ] || die "usage: spawn-agent.sh <goal-file> [--tmux <session-name>]"
GOAL_ARG="$1"; shift
TMUX_NAME=""
while [ $# -gt 0 ]; do
  case "$1" in
    --tmux) [ $# -ge 2 ] || die "--tmux needs a session name"; TMUX_NAME="$2"; shift 2 ;;
    *) die "unknown arg: $1" ;;
  esac
done

# --- validate the bus layout (bootstrap-lodestar.sh creates it) ---
for d in "$OPS/signals" "$OPS/goals"; do
  [ -d "$d" ] || die "missing $d/ — run bootstrap-lodestar.sh first"
done
for f in "$OPS/SCRATCHPAD.md" "$OPS/BLOCKERS.md"; do
  [ -f "$f" ] || die "missing $f — run bootstrap-lodestar.sh first"
done

# --- resolve + validate the goal file ---
GOAL=""
for c in "$GOAL_ARG" "$OPS/goals/$GOAL_ARG" "$OPS/goals/$GOAL_ARG-goal-prompt.md"; do
  if [ -f "$c" ]; then GOAL="$c"; break; fi
done
[ -n "$GOAL" ] || die "goal file not found: $GOAL_ARG (also looked in $OPS/goals/)"
[ -s "$GOAL" ] || die "goal file is empty: $GOAL"

CHARS="$(wc -c < "$GOAL" | tr -d ' ')"
if [ "$CHARS" -ge 4096 ]; then
  say "WARN: goal is ${CHARS} chars — keep /goal under ~4K (trim prose, link out)"
fi
if grep -Eq '<[A-Z][A-Z_]+>' "$GOAL"; then
  say "WARN: goal still contains <PLACEHOLDERS> — fill them before spawning"
fi

# --- derive the /loop line (LOOP_MODE in the goal file; else dynamic) ---
MODE="$(awk 'match($0, /LOOP_MODE:[[:space:]]*[A-Za-z0-9]+/) {
  s = substr($0, RSTART, RLENGTH); sub(/LOOP_MODE:[[:space:]]*/, "", s);
  print s; exit }' "$GOAL")"
if [ -z "$MODE" ] || [ "$MODE" = "dynamic" ]; then
  LOOP_LINE="/loop"
  say "loop: dynamic, self-pacing (no LOOP_MODE in goal)"
else
  LOOP_LINE="/loop $MODE"
  say "loop: fixed $MODE (LOOP_MODE in goal)"
fi

say "bus OK ($OPS/); goal: $GOAL ($CHARS chars)"
printf '\n--- paste as the session /goal -----------------------------------\n'
printf '/goal '
cat "$GOAL"
printf -- '--- then start the heartbeat -------------------------------------\n'
printf '%s <sweep prompt — see lodestar/prompts/loop-prompt.md>\n\n' "$LOOP_LINE"

# --- optional: detached tmux session running claude, goal pre-sent ---
if [ -n "$TMUX_NAME" ]; then
  command -v tmux >/dev/null 2>&1 || die "--tmux: tmux not on PATH"
  CLAUDE_BIN="$(command -v claude || true)"
  [ -n "$CLAUDE_BIN" ] || die "--tmux: claude not on PATH"
  if tmux has-session -t "=$TMUX_NAME" 2>/dev/null; then
    say "tmux session exists, skipped: $TMUX_NAME (attach: tmux attach -t $TMUX_NAME)"
  else
    tmux new-session -d -s "$TMUX_NAME" -c "$ROOT" "$CLAUDE_BIN"
    sleep 3  # let claude reach its input prompt before pasting
    printf '/goal ' | cat - "$GOAL" | tmux load-buffer -b "lodestar-$TMUX_NAME" -
    tmux paste-buffer -p -d -b "lodestar-$TMUX_NAME" -t "$TMUX_NAME"
    tmux send-keys -t "$TMUX_NAME" Enter
    say "spawned: tmux session '$TMUX_NAME' running claude, /goal sent"
    say "attach and start the loop: tmux attach -t $TMUX_NAME  →  $LOOP_LINE <sweep prompt>"
  fi
fi
