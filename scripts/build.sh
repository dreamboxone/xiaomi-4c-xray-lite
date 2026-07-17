#!/usr/bin/env bash
set -euo pipefail

OPENWRT_VERSION=${OPENWRT_VERSION:-24.10.7}
XRAY_TAG=${XRAY_TAG:-v26.5.9}
ROOT=$(cd "$(dirname "$0")/.." && pwd)
WORK="$ROOT/work"
OPENWRT="$WORK/openwrt"
XRAY="$WORK/xray-core"

rm -rf "$WORK" "$ROOT/build-output"
mkdir -p "$WORK" "$ROOT/build-output"

git clone --depth 1 --branch "$XRAY_TAG" \
  https://github.com/XTLS/Xray-core.git "$XRAY"
cp "$ROOT/xray-lite/all.go" "$XRAY/main/distro/all/all.go"

(
  cd "$XRAY"
  CGO_ENABLED=0 GOOS=linux GOARCH=mipsle GOMIPS=softfloat \
    go build -trimpath -buildvcs=false \
    -gcflags="-l=4" \
    -ldflags="-s -w -buildid= -X github.com/xtls/xray-core/core.build=${XRAY_TAG#v}-lite" \
    -o "$WORK/xray" ./main
)

file "$WORK/xray"
grep -qi 'MIPS' < <(file "$WORK/xray")
XRAY_SIZE=$(stat -c '%s' "$WORK/xray")
XRAY_GZIP_SIZE=$(gzip -9 -c "$WORK/xray" | wc -c)
echo "Xray raw size: $XRAY_SIZE bytes"
echo "Xray gzip estimate: $XRAY_GZIP_SIZE bytes"

# Do not reject the uncompressed ELF based on the router's flash capacity.
# OpenWrt stores files in compressed SquashFS. The actual sysupgrade image is
# checked against the 15 MiB safety limit after the firmware is assembled.

git clone --depth 1 --branch "v${OPENWRT_VERSION}" \
  https://github.com/openwrt/openwrt.git "$OPENWRT"

mkdir -p "$OPENWRT/files/usr/bin"
cp -a "$ROOT/files/." "$OPENWRT/files/"
install -m 0755 "$WORK/xray" "$OPENWRT/files/usr/bin/xray"
chmod 0755 \
  "$OPENWRT/files/etc/init.d/xray-lite" \
  "$OPENWRT/files/etc/uci-defaults/90-xray-lite" \
  "$OPENWRT/files/usr/share/xray-lite/firewall.sh" \
  "$OPENWRT/files/www/cgi-bin/xray-lite-api"

cd "$OPENWRT"
./scripts/feeds update -a
./scripts/feeds install -a

# Write the package selection only after the feeds have been installed.
# Otherwise the first defconfig pass treats LuCI package symbols as unknown
# and silently removes them from .config.
cat > .config <<'CONFIG'
CONFIG_TARGET_ramips=y
CONFIG_TARGET_ramips_mt76x8=y
CONFIG_TARGET_ramips_mt76x8_DEVICE_xiaomi_mi-router-4c=y
CONFIG_IMAGE_METADATA=y

CONFIG_PACKAGE_uhttpd=y
CONFIG_PACKAGE_uhttpd-mod-ubus=y
CONFIG_PACKAGE_luci-base=y
CONFIG_PACKAGE_luci-mod-admin-full=y
CONFIG_PACKAGE_luci-theme-bootstrap=y
CONFIG_PACKAGE_luci-app-firewall=y
CONFIG_PACKAGE_rpcd-mod-rrdns=y
CONFIG_PACKAGE_ca-bundle=y
CONFIG_PACKAGE_firewall4=y
CONFIG_PACKAGE_nftables-json=y
CONFIG_PACKAGE_dnsmasq=y
CONFIG_PACKAGE_wpad-basic-mbedtls=y

# CONFIG_PACKAGE_ppp is not set
# CONFIG_PACKAGE_ppp-mod-pppoe is not set
# CONFIG_PACKAGE_odhcp6c is not set
# CONFIG_PACKAGE_odhcpd-ipv6only is not set
# CONFIG_PACKAGE_kmod-ipv6 is not set
CONFIG

make defconfig

grep -q '^CONFIG_TARGET_ramips_mt76x8_DEVICE_xiaomi_mi-router-4c=y$' .config
grep -E '^CONFIG_PACKAGE_(luci-base|luci-mod-admin-full|luci-theme-bootstrap|uhttpd-mod-ubus)=y$' .config
for package in \
  luci-base \
  luci-mod-admin-full \
  luci-theme-bootstrap \
  uhttpd-mod-ubus
do
  grep -q "^CONFIG_PACKAGE_${package}=y$" .config || {
    echo "ERROR: Required official LuCI component was not selected: ${package}" >&2
    exit 1
  }
done

make download -j"$(nproc)"
make -j"$(nproc)" || make -j1 V=s

OUT="$OPENWRT/bin/targets/ramips/mt76x8"
IMAGE=$(find "$OUT" -maxdepth 1 -type f \
  -name '*xiaomi_mi-router-4c*squashfs-sysupgrade.bin' -print -quit)
test -n "$IMAGE" && test -s "$IMAGE"

# Refuse to publish a sysupgrade image that OpenWrt cannot identify safely.
METADATA=$(mktemp)
"$OPENWRT/staging_dir/host/bin/fwtool" -i "$METADATA" "$IMAGE"
test -s "$METADATA"
grep -q '"supported_devices"' "$METADATA"
echo "Firmware metadata:"
cat "$METADATA"
rm -f "$METADATA"

SIZE=$(stat -c '%s' "$IMAGE")
echo "Firmware size: $SIZE bytes"
test "$SIZE" -lt 15728640

cp "$IMAGE" "$ROOT/build-output/"
cp "$OPENWRT/.config" "$ROOT/build-output/openwrt.config"
printf '%s\n' "$XRAY_TAG" > "$ROOT/build-output/XRAY_VERSION"
printf '%s\n' "$OPENWRT_VERSION" > "$ROOT/build-output/OPENWRT_VERSION"
(
  cd "$ROOT/build-output"
  sha256sum *.bin > sha256sums
)
