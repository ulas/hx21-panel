#!/bin/sh
# hx21-panel kaldırma betiği (OpenWrt).
# Kullanım:
#   Yerel:            sh uninstall.sh
#   GitHub (tek satır): wget -qO- https://raw.githubusercontent.com/ulas/hx21-panel/main/uninstall.sh | sh
# Varsayılan: hx21-panel kaldırılır ve LuCI web arayüzü GERİ KURULUR (internet gerekir).
# Seçenek:
#   SKIP_LUCI=1  → LuCI'yi geri KURMA (yalnız hx21-panel'i kaldır)
set -e

WWW="/www/panel"
ACL="/usr/share/rpcd/acl.d/hx21-panel.json"
SKIP_LUCI="${SKIP_LUCI:-0}"

say() { echo "[hx21-panel] $*"; }

if command -v apk >/dev/null 2>&1; then PM=apk
elif command -v opkg >/dev/null 2>&1; then PM=opkg
else echo "apk/opkg yok" >&2; exit 1; fi

pm_update() { [ "$PM" = apk ] && apk update >/dev/null 2>&1 || opkg update >/dev/null 2>&1 || true; }
pm_add() { [ "$PM" = apk ] && apk add "$@" || opkg install "$@"; }

# ── 1) hx21-panel dosyalarını kaldır ──────────────────────────────────
say "hx21-panel dosyaları kaldırılıyor"
rm -rf "$WWW"
rm -f "$ACL"
# kök yönlendirmeyi kaldır (yalnız bizim koyduğumuz redirect ise)
if [ -f /www/index.html ] && grep -q "url=/panel/" /www/index.html 2>/dev/null; then
  rm -f /www/index.html
fi

# ── 2) LuCI web arayüzünü geri kur ────────────────────────────────────
if [ "$SKIP_LUCI" = "0" ]; then
  say "LuCI geri kuruluyor (internet gerekir)…"
  pm_update
  if pm_add luci; then
    say "LuCI kuruldu."
    # kök index_page'i LuCI'nin beklediği cgi-bin/luci'ye geri al
    uci -q delete uhttpd.main.index_page 2>/dev/null || true
    uci add_list uhttpd.main.index_page='cgi-bin/luci'
    uci commit uhttpd
  else
    say "UYARI: LuCI kurulamadı (internet/paket deposu?). Elle: $PM install luci"
  fi
else
  say "SKIP_LUCI=1 → LuCI kurulmuyor."
fi

# ── 3) servisleri yenile ──────────────────────────────────────────────
rm -f /tmp/luci-indexcache /tmp/luci-modulecache/* 2>/dev/null || true
/etc/init.d/rpcd restart 2>/dev/null || true
/etc/init.d/uhttpd restart 2>/dev/null || true

IP="$(uci -q get network.lan.ipaddr 2>/dev/null || echo 192.168.1.1)"
say "Kaldırma tamam."
[ "$SKIP_LUCI" = "0" ] && say "LuCI arayüzü: http://$IP/ (veya http://$IP/cgi-bin/luci)"
