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

focus_browser() {
  command -v hyprctl >/dev/null 2>&1 || return 0

  browser_hint=$(detect_browser_hint)
  active_class=$(
    hyprctl activewindow 2>/dev/null | awk '
      /^[[:space:]]*class:[[:space:]]*/ {
        sub(/^[[:space:]]*class:[[:space:]]*/, "")
        print tolower($0)
        exit
      }
    ' || true
  )

  case "$browser_hint" in
    *firefox*|*librewolf*|*zen*)
      case "$active_class" in
        firefox*|org.mozilla.firefox*|librewolf*|zen*) return 0 ;;
      esac
      hyprctl dispatch focuswindow "class:^(firefox|org\.mozilla\.firefox|librewolf|zen).*$" >/dev/null 2>&1 || true
      ;;
    *chromium*|*chrome*|*brave*|*vivaldi*)
      case "$active_class" in
        chromium*|google-chrome*|brave-browser*|vivaldi*) return 0 ;;
      esac
      hyprctl dispatch focuswindow "class:^(chromium|google-chrome|brave-browser|vivaldi).*$" >/dev/null 2>&1 || true
      ;;
    *)
      if [ -n "$browser_hint" ]; then
        case "$active_class" in
          *"$browser_hint"*) return 0 ;;
        esac
        hyprctl dispatch focuswindow "class:(?i)${browser_hint}" >/dev/null 2>&1 || true
      fi
      ;;
  esac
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
