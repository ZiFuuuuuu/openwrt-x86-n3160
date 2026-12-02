#!/bin/bash
#
# 编译固件
#
# 用法: ./diy/build.sh [OpenWrt 源码目录]
#   环境变量 JOBS 控制并行度（默认 CPU 核数）
#
set -euo pipefail

OWRT="${1:-$HOME/openwrt}"
JOBS="${JOBS:-$(nproc)}"

# WSL 会把 Windows 的 PATH 透传进来，其中含空格的目录（如 "Xiaomi MiMo"）会被
# GNU find 判定为"不安全的相对路径"，导致 `find -execdir` 在 package/install 阶段直接报错。
# 这里把含空格的 PATH 项剔除。
PATH=$(printf '%s' "$PATH" | awk -v RS=: 'index($0," ")==0' ORS=:)
PATH=${PATH%:}
export PATH

[ -f "$OWRT/.config" ] || { echo "请先运行 diy/prepare.sh" >&2; exit 1; }

cd "$OWRT"

echo "==> 下载源码包（-j$JOBS）"
make -j"$JOBS" download

echo "==> 开始编译（-j$JOBS），日志: $OWRT/build.log"
if ! make -j"$JOBS" 2>&1 | tee -a build.log; then
	# OpenWrt 的 -j 输出里经常看不到具体包的报错，失败后用 -j1 V=s 复现第一个错误
	echo
	echo "==> 编译失败，用 -j1 V=s 复现第一个错误（末尾 150 行）"
	make -j1 V=s 2>&1 | tail -150 | tee -a build.log
	exit 1
fi

echo
echo "==> 生成的固件："
find bin/targets/x86/64 -maxdepth 1 -type f \
	\( -name '*.img.gz' -o -name '*.img' -o -name '*.manifest' -o -name 'sha256sums' \) \
	-printf '%12s  %p\n' | sort -k2
