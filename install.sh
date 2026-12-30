#!/bin/sh
# sshclash one-liner online & offline installer for ImmortalWrt / OpenWrt (fw4 / nftables)
#
# Online install (just like ShellCrash):
#   sh -c "$(curl -fsSL https://raw.githubusercontent.com/fscloud666/sshclash/main/install.sh)"
#
# Local install:
#   sh install.sh

set -e

REPO="${SSHCLASH_REPO:-fscloud666/sshclash}"
BRANCH="${SSHCLASH_BRANCH:-main}"
RAW_BASE="https://raw.githubusercontent.com/${REPO}/${BRANCH}"
CDN_BASE_1="https://gh-proxy.com/${RAW_BASE}"
CDN_BASE_2="https://fastly.jsdelivr.net/gh/${REPO}@${BRANCH}"
CDN_BASE_3="https://testingcf.jsdelivr.net/gh/${REPO}@${BRANCH}"
RELEASE_BASE="https://github.com/${REPO}/releases/latest/download"

# Detect local repo directory if run from a cloned/uploaded folder
LOCAL_DIR=""
if [ -n "${0:-}" ] && [ -f "$0" ]; then
	CANDIDATE="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
	if [ -f "$CANDIDATE/files/usr/bin/sshclash" ]; then
		LOCAL_DIR="$CANDIDATE"
	fi
fi

fetch_url() {
	local out="$1"
	shift
	local tmp="${out}.tmp"

	for u in "$@"; do
		[ -n "$u" ] || continue
		if command -v curl >/dev/null 2>&1; then
			curl -fsSL --retry 3 --retry-all-errors --retry-delay 1 --connect-timeout 10 --max-time 90 -o "$tmp" "$u" 2>/dev/null || true
		else
			wget -q -t 3 --timeout=20 -O "$tmp" "$u" 2>/dev/null || true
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
			"${CDN_BASE_1}/${rel}" \
			"${CDN_BASE_2}/${rel}" \
			"${CDN_BASE_3}/${rel}" \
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
	for pkg in kmod-nft-tproxy ip-full ca-bundle unzip; do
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
	apk add kmod-nft-tproxy ip-full ca-bundle unzip || true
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
	rm -f /usr/bin/mihomo
	ARCH="$(detect_arch)"
	if [ -n "$ARCH" ]; then
		echo "从 GitHub Releases 下载裁剪版 mihomo-linux-${ARCH}..."
		if fetch_url "/usr/bin/mihomo" \
			"https://gh-proxy.com/${RELEASE_BASE}/mihomo-linux-${ARCH}" \
			"https://ghproxy.net/${RELEASE_BASE}/mihomo-linux-${ARCH}" \
			"${RELEASE_BASE}/mihomo-linux-${ARCH}"; then
			chmod +x /usr/bin/mihomo
		fi
	fi

	if ! /usr/bin/mihomo -v >/dev/null 2>&1; then
		rm -f /usr/bin/mihomo
		if command -v apk >/dev/null 2>&1; then
			echo "尝试通过 apk 安装 mihomo..."
			apk add mihomo || true
		elif command -v opkg >/dev/null 2>&1; then
			echo "尝试通过 opkg 安装 mihomo..."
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

echo ""
echo "========================================"
echo "  sshclash 安装完成！"
echo "  直接输入 sshclash 即可打开极简菜单"
echo "========================================"
