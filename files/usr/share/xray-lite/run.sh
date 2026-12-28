#!/bin/sh

set -eu
umask 077
state=/var/run/xray-lite
firewall=/usr/share/xray-lite/firewall.sh

mkdir -p "$state"
exec 8>"$state/worker.lock"
flock -x 8
rm -f "$state/ready"
"$firewall" stop
worker="$(mktemp -d "$state/worker.XXXXXX")"
child=''

cleanup() {
	rm -f "$state/ready"
	"$firewall" stop || logger -t xray-lite "Could not remove redirect rules"
	if [ -n "$child" ]; then
		kill "$child" 2>/dev/null || true
		wait "$child" 2>/dev/null || true
	fi
	rm -f "$worker/listening" "$worker/ready"
	rmdir "$worker"
}
trap cleanup EXIT
trap 'exit 0' INT TERM

/usr/bin/xray run -config /etc/xray-lite/config.json -ready "$worker/listening" 8>&- &
child=$!
for _ in 1 2 3 4 5; do
	[ -f "$worker/listening" ] && break
	kill -0 "$child" 2>/dev/null || exit 1
	sleep 1
done
[ -f "$worker/listening" ] && kill -0 "$child" 2>/dev/null || exit 1
"$firewall" start
printf '%s\n' "$child" > "$worker/ready"
mv "$worker/ready" "$state/ready"
wait "$child"
