#!/usr/bin/env sh
set -eu

DATA_DIR="${1:-}"
STATE_DIR="${2:-}"

if [ -n "$DATA_DIR" ] && [ -d "$DATA_DIR" ]; then
  for f in "$DATA_DIR"/*.json; do
    [ -f "$f" ] || continue
    printf '__QS_DATA__:%s\n' "$(basename "$f")"
    cat "$f"
    printf '\n'
  done
fi

if [ -n "$STATE_DIR" ] && [ -d "$STATE_DIR" ]; then
  for f in "$STATE_DIR"/*.json; do
    [ -f "$f" ] || continue
    base=$(basename "$f")
    [ "$base" = "launcher-usage.json" ] && continue
    printf '__QS_STATE__:%s\n' "$base"
    cat "$f"
    printf '\n'
  done
fi
