#!/bin/sh
# sshclash pure nftables (fw4) TProxy + DNS redirect ruleset
# Uses an isolated table `inet sshclash` so OpenWrt fw4 stays untouched.

TABLE="sshclash"
FWMARK="1"
ROUTE_TABLE="100"

stop_fw() {
	nft delete table inet "$TABLE" 2>/dev/null
	while ip rule del fwmark "$FWMARK" table "$ROUTE_TABLE" 2>/dev/null; do :; done
	ip route flush table "$ROUTE_TABLE" 2>/dev/null
}

start_fw() {
	local tproxy_port="${1:-7895}"
	local dns_port="${2:-1053}"
	local bypass_mark="${3:-255}"

	stop_fw

	ip rule add fwmark "$FWMARK" table "$ROUTE_TABLE" pref 100 || return 1
	ip route add local 0.0.0.0/0 dev lo table "$ROUTE_TABLE" || return 1

	nft -f - <<EOF
table inet $TABLE {
	set reserved_ipv4 {
		type ipv4_addr
		flags interval
		elements = {
			0.0.0.0/8,
			10.0.0.0/8,
			100.64.0.0/10,
			127.0.0.0/8,
			169.254.0.0/16,
			172.16.0.0/12,
			192.168.0.0/16,
			224.0.0.0/4,
			240.0.0.0/4
		}
	}

	chain dns_redirect {
		type nat hook prerouting priority dstnat; policy accept;
		iifname "lo" return
		ip saddr != @reserved_ipv4 return
		meta l4proto { tcp, udp } th dport 53 redirect to :$dns_port
	}

	chain prerouting {
		type filter hook prerouting priority mangle; policy accept;

		# Bypass packets emitted by Mihomo itself (routing-mark: 255)
		meta mark $bypass_mark return
		iifname "lo" return

		# CRITICAL for PPPoE/WAN routers: never hijack reply packets destined to router's own IPs (fixes local wget/dnsmasq & HY2 UDP!)
		fib daddr type local return

		# DNS is already redirected above
		meta l4proto { tcp, udp } th dport 53 return

		# Bypass private / LAN / multicast IPv4
		ip daddr @reserved_ipv4 return

		# Transparently proxy all remaining TCP & UDP traffic
		meta l4proto { tcp, udp } tproxy ip to :$tproxy_port meta mark set $FWMARK accept
	}
}
EOF
}

case "$1" in
	start) start_fw "$2" "$3" "$4" ;;
	stop)  stop_fw ;;
	*)
		echo "Usage: $0 {start [tproxy_port] [dns_port] [bypass_mark]|stop}"
		exit 1
		;;
esac
