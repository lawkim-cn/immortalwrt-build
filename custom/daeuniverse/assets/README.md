# dae 地理数据快照

daeuniverse 的 `dae` 核心通过 `DAE_LOCATION_ASSET` 读取 `geoip.dat` 和 `geosite.dat`。
这里使用与 `honk` 默认 `assets` 相同的来源：

- `geosite.dat`：`https://raw.githubusercontent.com/MetaCubeX/meta-rules-dat/release/geosite.dat`
- `geoip.dat`：`https://raw.githubusercontent.com/QiuSimons/geoip-moedove/refs/heads/main/geoip.dat`

快照下载日期：2026-12-16。

`diy.sh` 会把这两个文件放到固件的 `/usr/share/daeuniverse/`，并把
`luci-app-daeuniverse` 中 `DAE_LOCATION_ASSET` 的路径从 `/usr/share/v2ray`
改为 `/usr/share/daeuniverse`。这样 `routing.dae` 里的
`geosite: gfw`、`geoip: telegram` 等规则可以正常校验，不再依赖
`v2ray-geoip`/`v2ray-geosite` 是否包含这些分类。

更新数据时直接替换这两个文件即可；`honk` 自身仍按其配置中的 URL 在线更新。
