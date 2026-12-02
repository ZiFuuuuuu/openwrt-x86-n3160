#!/bin/sh
# 登录提示：固件安装工具的入口
[ -x /usr/sbin/install-to-disk ] || return 0

echo ""
echo "  把本固件安装到内置硬盘： quickstart   （或 install-to-disk）"
echo "  查看磁盘与镜像信息：     install-to-disk -l"
echo ""
