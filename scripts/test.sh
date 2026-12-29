#!/usr/bin/env bash
set -euo pipefail
ROOT=$(cd "$(dirname "$0")/.." && pwd)

for script in \
	files/etc/init.d/xray-lite \
	files/etc/uci-defaults/90-xray-lite \
	files/usr/libexec/rpcd/xray-lite \
	files/usr/share/xray-lite/firewall.sh \
	files/usr/share/xray-lite/run.sh
do
	sh -n "$ROOT/$script"
done
bash -n "$ROOT/scripts/build.sh"
jq -e . "$ROOT/files/usr/share/rpcd/acl.d/xray-lite.json" >/dev/null
jq -e . "$ROOT/files/usr/share/luci/menu.d/xray-lite.json" >/dev/null
test ! -e "$ROOT/files/www/cgi-bin/xray-lite-api"

if [ "$#" -eq 0 ]; then
	echo "Static checks passed."
	exit 0
fi

BIN=$(realpath "$1")
TMP=$(mktemp -d)
PID=''
cleanup() {
	if [ -n "$PID" ]; then
		kill "$PID" 2>/dev/null || true
		wait "$PID" 2>/dev/null || true
	fi
	rm -f "$TMP/config.12345" "$TMP/listening" "$TMP/xray.log"
	rmdir "$TMP"
}
trap cleanup EXIT

BASE='vless://12345678-1234-4234-8234-123456789abc@example.com:443?security=tls'
for query in 'type=raw' 'type=ws&path=%2Fstream%3Fed%3D128' 'type=xhttp&path=%2Fstream&mode=packet-up' 'type=xhttp&mode=stream-up' 'type=xhttp&mode=stream-one'; do
	printf '{"link":"%s&%s"}\n' "$BASE" "$query" | qemu-mipsel "$BIN" prepare > "$TMP/config.12345"
	qemu-mipsel "$BIN" run -test -config "$TMP/config.12345"
	qemu-mipsel "$BIN" run -config "$TMP/config.12345" -ready "$TMP/listening" > "$TMP/xray.log" 2>&1 &
	PID=$!
	for attempt in {1..30}; do
		[ ! -f "$TMP/listening" ] || break
		kill -0 "$PID" 2>/dev/null || break
		sleep 0.1
	done
	if [ ! -f "$TMP/listening" ]; then
		cat "$TMP/xray.log" >&2
		exit 1
	fi
	kill "$PID"
	wait "$PID"
	PID=''
	rm -f "$TMP/listening"
done

printf '{"link":"%s"}\n' \
	'vless://12345678-1234-4234-8234-123456789abc@example.com:443?encryption=none&security=tls&sni=example.com&alpn=h2%2Chttp%2F1.1%2Ch3&type=xhttp&host=example.com&path=%2Fsoft98&mode=auto&extra=%7B%22scMaxEachPostBytes%22%3A%221000000%22%2C%22xPaddingBytes%22%3A%22100-1000%22%7D#443' \
	| qemu-mipsel "$BIN" prepare > "$TMP/config.12345"
qemu-mipsel "$BIN" run -test -config "$TMP/config.12345"

cat > "$TMP/config.12345" <<'JSON'
{
  "outbounds": [{
    "protocol": "vless",
    "settings": {"vnext": [{
      "address": "example.com", "port": 443,
      "users": [{"id": "12345678-1234-4234-8234-123456789abc", "encryption": "none"}]
    }]},
    "streamSettings": {"network": "websocket", "security": "tls",
      "wsSettings": {"path": "/stream"}}
  }]
}
JSON
qemu-mipsel "$BIN" run -test -config "$TMP/config.12345"

for invalid in 'allowInsecure=1' 'flow=xtls-rprx-vision' 'type=grpc' 'type=xhttp&mode=invalid' 'type=xhttp&extra=%7B%22xPaddingBytes%22%3A%221-999999%22%7D'; do
	if printf '{"link":"%s&%s"}\n' "$BASE" "$invalid" | qemu-mipsel "$BIN" prepare; then
		echo "Accepted unsupported setting: $invalid" >&2
		exit 1
	fi
done

echo "MIPS validation and listener startup passed."
