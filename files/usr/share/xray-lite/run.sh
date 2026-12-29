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
	if [ -n "$child" ]; then
		kill "$child" 2>/dev/null || true
		for _ in 1 2 3; do
			kill -0 "$child" 2>/dev/null || break
			sleep 1
		done
		# A stalled shutdown must not leave the old core holding the ports.
		if [ "$(awk '/^PPid:/ {print $2}' "/proc/$child/status" 2>/dev/null)" = "$$" ]; then
			kill -KILL "$child" 2>/dev/null || true
		fi
		wait "$child" 2>/dev/null || true
	fi
	"$firewall" stop || logger -t xray-lite "Could not remove redirect rules"
	rm -f "$worker/listening" "$worker/ready"
	rmdir "$worker"
}
trap cleanup EXIT
trap 'exit 0' INT TERM

/usr/bin/xray run -config /etc/xray-lite/config.json -ready "$worker/listening" 8>&- &
child=$!
elapsed=0
while [ "$elapsed" -lt 60 ]; do
	[ -f "$worker/listening" ] && break
	kill -0 "$child" 2>/dev/null || exit 1
	sleep 1
	elapsed=$((elapsed + 1))
done
[ -f "$worker/listening" ] && kill -0 "$child" 2>/dev/null || exit 1
"$firewall" start
printf '%s\n' "$child" > "$worker/ready"
mv "$worker/ready" "$state/ready"
status=0
wait "$child" || status=$?
child=''
exit "$status"
