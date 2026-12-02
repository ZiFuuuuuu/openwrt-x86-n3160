#!/bin/bash
#
# 准备 OpenWrt 源码树：feeds、第三方包、补丁、.config
#
# 用法: ./diy/prepare.sh [OpenWrt 源码目录]
#       默认 $HOME/openwrt
#
set -euo pipefail

REPO_DIR="$(cd "$(dirname "$0")/.." && pwd)"
OWRT="${1:-$HOME/openwrt}"

[ -d "$OWRT/.git" ] || { echo "找不到 OpenWrt 源码目录: $OWRT" >&2; exit 1; }

log() { printf '\033[32m[DIY]\033[0m %s\n' "$*"; }

# ---------------------------------------------------------------- 1. feeds
log "生成 feeds.conf（官方 feed 用该版本自带的钉版，额外 feed 跟随上游最新）"
cp "$OWRT/feeds.conf.default" "$OWRT/feeds.conf"
printf '\n' >> "$OWRT/feeds.conf"
# scripts/feeds 用 s/#.+$// 去注释，单独一个 "#" 会被判语法错误，这里顺手过滤掉
grep -v '^#$' "$REPO_DIR/diy/feeds-extra.conf" >> "$OWRT/feeds.conf"

log "更新 feeds（首次较慢）"
cd "$OWRT"
./scripts/feeds update -a
./scripts/feeds install -a

# dae / daed 的 go.mod 要求较新的 Go，把 feed 里的默认 Go 版本抬到可用的最高版本
GO_VALUES="$OWRT/feeds/packages/lang/golang/golang-values.mk"
GO_MAX="$(ls -d "$OWRT"/feeds/packages/lang/golang/golang1.* 2>/dev/null | sed 's|.*/golang||' | sort -V | tail -1)"
if [ -n "$GO_MAX" ] && grep -q '^GO_DEFAULT_VERSION:=' "$GO_VALUES"; then
	GO_CUR="$(sed -n 's/^GO_DEFAULT_VERSION:=//p' "$GO_VALUES")"
	if [ "$GO_CUR" != "$GO_MAX" ]; then
		log "  默认 Go 版本 $GO_CUR -> $GO_MAX"
		sed -i "s/^GO_DEFAULT_VERSION:=.*/GO_DEFAULT_VERSION:=$GO_MAX/" "$GO_VALUES"
	fi
fi

# daed 的 init 脚本在镜像构建阶段会 source 设备上的绝对路径文件，导致 package/install 失败
DAED_INIT="$OWRT/feeds/daede/daed/files/daed.init"
if grep -qx '\. /usr/share/daed/cleanup\.sh' "$DAED_INIT" 2>/dev/null; then
	log "  修补 daed init 的 cleanup.sh 引用"
	python3 - "$DAED_INIT" <<'PY'
import sys, pathlib
p = pathlib.Path(sys.argv[1])
s = p.read_text()
old = ". /usr/share/daed/cleanup.sh\n"
new = ('[ -z "$IPKG_INSTROOT" ] && [ -f /usr/share/daed/cleanup.sh ] && '
       '. /usr/share/daed/cleanup.sh\n')
p.write_text(s.replace(old, new, 1))
PY
fi

# ---------------------------------------------------------------- 2. 第三方包
log "拷入第三方包"
install_pkg() {
	local src="$1" dst="$2"
	rm -rf "$OWRT/$dst"
	mkdir -p "$OWRT/$(dirname "$dst")"
	cp -a "$src" "$OWRT/$dst"
}

install_pkg "$REPO_DIR/thirdparty/nft-fullcone"          "package/kernel/nft-fullcone"
install_pkg "$REPO_DIR/thirdparty/luci-app-diskman"      "package/luci-app-diskman"
install_pkg "$REPO_DIR/thirdparty/luci-app-temp-status"  "package/luci-app-temp-status"

# ---------------------------------------------------------------- 3. 自制包
log "拷入 mimo-tools"
install_pkg "$REPO_DIR/package/mimo-tools" "package/mimo-tools"

# ---------------------------------------------------------------- 4. 补丁
log "应用补丁"

# 4.1 FullCone-NAT：libnftnl + nftables 用户态支持 fullcone 语句，firewall4 支持 option fullcone
for pkg in libnftnl nftables firewall4; do
	case "$pkg" in
		libnftnl)  dst="$OWRT/package/libs/libnftnl/patches" ;;
		nftables)  dst="$OWRT/package/network/utils/nftables/patches" ;;
		firewall4) dst="$OWRT/package/network/config/firewall4/patches" ;;
	esac
	mkdir -p "$dst"
	cp -f "$REPO_DIR/patches/$pkg/"*.patch "$dst/"
done

# 4.2 源码树补丁（EFI 分区类型、bpf.mk 回退到宿主 clang 等）
for p in "$REPO_DIR/patches/x86/"*.patch; do
	base="$(basename "$p")"
	if patch -p1 -d "$OWRT" -R --dry-run -s -f < "$p" >/dev/null 2>&1; then
		log "  已应用，跳过: $base"
	else
		patch -p1 -d "$OWRT" < "$p"
	fi
done

# ---------------------------------------------------------------- 5. 配置
log "生成 .config"
cd "$OWRT"
[ -f .config ] && cp .config ".config.bak.$$"
: > .config
cat "$REPO_DIR/configs/seed.config" >> .config
make defconfig

log "配置完成，关键项："
grep -E '^CONFIG_(TARGET_PROFILE|TARGET_ROOTFS_PARTSIZE|GRUB_EFI_IMAGES|KERNEL_DEBUG_INFO_BTF|KERNEL_XDP_SOCKETS|PACKAGE_daed|PACKAGE_luci-app-daede|PACKAGE_luci-theme-footstrap)=' .config || true
