#!/usr/bin/env sh
set -eu

URL="${1:-}"
MATCH_HOST="${2:-}"

[ -n "$URL" ] || exit 1

if [ -z "$MATCH_HOST" ]; then
  MATCH_HOST=$(printf '%s' "$URL" | sed -E 's#^[a-zA-Z0-9+.-]+://([^/:?#]+).*#\1#; s#^www\.##' | tr '[:upper:]' '[:lower:]')
fi

detect_browser_hint() {
  desktop=""
  if command -v xdg-settings >/dev/null 2>&1; then
    desktop=$(xdg-settings get default-web-browser 2>/dev/null || true)
  fi
  if [ -z "$desktop" ] && command -v xdg-mime >/dev/null 2>&1; then
    desktop=$(xdg-mime query default x-scheme-handler/https 2>/dev/null || true)
  fi
  hint=$(printf '%s' "${desktop%.desktop}" | tr '[:upper:]' '[:lower:]')
  if [ -z "$hint" ] && [ -n "${BROWSER:-}" ]; then
    hint=$(basename "$BROWSER" | tr '[:upper:]' '[:lower:]')
  fi
  printf '%s' "$hint"
}

browser_class_regex() {
  case "$1" in
    *firefox*|*librewolf*|*zen*)
      printf '%s' '^(firefox|org[.]mozilla[.]firefox|librewolf|zen)'
      ;;
    *chromium*|*chrome*|*brave*|*vivaldi*)
      printf '%s' '^(chromium|google-chrome|brave-browser|vivaldi)'
      ;;
    *)
      printf '%s' "$1"
      ;;
  esac
}

lua_escape() {
  printf '%s' "$1" | sed 's/\\/\\\\/g; s/"/\\"/g'
}

focus_browser() {
  command -v hyprctl >/dev/null 2>&1 || return 0

  browser_hint=$(detect_browser_hint)
  [ -n "$browser_hint" ] || return 0
  class_re=$(browser_class_regex "$browser_hint")

  # Find the most recently focused mapped browser window (address + workspace name)
  win_info=$(
    hyprctl clients 2>/dev/null | awk -v re="$class_re" '
      function flush_win() {
        if (addr != "" && mapped == 1 && (tolower(cls) ~ re || tolower(icls) ~ re)) {
          if (best_addr == "" || fhist < best_fhist) {
            best_addr = addr
            best_ws = ws
            best_fhist = fhist
          }
        }
      }
      /^Window [0-9a-fA-F]+/ {
        flush_win()
        addr = "0x" $2
        mapped = 0
        ws = ""
        cls = ""
        icls = ""
        fhist = 999999
        next
      }
      /^[[:space:]]*mapped:[[:space:]]*/ {
        val = $0
        sub(/^[[:space:]]*mapped:[[:space:]]*/, "", val)
        mapped = val + 0
        next
      }
      /^[[:space:]]*workspace:[[:space:]]*/ {
        if (match($0, /\([^)]+\)/)) {
          ws = substr($0, RSTART + 1, RLENGTH - 2)
        }
        next
      }
      /^[[:space:]]*class:[[:space:]]*/ {
        cls = $0
        sub(/^[[:space:]]*class:[[:space:]]*/, "", cls)
        next
      }
      /^[[:space:]]*initialClass:[[:space:]]*/ {
        icls = $0
        sub(/^[[:space:]]*initialClass:[[:space:]]*/, "", icls)
        next
      }
      /^[[:space:]]*focusHistoryID:[[:space:]]*/ {
        val = $0
        sub(/^[[:space:]]*focusHistoryID:[[:space:]]*/, "", val)
        fhist = val + 0
        next
      }
      END {
        flush_win()
        if (best_addr != "") {
          printf "%s\t%s\n", best_addr, best_ws
        }
      }
    ' || true
  )

  [ -n "$win_info" ] || return 0

  addr=$(printf '%s' "$win_info" | cut -f1)
  ws_name=$(printf '%s' "$win_info" | cut -f2)

  active_addr=$(
    hyprctl activewindow 2>/dev/null | awk '
      /^Window [0-9a-fA-F]+/ {
        print "0x" $2
        exit
      }
    ' || true
  )

  active_ws=$(
    hyprctl activeworkspace 2>/dev/null | awk '
      NR == 1 {
        if (match($0, /\([^)]+\)/)) {
          print substr($0, RSTART + 1, RLENGTH - 2)
        }
        exit
      }
    ' || true
  )

  addr_lua=$(lua_escape "$addr")
  ws_lua=$(lua_escape "$ws_name")

  case "$ws_name" in
    special:*)
      special_name="${ws_name#special:}"
      special_lua=$(lua_escape "$special_name")
      hyprctl eval "local sp = hl.get_active_special_workspace(); if not sp or sp.name ~= \"${ws_lua}\" then hl.dispatch(hl.dsp.workspace.toggle_special(\"${special_lua}\")) end; hl.dispatch(hl.dsp.focus({ window = \"address:${addr_lua}\" }))" >/dev/null 2>&1 || true
      return 0
      ;;
  esac

  if [ -n "$ws_name" ] && [ "$ws_name" != "$active_ws" ]; then
    hyprctl dispatch "hl.dsp.focus({ workspace = \"${ws_lua}\" })" >/dev/null 2>&1 || true
  fi

  if [ "$addr" != "$active_addr" ]; then
    hyprctl dispatch "hl.dsp.focus({ window = \"address:${addr_lua}\" })" >/dev/null 2>&1 || true
  fi
}

# 1. If BroTab is available and a matching tab is already open, switch to it
if command -v bt >/dev/null 2>&1; then
  tab_id=$(
    timeout 2 bt list 2>/dev/null | awk -F '\t' -v target="$MATCH_HOST" '
      BEGIN { target = tolower(target) }
      NF >= 3 {
        host = tolower($3)
        sub(/^[a-z0-9+.-]+:\/\//, "", host)
        sub(/[\/:?#].*$/, "", host)
        sub(/^www\./, "", host)
        if (host == target) {
          print $1
          exit
        }
      }
    ' || true
  )

  if [ -n "$tab_id" ]; then
    timeout 2 bt activate --focused "$tab_id" >/dev/null 2>&1 || true
    focus_browser
    exit 0
  fi
fi

# 2. Otherwise open in the default browser (reuses current window when open)
if command -v xdg-open >/dev/null 2>&1; then
  xdg-open "$URL" >/dev/null 2>&1 &
elif [ -n "${BROWSER:-}" ]; then
  "$BROWSER" "$URL" >/dev/null 2>&1 &
else
  firefox "$URL" >/dev/null 2>&1 &
fi

focus_browser
