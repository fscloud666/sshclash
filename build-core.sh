#!/usr/bin/env bash
# Local cross-compile script for stripped Mihomo (without gVisor).
# Default (NO UPX): ~9-11 MB on flash, saves ~10 MB RAM on 256MB routers & starts in <1s.
# Optional (--upx): ~5-6 MB on flash.

set -euo pipefail

USE_UPX=0
[ "${1:-}" = "--upx" ] && USE_UPX=1

MIHOMO_VERSION="${MIHOMO_VERSION:-v1.19.6}"
GOARCH="${GOARCH:-arm64}"
GOOS="linux"
OUT_DIR="$(pwd)/dist"
WORK_DIR="$(mktemp -d)"

trap 'rm -rf "$WORK_DIR"' EXIT

echo "==> Cloning MetaCubeX/mihomo ${MIHOMO_VERSION}..."
git clone --depth 1 --branch "$MIHOMO_VERSION" https://github.com/MetaCubeX/mihomo.git "$WORK_DIR/mihomo"

mkdir -p "$OUT_DIR"
OUT_BIN="$OUT_DIR/mihomo-${GOOS}-${GOARCH}"

echo "==> Building stripped Mihomo (${GOOS}/${GOARCH}, no gVisor)..."
(
	cd "$WORK_DIR/mihomo"
	CGO_ENABLED=0 GOOS="$GOOS" GOARCH="$GOARCH" \
		go build -trimpath \
		-ldflags "-s -w -buildid= -X 'github.com/metacubex/mihomo/constant.Version=${MIHOMO_VERSION}'" \
		-o "$OUT_BIN" .
)

echo "==> Built size: $(du -h "$OUT_BIN" | awk '{print $1}')"

if [ "$USE_UPX" -eq 1 ] && command -v upx >/dev/null 2>&1; then
	upx --best --lzma "$OUT_BIN"
	echo "==> UPX compressed size: $(du -h "$OUT_BIN" | awk '{print $1}')"
fi
