#
# MiMo firmware helper package
#
# 提供：
#   /usr/sbin/install-to-disk  把固件镜像写入内置硬盘（U 盘启动后使用）
#   /usr/sbin/quickstart       同上（兼容 iStoreOS 的使用习惯）
#   /usr/sbin/expand-rootfs    把根分区扩展到整块硬盘
#
include $(TOPDIR)/rules.mk

PKG_NAME:=mimo-tools
PKG_VERSION:=1.0
# 注意：改动 files/ 下的任何内容后，PKG_RELEASE 必须 +1，
# 否则 package/install 会因为版本号未变而跳过、镜像里还是旧文件。
PKG_RELEASE:=3
PKG_LICENSE:=GPL-2.0
PKG_MAINTAINER:=mimo

include $(INCLUDE_DIR)/package.mk

define Package/mimo-tools
  SECTION:=utils
  CATEGORY:=Utilities
  TITLE:=MiMo firmware helpers (install-to-disk / tuning defaults)
  DEPENDS:=+parted +e2fsprogs +blkid +block-mount +coreutils +grep +sed
  PKGARCH:=all
endef

define Package/mimo-tools/description
  Helpers shipped with the MiMo x86 firmware: write the firmware image to an
  internal disk from a USB-booted system, grow the root filesystem, and apply
  first-boot network / performance defaults.
endef

define Build/Compile
endef

define Package/mimo-tools/install
	$(INSTALL_DIR) $(1)/usr/sbin
	$(INSTALL_BIN) ./files/usr/sbin/install-to-disk $(1)/usr/sbin/install-to-disk
	$(LN) install-to-disk $(1)/usr/sbin/quickstart
	$(INSTALL_BIN) ./files/usr/sbin/expand-rootfs $(1)/usr/sbin/expand-rootfs

	$(INSTALL_DIR) $(1)/etc/profile.d
	$(INSTALL_BIN) ./files/etc/profile.d/99-mimo-hint.sh $(1)/etc/profile.d/99-mimo-hint.sh

	$(INSTALL_DIR) $(1)/etc/uci-defaults
	$(INSTALL_BIN) ./files/etc/uci-defaults/98-mimo-network $(1)/etc/uci-defaults/98-mimo-network
	$(INSTALL_BIN) ./files/etc/uci-defaults/99-mimo-tuning $(1)/etc/uci-defaults/99-mimo-tuning

	$(INSTALL_DIR) $(1)/etc/sysctl.d
	$(INSTALL_DATA) ./files/etc/sysctl.d/10-mimo-net.conf $(1)/etc/sysctl.d/10-mimo-net.conf

	$(INSTALL_DIR) $(1)/etc/mimo
endef

$(eval $(call BuildPackage,mimo-tools))
