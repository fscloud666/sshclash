#!/bin/sh
# Cleanly uninstall sshclash from OpenWrt / ImmortalWrt

/etc/init.d/sshclash stop 2>/dev/null || true
/etc/init.d/sshclash disable 2>/dev/null || true

rm -rf \
	/etc/init.d/sshclash \
	/etc/config/sshclash \
	/etc/sshclash \
	/usr/share/sshclash \
	/usr/bin/sshclash \
	/tmp/sshclash*

echo "sshclash 已彻底卸载（如需同时删除核心请执行: rm -f /usr/bin/mihomo）。"
