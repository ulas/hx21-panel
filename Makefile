# OpenWrt paket tanımı (feeds/SDK ile .apk/.ipk üretmek için).
# Önce web arayüzünü derleyin:  cd web && npm ci && npm run build
# Sonra: package/hx21-panel olarak kopyalayıp  make package/hx21-panel/compile

include $(TOPDIR)/rules.mk

PKG_NAME:=hx21-panel
PKG_VERSION:=2.3.0
PKG_RELEASE:=1
PKG_LICENSE:=MIT
PKG_MAINTAINER:=Sekonic <github.com/ulas>

include $(INCLUDE_DIR)/package.mk

define Package/hx21-panel
  SECTION:=utils
  CATEGORY:=Administration
  TITLE:=hx21-panel - hafif OpenWrt yönetim arayüzü
  DEPENDS:=+rpcd +rpcd-mod-ucode +ucode-mod-fs +ucode-mod-uci +ucode-mod-ubus +ucode-mod-uloop +uhttpd +uhttpd-mod-ubus +cgi-io
  PKGARCH:=all
endef

define Package/hx21-panel/description
  Vue 3 tabanlı, LuCI'den bağımsız yönetim arayüzü. Backend tek bir rpcd ucode
  eklentisidir; ek servis çalıştırmaz.
endef

define Package/hx21-panel/conffiles
/etc/config/hx21
endef

define Build/Compile
endef

define Package/hx21-panel/install
	$(CP) ./root/* $(1)/
endef

define Package/hx21-panel/postinst
#!/bin/sh
[ -n "$${IPKG_INSTROOT}" ] && exit 0
uci -q get uhttpd.main.ubus_prefix >/dev/null || { uci set uhttpd.main.ubus_prefix=/ubus; uci commit uhttpd; }
[ -e /www/index.html ] && ! grep -q hx21-panel /www/index.html && cp /www/index.html /www/index.html.luci
cp /www/hx21/index.html /www/index.html
uci -q delete uhttpd.main.index_page; uci add_list uhttpd.main.index_page=index.html; uci commit uhttpd
/etc/init.d/hx21 enable
/etc/init.d/rpcd restart
/etc/init.d/uhttpd restart
exit 0
endef

$(eval $(call BuildPackage,hx21-panel))
