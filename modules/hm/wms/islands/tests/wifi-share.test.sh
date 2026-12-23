#!/usr/bin/env bash
# The Wi-Fi share codes, read back as a phone would: islands-wifi-share runs
# against a made-up network, and the outline it hands the shell is decoded.
# Run by `nix flake check` (islands-wifi-share), or by hand from the islands
# directory with qrtool and jq on PATH: bash tests/wifi-share.test.sh
set -euo pipefail

stubs=$(mktemp -d)
trap 'rm -rf "$stubs"' EXIT
cat >"$stubs/nmcli" <<'STUB'
#!/bin/sh
case "$*" in
*GENERAL.CON-UUID*) echo made-up ;;
*wireless-security.psk*) printf '%s\n' "$PSK" ;;
*) printf '%s\n' "$SSID" "$HIDDEN" ${KEY:+"$KEY"} ;;
esac
STUB
chmod +x "$stubs/nmcli"

failed=0

# share SSID HIDDEN KEY-MGMT PSK
share() {
  SSID=$1 HIDDEN=$2 KEY=$3 PSK=$4 PATH="$stubs:$PATH" \
    bash -euo pipefail islands-wifi-share show wlan0
}

same() {
  if [[ $2 != "$3" ]]; then
    printf 'FAIL %s\n  expected %s\n  got      %s\n' "$1" "$2" "$3"
    failed=1
  fi
}

# reads WHAT EXPECTED share-arguments...
reads() {
  local what=$1 expected=$2 answer size
  shift 2
  answer=$(share "$@")
  size=$(jq .size <<<"$answer")
  same "$what" "$expected" "$(jq -r --argjson size "$size" \
    '"<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"\($size * 8)\" height=\"\($size * 8)\" viewBox=\"0 0 \($size) \($size)\"><path fill=\"#fff\" d=\"M0 0h\($size)v\($size)H0z\"/><path d=\"\(.code)\"/></svg>"' \
    <<<"$answer" | qrtool decode --type svg)"
  same "$what: name" "$1" "$(jq -r .name <<<"$answer")"
  same "$what: password" "$4" "$(jq -r .password <<<"$answer")"
}

refuses() {
  local what=$1
  shift
  same "$what" '["problem"]' "$(share "$@" | jq -c keys)"
}

reads "WPA2" 'WIFI:T:WPA;S:Fake Net;P:not a password;;' 'Fake Net' no wpa-psk 'not a password'
reads "WPA3" 'WIFI:T:WPA;S:Fake Net;P:not a password;;' 'Fake Net' no sae 'not a password'
reads "hidden" 'WIFI:T:WPA;S:Fake Net;P:not a password;H:true;;' 'Fake Net' yes wpa-psk 'not a password'
reads "open" 'WIFI:T:nopass;S:Fake Café;;' 'Fake Café' no '' ''
reads "every special character" 'WIFI:T:WPA;S:a\\b\;c\,d\:e\"f;P:\"\:\,\;\\ $& '"'"' %s;;' \
  'a\b;c,d:e"f' no wpa-psk '":,;\ $& '"'"' %s'
reads "the longest password" "WIFI:T:WPA;S:$(printf 'n%.0s' {1..32});P:$(printf '\\;%.0s' {1..63});;" \
  "$(printf 'n%.0s' {1..32})" no wpa-psk "$(printf ';%.0s' {1..63})"
refuses "a password that can't be read" 'Fake Net' no wpa-psk ''
refuses "enterprise" 'Fake Net' no wpa-eap ''
refuses "WEP" 'Fake Net' no none ''

exit "$failed"
