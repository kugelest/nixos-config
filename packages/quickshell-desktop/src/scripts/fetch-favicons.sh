#!/usr/bin/env sh
set -eu

CACHE_DIR="${1:-}"
[ -n "$CACHE_DIR" ] || exit 1
shift

mkdir -p "$CACHE_DIR"

while [ "$#" -ge 2 ]; do
  id="$1"
  url="$2"
  shift 2

  case "$id" in
    ""|*/*|.|..)
      continue
      ;;
  esac

  target="$CACHE_DIR/$id"

  if [ -s "$target" ]; then
    printf '%s\n' "$id"
    continue
  fi

  [ -n "$url" ] || continue
  command -v curl >/dev/null 2>&1 || continue

  tmp="$target.tmp.$$"
  ctype=$(
    curl -fsSL \
      --connect-timeout 3 \
      --max-time 6 \
      --get \
      --data "sz=64" \
      --data-urlencode "domain_url=$url" \
      -w '%{content_type}' \
      -o "$tmp" \
      "https://www.google.com/s2/favicons" 2>/dev/null || true
  )

  case "$ctype" in
    [Ii][Mm][Aa][Gg][Ee]/*)
      if [ -s "$tmp" ]; then
        mv -f "$tmp" "$target"
        printf '%s\n' "$id"
        continue
      fi
      ;;
  esac

  rm -f "$tmp"
done
