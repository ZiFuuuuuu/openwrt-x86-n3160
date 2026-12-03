# MiMo OpenWrt —— N3160 四口 2.5G 软路由固件

基于 **OpenWrt v25.12.6** 官方稳定版源码，为 x86-64 平台（N3160 + 2G RAM + 4×i226-V + 32G mSATA）定制的固件。

镜像布局刻意与 iStoreOS 的现有分区**解耦**：刷机时整盘重写，不存在"分区对不上导致起不来"的问题；同时内置 `quickstart` 安装器，web 刷写万一失败也能用 U 盘救回来。

---

## 一、你的机器现状（来自内核日志）

| 项目 | 实际情况 |
| --- | --- |
| 引导方式 | **UEFI**（`efi: EFI v2.4 by American Megatrends`，Secure Boot 关闭） |
| CPU | Intel Celeron N3160（4 核，Braswell） |
| 内存 | 2 GB（实际可用 ~1.9 GiB） |
| 网卡 | 4 × Intel i226-V，`8086:125c`，`igc` 驱动，各自独立 PCIe x1（5.0 GT/s，约 4 Gb/s 可用带宽） |
| 硬盘 | BIWIN 32G mSATA，`/dev/sda`，29.5 GiB |
| iStoreOS 分区 | `sda1` FAT(ESP) + `sda2` + `sda3` ext4 根（`root=PARTUUID=0ee7fc26-…-03`）+ `sda4` ext4 数据 |
| 温度传感器 | 走 ACPI 热区（`thermal_zone0`，不是 coretemp），所以用 temp-status 读 `/sys/class/thermal` |

### 为什么刷入不会"因分区不同而无法启动"

OpenWrt x86 的 `sysupgrade`（`target/linux/x86/base-files/lib/upgrade/platform.sh`）在**分区表与镜像不一致时会整盘 dd 重写**，并输出提示：

```
Partition layout has changed. Full image will be written.
Writing image to /dev/sda...
```

也就是说刷完之后磁盘分区表就变成了镜像自带的布局，不再残留 iStoreOS 的 4 分区结构：

| 分区 | 内容 | 大小 |
| --- | --- | --- |
| `/dev/sda1` | EFI 系统分区（FAT，类型 GUID `C12A7328-…`）+ `/boot/vmlinuz`、`/boot/grub`、`/efi/boot/bootx64.efi` | 16 MiB |
| `/dev/sda2` | ext4 根文件系统 | 1 GiB（可用 `expand-rootfs` 扩到整盘） |

**唯一真正的风险是引导方式不匹配**：这台机器是 UEFI 启动，所以必须刷 `*combined-efi.img.gz`。如果刷了 Legacy（MBR）版本，UEFI 找不到 ESP 就会起不来。本项目对 EFI 变体额外打了一个补丁（`patches/x86/`），把 1 号分区标成**真正的 ESP 类型**，而不是 OpenWrt 原生的"Linux filesystem"类型——后者在部分 AMI 主板上可能被跳过扫描。

---

## 二、产物说明

编译后在 `openwrt/bin/targets/x86/64/`：

| 文件 | 用途 |
| --- | --- |
| `*-generic-ext4-combined-efi.img.gz` | **主用**。UEFI 启动，web 刷机 / U 盘写盘都用它 |
| `*-generic-ext4-combined.img.gz` | 备用。Legacy BIOS 启动（在 BIOS 里关掉 UEFI 时用） |
| `*.manifest` | 软件包清单 |

本仓库的 `dist/` 目录里已经放了一份本机编译好的成品（校验值见 `dist/sha256sums-local.txt`）：

```
234bd9778b113b1f6bf99c053a9be7f7a7ed511111ee24668d865e2e3dfd18b5  openwrt-x86-64-generic-ext4-combined-efi.img.gz
c31a60e440b09ac659369b84220daae0d4d346f08b219b5504f16c91d497ad44  openwrt-x86-64-generic-ext4-combined.img.gz
```

---

## 二·五、本地编译验证结果（v25.12.6，2026-12-02）

从产出的 `combined-efi.img.gz` 里实际解出来的内容：

```
$ fdisk -l openwrt-x86-64-generic-ext4-combined-efi.img
Disklabel type: gpt
Device    Start     End Sectors  Size Type
...img1     512   33279   32768   16M EFI System        <- 真正的 ESP（补丁生效）
...img2   33280 2130431 2097152    1G Linux filesystem  <- ext4 根分区
...img128    34     511     478  239K BIOS boot         <- grub BIOS 兼容区
```

ESP 内：`/efi/boot/bootx64.efi`、`/boot/vmlinuz`、`/boot/grub/{grub.cfg,core.img,boot.img}`；
grub 标题 `MiMo OpenWrt x86/64`，`set timeout="3"`，`root=PARTUUID=…-02` 与镜像磁盘 GUID 一致。

根分区内已确认存在：`quickstart`/`install-to-disk`/`expand-rootfs`、`parted`、`resize2fs`、`partx`、
`nft`（含 fullcone 语句）、`nft_fullcone.ko`、`zone-fullcone.uc`、`fw4` 的 `nft_try_fullcone` 逻辑、
footstrap 主题、`dae`/`daed`、`librespeed-go`、中文语言包 20 个；软件包共 **375** 个，根分区占用 352 MiB / 991 MiB。

`nft` 的 fullcone 支持做了功能级验证（在宿主上用 musl loader 跑镜像里的 `nft`）：

```
$ nft --check -f 包含 "fullcone;" 的规则文件
Error: Could not process rule: No such file or directory   <- 语法通过，只是容器里没加载内核模块
$ nft --check -f 故意写成 "fullconeBAD;"
Error: syntax error, unexpected semicolon                  <- 说明 fullcone 确实是已识别的关键字
```

---

## 三、两种刷机方式

### 方式 A：Web 页面刷写（推荐）

1. 浏览器进 iStoreOS → **系统 → 备份/刷机 → 刷写新固件**
2. 选择 `…combined-efi.img.gz`
3. **取消勾选"保留当前配置"**
4. 开始刷写，等待自动重启

看到 `Partition layout has changed. Full image will be written.` 属正常提示（就是上面说的整盘重写）。

> 刷完是干净系统：LAN 地址 **192.168.1.1**，`root` 空密码，网口 **eth0 = WAN，eth1~eth3 = LAN**（与 iStoreOS 的端口顺序一致）。

### 方式 B：U 盘启动 + `quickstart` 安装到内置硬盘（救援用）

对应 iStoreOS 的 quickstart 流程，web 刷写失败或想彻底重装时用它。

1. **做启动盘**：用 balenaEtcher 直接把 `…combined-efi.img.gz` 写到 U 盘（≥2 GB）；或用 7-Zip 解压出 `.img` 后用 Rufus 以 **DD 模式**写入。
2. **U 盘启动**：开机按 F7/F11/F12 选 U 盘（BIOS 保持 UEFI 模式）。
3. **登录**：控制台或网页 `192.168.1.1`，用户名 `root`，回车（空密码）。
4. **执行安装器**：

   ```sh
   quickstart          # 也可用 install-to-disk
   ```

   交互流程：列出磁盘 → 输入目标盘（如 `sda`）→ 输入镜像位置 → 输入大写 `YES` 确认 → 写入 → 自动扩展根分区 → 提示重启。

   镜像来源二选一：
   - **下载地址**（推荐）：直接粘贴 Release 里的 `.img.gz` 链接，安装器会下到 `/tmp` 后写入；
   - **本地文件**：先把镜像放到任意已挂载目录（如另一个 U 盘），安装器 `-l` 可自动列出找到的镜像。

   也可全自动：

   ```sh
   install-to-disk -i https://…/openwrt-x86-64-generic-ext4-combined-efi.img.gz -d /dev/sda -y
   ```

5. 装完拔掉 U 盘重启即可。

**安全设计**：安装器会拒绝写入"当前正在运行的系统所在磁盘"，目标盘上有分区被挂载时也会拒绝；执行前必须输入大写 `YES`。

---

## 四、首次启动后

1. 浏览器打开 `http://192.168.1.1`，**系统 → 管理权** 里设置 root 密码。
2. **网络 → 接口**：wan 默认 DHCP，PPPoE 在这里改。
3. **扩容**（镜像根分区只有 1 GiB，剩余 ~27 GiB 未使用）：

   ```sh
   expand-rootfs
   ```

   用 `quickstart` 安装时默认已自动扩容，只有 web 刷机才需要手动执行一次。
4. **系统 → 系统 → 语言和界面**：确认界面为中文、主题为 footstrap。

---

## 五、已集成的功能

| 需求 | 实现 |
| --- | --- |
| 动态 DNS | `luci-app-ddns` + ddns-scripts |
| UPnP | `luci-app-upnp`（miniupnpd） |
| 内网测速 | `librespeed-go`（默认已启用），浏览器开 `http://192.168.1.1:8989` 即可测 LAN 吞吐；另含 `iperf3` |
| 计划任务 | LuCI **系统 → 计划任务**（busybox crond 已启用） |
| 磁盘管理 | `luci-app-diskman`（分区/格式化/S.M.A.R.T.） |
| 挂载点 | `block-mount` + LuCI **系统 → 挂载点** |
| QoS | `luci-app-sqm`（cake/fq_codel）+ `kmod-sched-cake` |
| 网络唤醒 | `luci-app-wol` |
| FullCone-NAT | `kmod-nft-fullcone` + 打过补丁的 **nftables 用户态**和 **firewall4**；`/etc/config/firewall` 里 `option fullcone '1'` 默认开启 |
| 流量卸载 | 防火墙默认 `flow_offloading=1`（软件卸载） |
| 代理工具 | `dae`（eBPF 核心）+ `daed`（Web 面板）+ `luci-app-daede` 统一管理 |
| 多 WAN | `luci-app-mwan3`（**已安装但默认不启用**，见下方"IPv6 不通"） |
| 端口聚合 | `proto-bonding` + `kmod-bonding`（LACP/主备，UCI 配置，见下） |
| 网络共享 | `luci-app-samba4`（SMB）+ `luci-app-openlist`（WebDAV + 网盘聚合） |
| 主题 | `luci-theme-footstrap`（25.12 官方 luci feed 内置） |
| CPU/温度 | LuCI 概览自带 CPU 占用；`luci-app-temp-status` 在状态页显示温度；`luci-app-statistics` 出曲线图 |
| IPTV | `igmpproxy` + `udpxy` + `luci-app-omcproxy` / `luci-app-udpxy` |
| 其它 | `luci-app-ttyd` 网页终端、`luci-app-nlbwmon` 流量统计、`irqbalance`、`kmod-tcp-bbr` |

### 端口聚合（bonding）配置示例

LuCI 暂无 bonding 的图形界面，用 UCI 配置（示例：eth1+eth2 做 LACP）：

```sh
uci set network.bond0=device
uci set network.bond0.name='bond0'
uci set network.bond0.type='bonding'
uci set network.bond0.mode='802.3ad'
uci add_list network.bond0.slaves='eth1'
uci add_list network.bond0.slaves='eth2'
uci set network.brlan.device='bond0'    # 把 br-lan 改挂到 bond0 上
uci commit network
/etc/init.d/network restart
```

---

## 六、转发性能：怎么跑到 2.5G

已经做的：

- **软件流量卸载**（`flow_offloading=1`）——N3160 跑满 2.5G 的关键，走 conntrack 快路径绕开完整防火墙栈；
- **TCP BBR** + `fq` 队列 + 加大收发缓冲（`/etc/sysctl.d/10-mimo-net.conf`）；
- **irqbalance** 把 4 张网卡的中断分散到 4 个核心（`igc` 每口默认多队列）；
- `kmod-igc` 为 x86/64 默认内置，i226-V 开箱即用。

需要注意的取舍：

- **SQM/QoS 与流量卸载互斥**。开了 SQM 整形，卸载会失效、吞吐掉到 ~1 Gbps 级别。要么"跑满带宽"（卸载开、SQM 关），要么"低延迟/不 bufferbloat"（SQM 开、卸载关）。默认配置是**卸载开、SQM 未启用**，SQM 只在需要时去 LuCI 里开。
- **单口 2.5G 全双工约需 5 Gb/s**，而每口 PCIe 只有 x1 5.0GT/s（≈4 Gb/s）可用，所以单口实测通常落在 2.2~2.4 Gbps，这是硬件上限，不是固件问题。
- 实测建议：`iperf3 -s` 在路由器，另一台机器 `iperf3 -c 192.168.1.1 -P 4`；或用 librespeed 页面点开始。
- 想让某口协商到 2500Mb/s：`ethtool eth1` 查看，必要时 `ethtool -s eth1 speed 2500 duplex full autoneg on`。

---

## 七、本地编译（WSL Debian）

已在本机 WSL 的 Debian 13 上验证。依赖见 `diy/prepare.sh` 注释；缺的用 apt 补。

```sh
# 1. 取源码（示例版本 v25.12.6）
git clone --depth 1 -b v25.12.6 https://github.com/openwrt/openwrt.git ~/openwrt

# 2. 应用本项目的 feeds / 第三方包 / 补丁 / 配置
bash diy/prepare.sh ~/openwrt

# 3. 编译（16 并行，2G 内存机器上编译机建议 16~24 并行）
JOBS=16 bash diy/build.sh ~/openwrt
```

产物：`~/openwrt/bin/targets/x86/64/*.img.gz`

单独调某项配置：

```sh
cd ~/openwrt && make menuconfig     # 改完记得把改动同步回 configs/seed.config
```

> OpenWrt 25.12 已改用 **apk** 作为包管理器（`apk add/del/info`），不再是 opkg。

### WSL 特有的一个坑（`build.sh` 已处理）

WSL 会把 Windows 的 `PATH` 透传进 Linux，如果其中有带空格的目录（比如 `…/Xiaomi MiMo/office-cli/bin`），
GNU `find -execdir` 会把它当成"不安全的相对路径"而直接报错，表现为 `package/install` 阶段莫名失败：

```
find: The relative path 'MiMo/office-cli/bin' is included in the PATH environment variable, which is insecure ...
```

`diy/build.sh` 会先把含空格的 PATH 项剔掉再编译。

---

## 八、GitHub Actions 自动编译

`.github/workflows/build.yml` 做三件事：

1. **push 到 main** 触发一次；
2. **每天定时**（UTC 19:23）用 `git ls-remote` 查 OpenWrt 最新稳定 tag，**只有出现新版本才编译**（已存在同名 Release 则跳过）；
3. **手动触发**可指定版本号，`force=true` 可强制重编。

产物以 `x86-64-v25.12.6` 这类 tag 发布到 Releases，含 `.img.gz`、manifest 和 `sha256sums.txt`。

### feeds 策略（自动跟版本 + 自动跟最新 daede）

`diy/prepare.sh` 不写死 feeds，而是：

- **官方 feeds**：直接复用该 OpenWrt 版本自带的 `feeds.conf.default`（自带钉版），所以换成 25.12.7 时 packages/luci/routing/telephony 会自动对应新版本；
- **第三方 feed**：`diy/feeds-extra.conf` 里的 `daede` **不钉 commit**，每次编译都 `feeds update` 拉取 `kenzok8/openwrt-daede` 最新提交——也就是说 OpenWrt 发新版触发的那一轮编译，用的就是当时最新的 `luci-app-daede` / `dae` / `daed`；
- 默认 Go 版本会自动抬到 feed 里可用的最高 `golang1.x`（daed 的 go.mod 要求较新的 Go，钉死版本会在上游升级后失败）。

万一上游某次提交把编译搞挂，把 `diy/feeds-extra.conf` 里那行临时改成钉 commit 即可（文件里有示例）。

启用步骤：

1. 新建 GitHub 仓库，把本目录推上去（`main` 分支）；
2. 仓库 **Settings → Actions → General → Workflow permissions** 选 **Read and write**；
3. 需要时手动跑一次 **Actions → Build OpenWrt x86-64 Firmware → Run workflow**。

首次编译在 4 核 runner 上约 2~3 小时（含 BTF 调试信息，内核编译偏慢）。

---

## 九、目录结构

```
.
├── configs/seed.config              # 追加到 .config 的配置片段
├── diy/
│   ├── feeds-extra.conf             # 额外 feed（daede，不钉 commit，跟随上游最新）
│   ├── prepare.sh                   # feeds / 第三方包 / 补丁 / 配置
│   └── build.sh                     # 编译
├── package/mimo-tools/              # 自制包
│   └── files/
│       ├── usr/sbin/install-to-disk # quickstart 安装器
│       ├── usr/sbin/expand-rootfs   # 根分区扩容
│       ├── etc/uci-defaults/98-mimo-network   # eth0=WAN，其余=LAN
│       ├── etc/uci-defaults/99-mimo-tuning    # 卸载/FullCone/主题/服务
│       └── etc/sysctl.d/10-mimo-net.conf      # BBR、缓冲
├── patches/
│   ├── libnftnl/                    # nft 表达式枚举（fullcone）
│   ├── nftables/                    # nft 用户态 fullcone 语句
│   ├── firewall4/                   # option fullcone 开关（后三者取自 ImmortalWrt，已适配 25.12）
│   └── x86/                         # ESP 分区类型、bpf.mk 回退宿主 clang
├── thirdparty/                      # 三个非官方包（源码内置，版本可复现）
│   ├── nft-fullcone/                # FullCone-NAT 内核模块
│   ├── luci-app-diskman/            # 磁盘管理
│   └── luci-app-temp-status/        # 温度显示
└── .github/workflows/build.yml      # CI
```

第三方包来源与版本：

| 包 | 来源 | commit |
| --- | --- | --- |
| nft-fullcone | `sbwml/nft-fullcone` | `3557cdc5` |
| luci-app-diskman | `lisaac/luci-app-diskman` | `c20df1d4` |
| luci-app-temp-status | `gSpotx2f/luci-app-temp-status` | `6d127817` |
| dae/daed/luci-app-daede | `kenzok8/openwrt-daede`（feeds 钉住） | `cb08e7d2` |

---

## 十、常见问题

**刷完进不去 192.168.1.1？**
确认网线插在 eth1/eth2/eth3（LAN 口），eth0 是 WAN。可用网页终端或串口 `ip a` 确认。

**Web 刷机报错或刷完不启动？**
走方式 B：U 盘启动后 `quickstart` 重刷。这也是本项目内置安装器的意义。

**能不能保留配置升级？**
可以，但跨大版本或改动分区后不保证。日常升级建议"不保留配置"重刷，然后把 `/etc/config` 备份恢复。

**保留配置升级后，改过的 LAN IP / PPPoE 被改回默认了？**

`mimo-tools 1.0-r3` 之前的问题：「保留配置」升级时 `/etc/config` 会从备份恢复，但镜像里新带的
`/etc/uci-defaults/` 脚本仍会在首次启动执行一次。旧版 `98-mimo-network` 是无条件写
`lan=192.168.1.1`、`wan=dhcp`，于是刚恢复回来的配置又被它覆盖了。
r3 起改为**只在接口不存在时创建**（`lan` 与 `wan` 都已存在就直接退出），升级不会动已有配置。
同理 `99-mimo-tuning` 也不再覆盖你已经改过的 `flow_offloading` / `fullcone` / 主题设置。

**温度显示不出来？**
Braswell 没有 coretemp，温度来自 ACPI 热区。`cat /sys/class/thermal/thermal_zone0/temp` 有值即正常（除 1000 为摄氏度）。

**IPv6 客户端有地址但完全出不去？（重要）**

先查这条：

```sh
ip -6 rule show
```

如果看到类似：

```
4200000000:  from 240e:xxxx:xxxx:xxxx::1/64 iif br-lan unreachable
```

就是 **mwan3** 插的兜底规则：它自带配置只跟踪 IPv4 的 `wan`（`wan6` 的 `enabled` 是 `0`），IPv6 既不在它的路由表里、又被这条 `unreachable` 规则拉黑，表现为「PC 有全球地址、有默认网关、有 DNS，但什么都连不上，路由器自己也 `ping6` 不通」。

```sh
/etc/init.d/mwan3 stop
/etc/init.d/mwan3 disable
```

关掉后 IPv6 立即恢复。**需要多 WAN 时**再启用，并且务必同时打开 IPv6 跟踪，否则会复现：

```sh
uci set mwan3.wan6.enabled='1'
uci commit mwan3
/etc/init.d/mwan3 enable && /etc/init.d/mwan3 start
```

本仓库的 `99-mimo-tuning` 已经把 mwan3 默认关掉了（并预先把 `mwan3.wan6.enabled` 设为 1），所以新固件不会再踩这个坑。

**FullCone-NAT 生效了吗？**
```sh
nft list ruleset | grep -i fullcone     # 应能看到 fullcone 规则
lsmod | grep fullcone                   # 应有 nft_fullcone
fw4 print | grep fullcone
```
FullCone 是**全局开关**（`/etc/config/firewall` 的 `defaults` 段）：`option fullcone '1'` / `option fullcone6 '0'`。
想关掉：`uci set firewall.@defaults[0].fullcone='0' && /etc/init.d/firewall reload`。
firewall4 启动时会用 `nft -c` 自检，若内核/nft 不支持会自动关闭并打一条 `nft_try_fullcone failed` 警告——看到这条说明 fullcone 没生效。
