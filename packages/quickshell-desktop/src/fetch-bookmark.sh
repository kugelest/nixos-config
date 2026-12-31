#!/usr/bin/env sh
set -eu

CACHE_DIR="${1:-}"
ID="${2:-}"
URL="${3:-}"

[ -n "$CACHE_DIR" ] && [ -n "$ID" ] && [ -n "$URL" ] || exit 1

SCRIPT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
FAV_TMP=$(mktemp)
HTML_TMP=$(mktemp)
trap 'rm -f "$FAV_TMP" "$HTML_TMP"' EXIT

sh "$SCRIPT_DIR/fetch-favicons.sh" "$CACHE_DIR" "$ID" "$URL" > "$FAV_TMP" 2>/dev/null &
FAV_PID=$!

if command -v curl >/dev/null 2>&1; then
  curl -fsSL \
    --connect-timeout 2 \
    --max-time 3 \
    -r 0-32768 \
    -A "Mozilla/5.0" \
    "$URL" \
    -o "$HTML_TMP" 2>/dev/null || true
fi

wait "$FAV_PID" || true

FAV_ID=$(head -n 1 "$FAV_TMP" | tr -d '\r\n')
if [ -n "$FAV_ID" ]; then
  printf 'FAVICON:%s\n' "$FAV_ID"
fi

SITE_NAME=""
TITLE=""
if [ -s "$HTML_TMP" ]; then
  FLAT=$(tr '\n\r\t' '   ' < "$HTML_TMP" 2>/dev/null || true)

  SITE_NAME=$(
    printf '%s' "$FLAT" \
      | sed -n \
          -e 's/.*<[Mm][Ee][Tt][Aa][^>]*[Pp][Rr][Oo][Pp][Ee][Rr][Tt][Yy]=["'\'']og:site_name["'\''][^>]*[Cc][Oo][Nn][Tt][Ee][Nn][Tt]=["'\'']\([^"'\'']*\)["'\''].*/\1/p' \
          -e 's/.*<[Mm][Ee][Tt][Aa][^>]*[Cc][Oo][Nn][Tt][Ee][Nn][Tt]=["'\'']\([^"'\'']*\)["'\''][^>]*[Pp][Rr][Oo][Pp][Ee][Rr][Tt][Yy]=["'\'']og:site_name["'\''].*/\1/p' \
      | head -n 1 \
      || true
  )

  TITLE=$(
    printf '%s' "$FLAT" \
      | sed -n 's/.*<[Tt][Ii][Tt][Ll][Ee][^>]*>\([^<]*\)<\/[Tt][Ii][Tt][Ll][Ee]>.*/\1/p' \
      | head -n 1 \
      || true
  )
fi

printf 'SITE_NAME:%s\n' "$SITE_NAME"
printf 'TITLE:%s\n' "$TITLE"
