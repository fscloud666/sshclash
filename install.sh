#!/bin/sh
# sshclash one-liner online & offline installer for ImmortalWrt / OpenWrt (fw4 / nftables)
#
# Online install (works on all OpenWrt/ImmortalWrt routers out of the box):
#   wget --no-check-certificate -O /tmp/install.sh https://fastly.jsdelivr.net/gh/fscloud666/sshclash@main/install.sh && sh /tmp/install.sh

set -e

REPO="${SSHCLASH_REPO:-fscloud666/sshclash}"
BRANCH="${SSHCLASH_BRANCH:-main}"

RAW_BASE="https://raw.githubusercontent.com/${REPO}/${BRANCH}"
CDN_1="https://fastly.jsdelivr.net/gh/${REPO}@${BRANCH}"
CDN_2="https://testingcf.jsdelivr.net/gh/${REPO}@${BRANCH}"
CDN_3="https://cdn.jsdelivr.net/gh/${REPO}@${BRANCH}"
CDN_4="https://gh-proxy.com/${RAW_BASE}"

ASSETS_1="https://fastly.jsdelivr.net/gh/${REPO}@assets"
ASSETS_2="https://testingcf.jsdelivr.net/gh/${REPO}@assets"
ASSETS_3="https://cdn.jsdelivr.net/gh/${REPO}@assets"
RELEASE_BASE="https://github.com/${REPO}/releases/latest/download"

LOCAL_DIR=""
if [ -n "${0:-}" ] && [ -f "$0" ]; then
	CANDIDATE="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
	if [ -f "$CANDIDATE/files/usr/bin/sshclash" ]; then
		LOCAL_DIR="$CANDIDATE"
	fi
fi

# Silent multi-mirror fetch with speed-limit auto-failover (for small scripts)
fetch_url() {
	local out="$1"
	shift
	local tmp="${out}.tmp"

	for u in "$@"; do
		[ -n "$u" ] || continue
		if command -v curl >/dev/null 2>&1; then
			curl -4fsSL --retry 2 --retry-all-errors --retry-delay 1 \
				--connect-timeout 8 --speed-limit 20000 --speed-time 8 --max-time 60 \
				-o "$tmp" "$u" 2>/dev/null || true
		else
			wget -4 -q --no-check-certificate -T 15 -O "$tmp" "$u" 2>/dev/null || true
		fi
		if [ -s "$tmp" ]; then
			mv -f "$tmp" "$out"
			return 0
		fi
		rm -f "$tmp"
	done
	return 1
}

# Progress-bar multi-mirror fetch with speed-limit auto-failover (for ~9MB compressed core)
fetch_large() {
	local out="$1"
	shift
	local tmp="${out}.tmp"

	for u in "$@"; do
		[ -n "$u" ] || continue
		if command -v curl >/dev/null 2>&1; then
			curl -4fL --progress-bar --connect-timeout 8 \
				--speed-limit 50000 --speed-time 8 --max-time 120 \
				-o "$tmp" "$u" || true
		else
			wget -4 --no-check-certificate -T 20 -O "$tmp" "$u" || true
		fi
		if [ -s "$tmp" ]; then
			mv -f "$tmp" "$out"
			return 0
		fi
		rm -f "$tmp"
	done
	return 1
}

install_file() {
	local rel="$1"
	local dest="$2"
	local no_overwrite="${3:-0}"

	if [ "$no_overwrite" = "1" ] && [ -f "$dest" ]; then
		return 0
	fi

	mkdir -p "$(dirname "$dest")"
	if [ -n "$LOCAL_DIR" ]; then
		cp -f "$LOCAL_DIR/$rel" "$dest"
	else
		fetch_url "$dest" \
			"${CDN_1}/${rel}" \
			"${CDN_2}/${rel}" \
			"${CDN_3}/${rel}" \
			"${CDN_4}/${rel}" \
			"${RAW_BASE}/${rel}"
	fi
}

detect_arch() {
	case "$(uname -m)" in
		aarch64|arm64) echo "arm64" ;;
		x86_64|amd64)  echo "amd64" ;;
		armv7*)        echo "armv7" ;;
		*)             echo "" ;;
	esac
}

echo "========================================"
echo "  sshclash 安装程序 (ImmortalWrt/OpenWrt)"
echo "========================================"

echo "==> 1/4 检查系统依赖..."
if command -v opkg >/dev/null 2>&1; then
	MISSING=""
	for pkg in kmod-nft-tproxy ip-full ca-bundle unzip curl; do
		if ! opkg list-installed | grep -q "^${pkg} "; then
			MISSING="$MISSING $pkg"
		fi
	done
	if [ -n "$MISSING" ]; then
		echo "安装依赖:$MISSING"
		opkg update
		opkg install $MISSING
	fi
elif command -v apk >/dev/null 2>&1; then
	apk add kmod-nft-tproxy ip-full ca-bundle unzip curl || true
fi

echo "==> 2/4 安装 sshclash 脚本..."
mkdir -p /etc/sshclash/rules /etc/sshclash/providers /etc/sshclash/ui /usr/share/sshclash

install_file "files/etc/init.d/sshclash"           "/etc/init.d/sshclash"
install_file "files/usr/share/sshclash/firewall.sh"   "/usr/share/sshclash/firewall.sh"
install_file "files/usr/share/sshclash/gen_config.sh" "/usr/share/sshclash/gen_config.sh"
install_file "files/usr/share/sshclash/parse_node.sh" "/usr/share/sshclash/parse_node.sh"
install_file "files/usr/bin/sshclash"              "/usr/bin/sshclash"
install_file "files/etc/config/sshclash"           "/etc/config/sshclash" 1

chmod +x \
	/etc/init.d/sshclash \
	/usr/share/sshclash/firewall.sh \
	/usr/share/sshclash/gen_config.sh \
	/usr/share/sshclash/parse_node.sh \
	/usr/bin/sshclash

echo "==> 3/4 检查 Mihomo 裁剪核心..."
if ! /usr/bin/mihomo -v >/dev/null 2>&1; then
	rm -f /usr/bin/mihomo /tmp/mihomo.gz
	ARCH="$(detect_arch)"
	if [ -n "$ARCH" ]; then
		echo "通过高速 CDN 下载压缩版核心 mihomo-linux-${ARCH}.gz (~9MB)..."
		if fetch_large "/tmp/mihomo.gz" \
			"${ASSETS_1}/mihomo-linux-${ARCH}.gz" \
			"${ASSETS_2}/mihomo-linux-${ARCH}.gz" \
			"${ASSETS_3}/mihomo-linux-${ARCH}.gz" \
			"https://gh-proxy.com/${RELEASE_BASE}/mihomo-linux-${ARCH}.gz" \
			"${RELEASE_BASE}/mihomo-linux-${ARCH}.gz"; then
			echo "正在解压核心..."
			gzip -dc /tmp/mihomo.gz > /usr/bin/mihomo && chmod +x /usr/bin/mihomo
			rm -f /tmp/mihomo.gz
		fi
	fi

	if ! /usr/bin/mihomo -v >/dev/null 2>&1; then
		rm -f /usr/bin/mihomo
		if command -v apk >/dev/null 2>&1; then
			apk add mihomo || true
		elif command -v opkg >/dev/null 2>&1; then
			opkg install mihomo || true
		fi
	fi
fi
/usr/bin/mihomo -v 2>/dev/null || echo "WARN: /usr/bin/mihomo 仍不可用，请检查网络！"

echo "==> 4/4 初始化 Zashboard 面板并启用服务..."
/etc/init.d/sshclash enable
if [ ! -f /etc/sshclash/ui/index.html ]; then
	/usr/bin/sshclash init-assets || true
fi

rm -f /tmp/install.sh

echo ""
echo "========================================"
echo "  sshclash 安装完成！"
echo "  直接输入 sshclash 即可打开极简菜单"
echo "========================================"
