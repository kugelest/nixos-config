#!/usr/bin/env sh
set -eu

cmd="${1:-list}"
shift || true

emit_list() {
  rescan_mode="${1:-no}"

  if ! command -v nmcli >/dev/null 2>&1; then
    printf 'STATE\tunavailable\n'
    return 0
  fi

  radio=$(nmcli -t -f WIFI radio 2>/dev/null | head -n1 | tr '[:upper:]' '[:lower:]' || true)
  if [ "$radio" = "disabled" ]; then
    printf 'STATE\tdisabled\n'
    return 0
  elif [ "$radio" != "enabled" ]; then
    printf 'STATE\tunavailable\n'
    return 0
  fi

  # Check that at least one Wi-Fi device exists
  has_wifi=$(nmcli -t -f TYPE device 2>/dev/null | awk '$0 == "wifi" { found = 1; exit } END { print found + 0 }' || printf '0')
  if [ "$has_wifi" != "1" ]; then
    printf 'STATE\tunavailable\n'
    return 0
  fi

  printf 'STATE\tenabled\n'

  saved_list=$(nmcli -t -f TYPE,NAME connection show 2>/dev/null | awk -F ':' '
    $1 == "802-11-wireless" {
      name = $0
      sub(/^802-11-wireless:/, "", name)
      gsub(/\\:/, ":", name)
      gsub(/\\\\/, "\\", name)
      gsub(/[\t\r\n]/, " ", name)
      if (name != "") print name
    }
  ' || true)

  nmcli -t -f ACTIVE,SIGNAL,SECURITY,SSID device wifi list --rescan "$rescan_mode" 2>/dev/null | awk -v saved_raw="$saved_list" '
    BEGIN {
      n = split(saved_raw, arr, "\n")
      for (i = 1; i <= n; i++) {
        if (arr[i] != "") saved[arr[i]] = 1
      }
    }
    function unescape(s,    out, i, c, nextc) {
      out = ""
      for (i = 1; i <= length(s); i++) {
        c = substr(s, i, 1)
        if (c == "\\" && i < length(s)) {
          nextc = substr(s, i + 1, 1)
          out = out nextc
          i++
        } else {
          out = out c
        }
      }
      return out
    }
    {
      # Split nmcli terse line on unescaped colons into 4 fields: ACTIVE, SIGNAL, SECURITY, SSID
      line = $0
      fidx = 1
      cur = ""
      delete fields
      for (i = 1; i <= length(line); i++) {
        c = substr(line, i, 1)
        if (c == "\\" && i < length(line)) {
          cur = cur substr(line, i, 2)
          i++
        } else if (c == ":" && fidx < 4) {
          fields[fidx] = unescape(cur)
          fidx++
          cur = ""
        } else {
          cur = cur c
        }
      }
      fields[fidx] = unescape(cur)

      active = (fields[1] == "yes") ? 1 : 0
      signal = fields[2] + 0
      sec = fields[3]
      ssid = fields[4]
      gsub(/[\t\r\n]/, " ", sec)
      gsub(/[\t\r\n]/, " ", ssid)
      if (ssid == "") next

      if (!(ssid in seen)) {
        seen[ssid] = 1
        order[++count] = ssid
        best_active[ssid] = active
        best_signal[ssid] = signal
        best_sec[ssid] = sec
      } else {
        if (active && !best_active[ssid]) {
          best_active[ssid] = 1
          best_signal[ssid] = signal
          best_sec[ssid] = sec
        } else if (active == best_active[ssid] && signal > best_signal[ssid]) {
          best_signal[ssid] = signal
          best_sec[ssid] = sec
        }
      }
    }
    END {
      for (i = 1; i <= count; i++) {
        ssid = order[i]
        is_saved = (ssid in saved) ? 1 : 0
        printf "NET\t%d\t%d\t%d\t%s\t%s\n", best_active[ssid], is_saved, best_signal[ssid], best_sec[ssid], ssid
      }
    }
  '
}

case "$cmd" in
  list)
    emit_list no
    ;;
  rescan)
    emit_list yes
    ;;
  toggle)
    target="${1:-on}"
    if err=$(nmcli radio wifi "$target" 2>&1); then
      if [ "$target" = "on" ]; then
        sleep 0.5
      fi
      printf 'OK\tWi-Fi turned %s\n' "$target"
    else
      err_clean=$(printf '%s' "$err" | tr '\t\r\n' '   ' | sed 's/  */ /g; s/^ //; s/ $//')
      printf 'ERR\t%s\n' "${err_clean:-Failed to toggle Wi-Fi}"
    fi
    ;;
  connect)
    ssid="${1:-}"
    password="${2:-}"
    if [ -z "$ssid" ]; then
      printf 'ERR\tMissing network name\n'
      exit 0
    fi
    if [ -n "$password" ]; then
      if err=$(nmcli device wifi connect "$ssid" password "$password" 2>&1); then
        printf 'OK\tConnected to %s\n' "$ssid"
      else
        err_clean=$(printf '%s' "$err" | tr '\t\r\n' '   ' | sed 's/  */ /g; s/^ //; s/ $//')
        printf 'ERR\t%s\n' "${err_clean:-Failed to connect}"
      fi
    else
      if nmcli connection show id "$ssid" >/dev/null 2>&1; then
        if err=$(nmcli connection up id "$ssid" 2>&1); then
          printf 'OK\tConnected to %s\n' "$ssid"
        else
          err_clean=$(printf '%s' "$err" | tr '\t\r\n' '   ' | sed 's/  */ /g; s/^ //; s/ $//')
          printf 'ERR\t%s\n' "${err_clean:-Failed to connect}"
        fi
      else
        if err=$(nmcli device wifi connect "$ssid" 2>&1); then
          printf 'OK\tConnected to %s\n' "$ssid"
        else
          err_clean=$(printf '%s' "$err" | tr '\t\r\n' '   ' | sed 's/  */ /g; s/^ //; s/ $//')
          printf 'ERR\t%s\n' "${err_clean:-Failed to connect}"
        fi
      fi
    fi
    ;;
  disconnect)
    ssid="${1:-}"
    if [ -n "$ssid" ] && nmcli connection down id "$ssid" >/dev/null 2>&1; then
      printf 'OK\tDisconnected from %s\n' "$ssid"
      exit 0
    fi
    wifi_dev=$(nmcli -t -f DEVICE,TYPE,STATE device 2>/dev/null | awk -F ':' '$2 == "wifi" && $3 == "connected" { print $1; exit }' || true)
    if [ -n "$wifi_dev" ] && err=$(nmcli device disconnect "$wifi_dev" 2>&1); then
      printf 'OK\tDisconnected Wi-Fi\n'
    else
      printf 'ERR\tFailed to disconnect\n'
    fi
    ;;
  *)
    printf 'ERR\tUnknown command\n'
    ;;
esac
