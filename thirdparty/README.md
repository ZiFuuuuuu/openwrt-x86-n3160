# 第三方包（源码内置）

这三个包在官方 25.12 feeds 里没有，因此以源码形式内置，保证编译可复现、不依赖第三方 feed 在线可用。

| 目录 | 上游 | 内置 commit | 许可证 | 说明 |
| --- | --- | --- | --- | --- |
| `nft-fullcone/` | https://github.com/sbwml/nft-fullcone | `3557cdc50b335e880d814286f2ad4e55ea4511f5` | GPL-2.0 | nftables 的 `fullcone` 表达式内核模块，FullCone-NAT 用 |
| `luci-app-diskman/` | https://github.com/lisaac/luci-app-diskman | `c20df1d4f40d86e32fd919f33122b2a48f8a99b4` | AGPL-3.0 | 磁盘管理（只取了 `applications/luci-app-diskman` 目录） |
| `luci-app-temp-status/` | https://github.com/gSpotx2f/luci-app-temp-status | `6d127817d92d758e35617620f9567a1336f5f8a5` | MIT | 状态页温度显示（读 `/sys/class/thermal`） |

`nft-fullcone` 需要配合 `patches/firewall4/` 里的补丁才能生效：补丁给 firewall4 增加了 `option fullcone`，
被置位的 zone 生成 `fullcone` 而不是 `masquerade` 规则。

升级方式：从上游取新版本覆盖对应目录，然后更新本文件里的 commit 记录。
