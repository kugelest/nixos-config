#!/usr/bin/env sh
set -eu

cmd="${1:-list}"
shift || true

strip_ansi() {
  sed -E 's/\x1B\[[0-9;?]*[ -/]*[@-~]//g; s/\r//g'
}

emit_list() {
  if ! command -v bluetoothctl >/dev/null 2>&1; then
    printf 'STATE\tunavailable\n'
    return 0
  fi

  show_out=$(timeout 2 bluetoothctl show 2>/dev/null | strip_ansi || true)
  if [ -z "$show_out" ] || printf '%s\n' "$show_out" | grep -qi 'No default controller'; then
    printf 'STATE\tunavailable\n'
    return 0
  fi

  powered=$(printf '%s\n' "$show_out" | awk -F ': ' '/^[[:space:]]*Powered:/ { print tolower($2); exit }')
  if [ "$powered" != "yes" ]; then
    printf 'STATE\tdisabled\n'
    return 0
  fi

  printf 'STATE\tenabled\n'

  devices_out=$(timeout 2 bluetoothctl devices 2>/dev/null | strip_ansi || true)
  [ -n "$devices_out" ] || return 0

  printf '%s\n' "$devices_out" | while IFS= read -r line; do
    case "$line" in
      Device\ *)
        rest=${line#Device }
        mac=${rest%% *}
        fallback_name=${rest#* }
        [ -n "$mac" ] || continue

        info_out=$(timeout 2 bluetoothctl info "$mac" 2>/dev/null | strip_ansi || true)
        printf '%s\n' "$info_out" | awk -v mac="$mac" -v fallback="$fallback_name" '
          BEGIN {
            connected = 0
            paired = 0
            battery = ""
            icon = ""
            alias_name = ""
            dev_name = ""
          }
          /^[[:space:]]*Alias:[[:space:]]*/ {
            val = $0; sub(/^[[:space:]]*Alias:[[:space:]]*/, "", val); alias_name = val; next
          }
          /^[[:space:]]*Name:[[:space:]]*/ {
            val = $0; sub(/^[[:space:]]*Name:[[:space:]]*/, "", val); dev_name = val; next
          }
          /^[[:space:]]*Connected:[[:space:]]*yes/ { connected = 1; next }
          /^[[:space:]]*Paired:[[:space:]]*yes/ { paired = 1; next }
          /^[[:space:]]*Icon:[[:space:]]*/ {
            val = $0; sub(/^[[:space:]]*Icon:[[:space:]]*/, "", val); icon = val; next
          }
          /^[[:space:]]*Battery Percentage:/ {
            if (match($0, /\([0-9]+\)/)) {
              battery = substr($0, RSTART + 1, RLENGTH - 2)
            }
            next
          }
          END {
            name = alias_name
            if (name == "") name = dev_name
            if (name == "") name = fallback
            if (name == "") name = mac
            gsub(/[\t\r\n]/, " ", name)
            gsub(/[\t\r\n]/, " ", icon)
            printf "DEV\t%d\t%d\t%s\t%s\t%s\t%s\n", connected, paired, battery, icon, mac, name
          }
        '
        ;;
    esac
  done
}

case "$cmd" in
  list)
    emit_list
    ;;
  scan)
    if command -v bluetoothctl >/dev/null 2>&1; then
      timeout 7 bluetoothctl --timeout 6 scan on >/dev/null 2>&1 || true
    fi
    emit_list
    ;;
  toggle)
    target="${1:-on}"
    if err=$(timeout 4 bluetoothctl power "$target" 2>&1 | strip_ansi); then
      if [ "$target" = "on" ]; then
        sleep 0.4
      fi
      printf 'OK\tBluetooth turned %s\n' "$target"
    else
      err_clean=$(printf '%s' "$err" | tr '\t\r\n' '   ' | sed 's/  */ /g; s/^ //; s/ $//')
      printf 'ERR\t%s\n' "${err_clean:-Failed to toggle Bluetooth}"
    fi
    ;;
  connect)
    mac="${1:-}"
    if [ -z "$mac" ]; then
      printf 'ERR\tMissing device address\n'
      exit 0
    fi
    info_out=$(timeout 2 bluetoothctl info "$mac" 2>/dev/null | strip_ansi || true)
    if ! printf '%s\n' "$info_out" | grep -q 'Paired: yes'; then
      timeout 15 bluetoothctl pair "$mac" >/dev/null 2>&1 || true
      timeout 4 bluetoothctl trust "$mac" >/dev/null 2>&1 || true
    fi
    if err=$(timeout 12 bluetoothctl connect "$mac" 2>&1 | strip_ansi); then
      printf 'OK\tConnected\n'
    else
      err_clean=$(printf '%s' "$err" | tr '\t\r\n' '   ' | sed 's/  */ /g; s/^ //; s/ $//')
      printf 'ERR\t%s\n' "${err_clean:-Failed to connect}"
    fi
    ;;
  disconnect)
    mac="${1:-}"
    if [ -z "$mac" ]; then
      printf 'ERR\tMissing device address\n'
      exit 0
    fi
    if err=$(timeout 8 bluetoothctl disconnect "$mac" 2>&1 | strip_ansi); then
      printf 'OK\tDisconnected\n'
    else
      err_clean=$(printf '%s' "$err" | tr '\t\r\n' '   ' | sed 's/  */ /g; s/^ //; s/ $//')
      printf 'ERR\t%s\n' "${err_clean:-Failed to disconnect}"
    fi
    ;;
  *)
    printf 'ERR\tUnknown command\n'
    ;;
esac
