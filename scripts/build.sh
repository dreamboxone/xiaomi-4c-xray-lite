#!/usr/bin/env bash
set -euo pipefail

OPENWRT_VERSION=${OPENWRT_VERSION:-25.12.7}
XRAY_TAG=${XRAY_TAG:-v26.5.9}
export GOTOOLCHAIN=${GOTOOLCHAIN:-go1.26.5}
ROOT=$(cd "$(dirname "$0")/.." && pwd)
PROFILE=xiaomi_mi-router-4c
TARGET=ramips/mt76x8
IMAGE_PREFIX="openwrt-$OPENWRT_VERSION-ramips-mt76x8-$PROFILE"
IMAGEBUILDER="openwrt-imagebuilder-$OPENWRT_VERSION-ramips-mt76x8.Linux-x86_64"
DOWNLOAD_URL="https://downloads.openwrt.org/releases/$OPENWRT_VERSION/targets/$TARGET"
mkdir -p "$ROOT/work" "$ROOT/build-output"
WORK=$(mktemp -d "$ROOT/work/build.XXXXXX")
echo "Build directory: $WORK"

git clone --depth 1 --branch "$XRAY_TAG" https://github.com/XTLS/Xray-core.git "$WORK/xray-core"
mkdir -p "$WORK/xray-core/main/lite"
cp "$ROOT/xray-lite/main.go" "$WORK/xray-core/main/lite/main.go"
(
	cd "$WORK/xray-core"
	CGO_ENABLED=0 GOOS=linux GOARCH=mipsle GOMIPS=softfloat \
		go build -trimpath -buildvcs=false -ldflags="-s -w -buildid=" -o "$WORK/xray" ./main/lite
)
file "$WORK/xray"
file "$WORK/xray" | grep -Eq 'ELF 32-bit LSB.*MIPS.*statically linked'
echo "Xray raw bytes: $(stat -c '%s' "$WORK/xray")"
"$ROOT/scripts/test.sh" "$WORK/xray"

(
	cd "$WORK"
	curl --fail --silent --show-error --retry 3 -O "$DOWNLOAD_URL/sha256sums"
	curl --fail --silent --show-error --retry 3 -O "$DOWNLOAD_URL/$IMAGEBUILDER.tar.zst"
	awk -v name="$IMAGEBUILDER.tar.zst" '$2 == name || $2 == "*" name' sha256sums > imagebuilder.sha256
	test -s imagebuilder.sha256
	sha256sum -c imagebuilder.sha256
	tar --zstd -xf "$IMAGEBUILDER.tar.zst"
)

cp -a "$ROOT/files" "$WORK/files"
find "$WORK/files" -type d -exec chmod 0755 {} +
find "$WORK/files" -type f -exec chmod 0644 {} +
install -D -m 0755 "$WORK/xray" "$WORK/files/usr/bin/xray"
install -D -m 0644 "$WORK/xray-core/LICENSE" "$WORK/files/usr/share/licenses/xray/LICENSE"
chmod 0755 \
	"$WORK/files/etc/init.d/xray-lite" \
	"$WORK/files/etc/uci-defaults/90-xray-lite" \
	"$WORK/files/usr/libexec/rpcd/xray-lite" \
	"$WORK/files/usr/share/xray-lite/"*.sh

# OpenWrt already supplies the kernel, drivers and root filesystem packages.
PACKAGES='luci-base luci-mod-admin-full luci-theme-bootstrap uhttpd-mod-ubus ca-bundle flock'
PACKAGES+=' -ppp -ppp-mod-pppoe -odhcp6c -odhcpd-ipv6only'
make -C "$WORK/$IMAGEBUILDER" image PROFILE="$PROFILE" PACKAGES="$PACKAGES" FILES="$WORK/files" BIN_DIR="$WORK/images"

IMAGE="$WORK/images/$IMAGE_PREFIX-squashfs-sysupgrade.bin"
MANIFEST="$WORK/images/$IMAGE_PREFIX.manifest"
test -s "$IMAGE"
test -s "$MANIFEST"
"$WORK/$IMAGEBUILDER/staging_dir/host/bin/fwtool" -i "$WORK/metadata.json" "$IMAGE"
jq -e '.supported_devices | index("xiaomi,mi-router-4c") != null' "$WORK/metadata.json" >/dev/null
# The Xiaomi 4C OpenWrt profile uses a 14976 KiB firmware partition.
SIZE=$(stat -c '%s' "$IMAGE")
echo "Firmware bytes: $SIZE"
test "$SIZE" -le $((14976 * 1024))

cp "$IMAGE" "$MANIFEST" "$ROOT/build-output/"
printf '%s\n' "$XRAY_TAG" > "$ROOT/build-output/XRAY_VERSION"
printf '%s\n' "$OPENWRT_VERSION" > "$ROOT/build-output/OPENWRT_VERSION"
{
	printf 'OpenWrt ImageBuilder SHA-256: '
	cut -d ' ' -f1 "$WORK/imagebuilder.sha256"
	printf 'Xray source commit: '
	git -C "$WORK/xray-core" rev-parse HEAD
	printf 'Go: '
	go version
} > "$ROOT/build-output/BUILD_INFO"
(
	cd "$ROOT/build-output"
	sha256sum "$(basename "$IMAGE")" > sha256sums
	sha256sum -c sha256sums
)
