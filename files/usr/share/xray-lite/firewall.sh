#!/bin/sh

TABLE=xray_lite
TCP_PORT="$(uci -q get xray-lite.main.tcp_port 2>/dev/null || echo 12345)"
DNS_PORT="$(uci -q get xray-lite.main.dns_port 2>/dev/null || echo 1053)"

stop_rules() {
	nft delete table inet "$TABLE" 2>/dev/null || true
}

start_rules() {
	stop_rules
	nft -f - <<EOF
table inet $TABLE {
	chain prerouting {
		type nat hook prerouting priority -105; policy accept;
		iifname "br-lan" udp dport 53 redirect to :$DNS_PORT
		iifname "br-lan" tcp dport 53 redirect to :$DNS_PORT
		iifname "br-lan" ip daddr {
			0.0.0.0/8,
			10.0.0.0/8,
			100.64.0.0/10,
			127.0.0.0/8,
			169.254.0.0/16,
			172.16.0.0/12,
			192.168.0.0/16,
			224.0.0.0/4,
			240.0.0.0/4
		} return
		iifname "br-lan" meta l4proto tcp redirect to :$TCP_PORT
	}

	chain forward {
		type filter hook forward priority -5; policy accept;
		iifname "br-lan" udp dport 443 reject
	}
}
EOF
}

case "${1:-}" in
	start) start_rules ;;
	stop) stop_rules ;;
	restart) start_rules ;;
	*) echo "usage: $0 {start|stop|restart}" >&2; exit 2 ;;
esac
