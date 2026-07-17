#!/usr/bin/env bash
set -euo pipefail
ROOT=$(cd "$(dirname "$0")/.." && pwd)

sh -n "$ROOT/files/etc/init.d/xray-lite"
sh -n "$ROOT/files/etc/uci-defaults/90-xray-lite"
sh -n "$ROOT/files/usr/share/xray-lite/firewall.sh"
sh -n "$ROOT/files/www/cgi-bin/xray-lite-api"
bash -n "$ROOT/scripts/build.sh"

grep -q 'cron:' "$ROOT/.github/workflows/build-firmware.yml" && {
  echo "Scheduled builds are intentionally disabled during the experimental phase" >&2
  exit 1
} || true

grep -q 'Passwall2' "$ROOT/scripts/build.sh" && {
  echo "Passwall2 unexpectedly referenced by the new build" >&2
  exit 1
} || true

grep -q 'transport/internet/splithttp' "$ROOT/xray-lite/all.go"
grep -q 'transport/internet/websocket' "$ROOT/xray-lite/all.go"
if grep -q 'transport/internet/reality' "$ROOT/xray-lite/all.go"; then
  echo "REALITY unexpectedly included in the reduced Xray registration" >&2
  exit 1
fi
grep -q 'VLESS + TLS' "$ROOT/files/www/xray-lite/index.html"
grep -q '/xray-lite/' \
  "$ROOT/files/www/luci-static/resources/view/status/include/05_xray_lite.js"

echo "Static tests passed."
