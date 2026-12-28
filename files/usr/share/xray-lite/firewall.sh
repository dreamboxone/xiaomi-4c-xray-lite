#!/bin/sh

case "${1:-}" in
	start)
		# Replace the table in a single nftables transaction. "add table" is
		# idempotent and ensures the following delete has a table to remove.
		nft -f - <<'EOF'
add table inet xray_lite
delete table inet xray_lite
table inet xray_lite {
	chain prerouting {
		type nat hook prerouting priority -105; policy accept;
		iifname != "br-lan" return
		meta nfproto != ipv4 return
		fib daddr type local return
		ip daddr {
			0.0.0.0/8, 10.0.0.0/8, 100.64.0.0/10, 127.0.0.0/8,
			169.254.0.0/16, 172.16.0.0/12, 192.168.0.0/16,
			224.0.0.0/4, 240.0.0.0/4
		} return
		udp dport 53 redirect to :1053
		tcp dport 53 redirect to :1053
		meta l4proto tcp redirect to :12345
	}

	chain forward {
		type filter hook forward priority -5; policy accept;
		iifname "br-lan" meta nfproto ipv6 reject with icmpx type admin-prohibited
		iifname "br-lan" udp dport 443 reject
	}
}
EOF
		;;
	stop)
		nft delete table inet xray_lite 2>/dev/null || ! nft list table inet xray_lite >/dev/null 2>&1
		;;
	*)
		exit 2
		;;
esac
