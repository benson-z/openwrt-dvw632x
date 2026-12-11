# OpenWrt for Davolink DVW-632X

Weekly OpenWrt builds with device support for the Davolink DVW-632X "Kevin" Minion Router. Based on [openwrt/openwrt#26310](https://github.com/openwrt/openwrt/pull/26310)

> This repo is only meant as a stopgap until the DVW-632X is supported in an official OpenWrt stable release.

**Extras**

- LuCI with HTTPS (`luci`, `luci-ssl`)
- Band steering: `usteer`, `luci-app-usteer`
- `wpad-mbedtls` instead of `wpad-basic-mbedtls`, for the 802.11k/v that
  `usteer` needs
- Debugging: `ip-full`, `iperf3`, `tcpdump-mini`, `ethtool`

No router config is baked in. A fresh flash comes up as stock OpenWrt at 192.168.1.1

## Flashing

Flashing relies on stock firmware vulnerabilities that may be patched, and
there's a high risk of bricking the router, so install steps aren't included here.

If you know what you're doing, these are the sources I used:

- [openwrt/openwrt#26310](https://github.com/openwrt/openwrt/pull/26310)
- [Stealing the Moon](https://www.klogixsecurity.com/scorpion-labs-blog/anatomy-of-an-iot-exploit-stealing-the-moon)

