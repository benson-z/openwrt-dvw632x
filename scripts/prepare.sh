#!/bin/sh
# Prepares an OpenWrt tree for the Davolink DVW-632X: clones OpenWrt, applies
# the device support PR on top of OPENWRT_REF, adds the Wi-Fi board data,
# installs feeds and writes .config from diffconfig. Used by CI and works the
# same locally.
set -eu

: "${OPENWRT_REPO:=https://github.com/openwrt/openwrt.git}"
: "${OPENWRT_REF:=main}"
: "${PR_NUMBER:=26310}"

root=$(cd "$(dirname "$0")/.." && pwd)
cd "$root"

[ -d openwrt ] || git clone -q --filter=blob:none "$OPENWRT_REPO" openwrt
cd openwrt

git fetch origin "$OPENWRT_REF"
# -f and the rm undo the board data overlay from a previous run
git checkout -q -f -B build FETCH_HEAD
rm -rf package/firmware/ipq-wifi/files
git update-ref refs/build/upstream HEAD

# The PR is not merged yet; apply its commits on top of the chosen ref.
git fetch origin "+pull/$PR_NUMBER/head:refs/remotes/origin/pr-$PR_NUMBER"
base=$(git merge-base build "origin/pr-$PR_NUMBER")
git -c user.name=build -c user.email=build@localhost -c commit.gpgsign=false \
	cherry-pick "$base..origin/pr-$PR_NUMBER"

# The device's Wi-Fi board data is in openwrt/firmware_qca-wireless#189, also
# unmerged, and ipq-wifi-davolink_dvw-632x can't build without it. Add the
# files to ipq-wifi's build dir, unless its upstream source already has them.
bdf_url=https://raw.githubusercontent.com/chrisspankroy/firmware_qca-wireless/0e2b7f6270078f7019beb2f38a6d751e81456d39
mkdir package/firmware/ipq-wifi/files
(
	cd package/firmware/ipq-wifi/files
	cat > sha256sums <<-EOF
	6b8939e3e047def6cff2c09aee9c30ee9715a347f90d74484e99ed1f3d6f6fc4  board-davolink_dvw-632x.ipq5018
	ae22c0b4e06ac2974bbc556ab2f6cf33f2091ee09da61275c7083b76bb4d6952  board-davolink_dvw-632x.qcn6122
	EOF
	for f in $(cut -d' ' -f3 sha256sums); do
		curl -fsSL -o "$f" "$bdf_url/$f"
	done
	sha256sum -c sha256sums
)
sed -i '/^include $(INCLUDE_DIR)\/package.mk$/r /dev/stdin' \
	package/firmware/ipq-wifi/Makefile <<'EOF'

define Build/Prepare
	$(call Build/Prepare/Default)
	$(foreach f,$(wildcard ./files/board-*),\
		[ -e $(PKG_BUILD_DIR)/$(notdir $(f)) ] || $(CP) $(f) $(PKG_BUILD_DIR)/;)
endef
EOF

# Undo the usteer workaround below so the feed updates cleanly.
[ -d feeds/packages ] && git -C feeds/packages checkout -q -- net/usteer/Makefile
./scripts/feeds update -a
./scripts/feeds install -a

# libpcap 1.11 marks pcap_compile/setfilter/loop warn_unused_result, and
# usteer's ap-monitor ignores them under -Werror. Keep those warnings non-fatal
# until usteer checks the results.
sed -i '/^include $(INCLUDE_DIR)\/cmake.mk$/a TARGET_CFLAGS += -Wno-error=unused-result' \
	feeds/packages/net/usteer/Makefile

cp "$root/diffconfig" .config
make defconfig

# make defconfig silently drops symbols it can't satisfy; fail instead.
missing=0
for line in $(grep -E '^CONFIG_[^=]+=y$' "$root/diffconfig"); do
	grep -qx "$line" .config || { echo "missing from .config: $line"; missing=1; }
done
for sym in $(sed -n 's/^# \(CONFIG_[^ ]*\) is not set$/\1/p' "$root/diffconfig"); do
	grep -q "^$sym=" .config && { echo "should be unset: $sym"; missing=1; }
done
[ $missing = 0 ]

echo "Prepared $(git log -1 --format='%h %s') on $OPENWRT_REF"
