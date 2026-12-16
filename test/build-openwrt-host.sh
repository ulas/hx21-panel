#!/bin/sh
# Test ortamı için OpenWrt bileşenlerini (x86 Linux) /opt/owrt altına derler.
# Gerekenler: gcc cmake make git libjson-c-dev
set -e
P=/opt/owrt; W=${1:-/tmp/owrt-src}; mkdir -p "$W" "$P"; cd "$W"
for r in libubox ubus uci rpcd uhttpd; do [ -d $r ] || git clone -q https://github.com/openwrt/$r.git; done
[ -d ucode ] || git clone -q https://github.com/jow-/ucode.git
# OpenWrt 25.12 paketlerindeki commit'ler (router'dakiyle birebir)
for x in "ucode b885dd0fe1e974551fb1233ca5f3aa74d80b74d9" "rpcd d99f703e4035d03fbcfbada3cb697db346c2b984" "uhttpd 93b05e0b65d91c23c5aa8fdde378df1f174ec71d"; do
	set -- $x; (cd $1 && git fetch -q --unshallow 2>/dev/null; git fetch -q origin $2 2>/dev/null; git checkout -q $2)
done
b() { d=$1; shift; mkdir -p $d/build; (cd $d/build && cmake .. -DCMAKE_INSTALL_PREFIX=$P -DCMAKE_PREFIX_PATH=$P \
  -DCMAKE_C_FLAGS="-I$P/include -Wno-error" -DCMAKE_EXE_LINKER_FLAGS="-L$P/lib -Wl,-rpath,$P/lib" \
  -DCMAKE_SHARED_LINKER_FLAGS="-L$P/lib -Wl,-rpath,$P/lib" -DCMAKE_MODULE_LINKER_FLAGS="-L$P/lib -Wl,-rpath,$P/lib" "$@" >/dev/null \
  && make -j2 >/dev/null && make install >/dev/null) && echo "OK $d"; }
b libubox -DBUILD_LUA=OFF -DBUILD_EXAMPLES=OFF
b ubus -DBUILD_LUA=OFF -DBUILD_EXAMPLES=OFF
b uci -DBUILD_LUA=OFF
b ucode -DUBUS_SUPPORT=ON -DUCI_SUPPORT=ON -DULOOP_SUPPORT=ON -DRTNL_SUPPORT=OFF -DNL80211_SUPPORT=OFF -DDEBUG_SUPPORT=OFF -DLOG_SUPPORT=OFF -DDIGEST_SUPPORT=OFF
b rpcd -DFILE_SUPPORT=ON -DIWINFO_SUPPORT=OFF -DRPCSYS_SUPPORT=ON -DUCODE_SUPPORT=ON
b uhttpd -DLUA_SUPPORT=OFF -DUCODE_SUPPORT=OFF -DTLS_SUPPORT=OFF -DUBUS_SUPPORT=ON
