# OpenWrt for Davolink DVW-632X

Weekly OpenWrt builds with device support for the Davolink DVW-632X "Kevin" Minion Router. Based on [openwrt/openwrt#26310](https://github.com/openwrt/openwrt/pull/26310)

> This repo is only meant as a stopgap until the DVW-632X is supported in an official OpenWrt stable release.

**Extras**

- LuCI with HTTPS (`luci`, `luci-ssl`)
- `wpad-mbedtls` instead of `wpad-basic-mbedtls`, for 802.11k/v
- Debugging: `ip-full`, `iperf3`, `tcpdump-mini`, `ethtool`

**NSS builds** (releases tagged `nss-…`; tested releases are promoted from prerelease)

The same image built on kuncy7's [IPQ5018 NSS offload tree](https://github.com/kuncy7/openwrt-nss-edma), with the device patches in `patches/nss` and the tree and feeds pinned in `scripts/prepare.sh`. Routing, NAT and Wi-Fi run on the SoC's network core instead of the CPU (941 Mbit/s routed at under 10 % CPU on one unit). Includes NSS firmware 12.5 (Qualcomm binary) and NSS SQM, off by default. 

## Flashing

Flashing relies on stock firmware vulnerabilities that may be patched, and
there's a high risk of bricking the router, so install steps aren't included here.

If you know what you're doing, these are the sources I used:

- [openwrt/openwrt#26310](https://github.com/openwrt/openwrt/pull/26310)
- [Stealing the Moon](https://www.klogixsecurity.com/scorpion-labs-blog/anatomy-of-an-iot-exploit-stealing-the-moon)

