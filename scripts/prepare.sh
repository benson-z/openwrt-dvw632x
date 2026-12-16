#!/bin/sh
# Prepares a build tree for the Davolink DVW-632X and writes .config from
# diffconfig. Used by CI and works the same locally.
#
#   scripts/prepare.sh [upstream]  OpenWrt (OPENWRT_REF, default main) with the
#                                  device support PR applied, in openwrt/
#   scripts/prepare.sh nss         kuncy7's NSS offload tree at a pinned
#                                  commit with patches/nss applied, feeds
#                                  pinned too, diffconfig + diffconfig.nss,
#                                  in openwrt-nss/
#
# NSS_UNPINNED=1 builds kuncy7's branch head (KUNCY7_BRANCH) with his own
# feeds.conf.default (feed branch heads) instead of the pins: the canary
# that shows whether a pin bump will build.
set -eu

variant=${1:-upstream}
case "$variant" in
upstream) : "${TREE:=openwrt}" ;;
nss) : "${TREE:=openwrt-nss}" ;;
*) echo "usage: $0 [upstream|nss]" >&2; exit 1 ;;
esac

: "${OPENWRT_REPO:=https://github.com/openwrt/openwrt.git}"
: "${OPENWRT_REF:=main}"
: "${PR_NUMBER:=26310}"

# The NSS build is pinned: kuncy7's branch merges OpenWrt main often and
# ships NSS changes through the nss feed. Bump the tree and the feeds
# together, after a test boot on the router.
: "${KUNCY7_REPO:=https://github.com/kuncy7/openwrt-nss-edma.git}"
: "${KUNCY7_REF:=5b38de02a196ddc12170a6826cdc9997ce388f71}"
: "${KUNCY7_BRANCH:=c3po-tag-8021q}"
: "${NSS_UNPINNED:=0}"
[ "$NSS_UNPINNED" = 1 ] && KUNCY7_REF=$KUNCY7_BRANCH
NSS_FEEDS="
packages https://git.openwrt.org/feed/packages.git 5da34d372f07ac6e179cbc9326764be057f2091c
luci https://git.openwrt.org/project/luci.git 846983db8a8756105751cb6b6f0d4cbbe4fad29b
routing https://git.openwrt.org/feed/routing.git ea8633da9c461a9bdc62a0323439d31180762e03
telephony https://git.openwrt.org/feed/telephony.git 06feffc2c154993f555b43756ef7db6dd7e58225
video https://github.com/openwrt/video.git 4616bdc1e5f811e98240ccae387970dcd1f39f8e
nss https://github.com/kuncy7/nss-packages.git d52b55b982b8e1b61e7764aeb77faaf594ae4857
"

root=$(cd "$(dirname "$0")/.." && pwd)
cd "$root"

if [ "$variant" = nss ]; then repo=$KUNCY7_REPO; else repo=$OPENWRT_REPO; fi
if [ -d "$TREE" ] && [ "$(git -C "$TREE" remote get-url origin)" != "$repo" ]; then
	echo "$TREE/ is a clone of $(git -C "$TREE" remote get-url origin), not $repo;" >&2
	echo "move it away or set TREE to another directory" >&2
	exit 1
fi
[ -d "$TREE" ] || git clone -q --filter=blob:none "$repo" "$TREE"
cd "$TREE"

if [ "$variant" = nss ]; then
	git fetch -q origin "$KUNCY7_REF"
	# -f undoes the patches of a previous run
	git checkout -q -f -B build FETCH_HEAD
	git update-ref refs/build/upstream HEAD

	# Device support: openwrt/openwrt#26310 ported to this tree, the board's
	# Wi-Fi data (openwrt/firmware_qca-wireless#189) and its NSS settings
	git -c user.name=build -c user.email=build@localhost -c commit.gpgsign=false \
		am -q "$root"/patches/nss/*.patch

	if [ "$NSS_UNPINNED" = 1 ]; then
		rm -f feeds.conf
	else
		echo "$NSS_FEEDS" | while read -r name url rev; do
			if [ -n "$name" ]; then echo "src-git $name $url^$rev"; fi
		done > feeds.conf
	fi
else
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
fi

./scripts/feeds update -a
./scripts/feeds install -a

config=$(mktemp)
cat "$root/diffconfig" > "$config"
if [ "$variant" = nss ]; then cat "$root/diffconfig.nss" >> "$config"; fi
cp "$config" .config
make defconfig

# make defconfig silently drops symbols it can't satisfy; fail instead.
missing=0
for line in $(grep -E '^CONFIG_[^=]+=y$' "$config"); do
	grep -qx "$line" .config || { echo "missing from .config: $line"; missing=1; }
done
for sym in $(sed -n 's/^# \(CONFIG_[^ ]*\) is not set$/\1/p' "$config"); do
	grep -q "^$sym=" .config && { echo "should be unset: $sym"; missing=1; }
done
rm -f "$config"
[ $missing = 0 ]

echo "Prepared $variant: $(git log -1 --format='%h %s')"
