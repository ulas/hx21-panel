#!/bin/sh
# hx21-panel kurulum betiği (OpenWrt).
# Kullanım:
#   Yerel (çıkarılmış arşivden):   sh install.sh
#   GitHub (tek satır):            wget -qO- https://raw.githubusercontent.com/ulas/hx21-panel/main/install.sh | sh
# Seçenekler (ortam değişkeni):
#   KEEP_LUCI=1  → LuCI web arayüzünü KALDIRMA (varsayılan: kaldırılır)
set -e

REPO="https://raw.githubusercontent.com/ulas/hx21-panel/main"
WWW="/www/ui"
ACL="/usr/share/rpcd/acl.d/hx21-panel.json"
KEEP_LUCI="${KEEP_LUCI:-0}"

say() { echo "[hx21-panel] $*"; }
die() { echo "[hx21-panel] HATA: $*" >&2; exit 1; }

# ── paket yöneticisi (OpenWrt 25.12+ apk, öncesi opkg) ────────────────
if command -v apk >/dev/null 2>&1; then PM=apk
elif command -v opkg >/dev/null 2>&1; then PM=opkg
else die "apk/opkg bulunamadı."; fi

pm_update() { [ "$PM" = apk ] && apk update >/dev/null 2>&1 || opkg update >/dev/null 2>&1 || true; }
pm_installed() {
  if [ "$PM" = apk ]; then apk info 2>/dev/null | grep -qx "$1"
  else opkg list-installed 2>/dev/null | awk '{print $1}' | grep -qx "$1"; fi
}
pm_add() { [ "$PM" = apk ] && apk add "$@" || opkg install "$@"; }
pm_del() {
  if [ "$PM" = apk ]; then apk del "$@" 2>/dev/null || true
  else opkg remove --force-removal-of-dependent-packages "$@" 2>/dev/null || true; fi
}

fetch() { # fetch <url> <out>
  wget -qO "$2" "$1" 2>/dev/null \
    || uclient-fetch -qO "$2" "$1" 2>/dev/null \
    || wget --no-check-certificate -qO "$2" "$1" 2>/dev/null \
    || die "İndirilemedi: $1"
}

# ── 1) gereksinimler (hx21-panel backend bağımlılıkları) ──────────────
need="uhttpd-mod-ubus rpcd-mod-luci iwinfo"
miss=""
for p in $need; do pm_installed "$p" || miss="$miss $p"; done
if [ -n "$miss" ]; then
  say "Gereksinimler kuruluyor:$miss"
  pm_update
  pm_add $miss || die "Gereksinimler kurulamadı:$miss"
fi

# ── 2) web dosyaları: yerel dist varsa onu, yoksa GitHub'dan ──────────
SELF_DIR="$(cd "$(dirname "$0")" 2>/dev/null && pwd || echo '')"
rm -rf "$WWW"; mkdir -p "$WWW"
if [ -n "$SELF_DIR" ] && [ -d "$SELF_DIR/dist" ]; then
  say "Yerel dist kopyalanıyor → $WWW"
  cp -r "$SELF_DIR/dist/." "$WWW/"
  [ -f "$SELF_DIR/files/usr/share/rpcd/acl.d/hx21-panel.json" ] \
    && cp "$SELF_DIR/files/usr/share/rpcd/acl.d/hx21-panel.json" "$ACL"
else
  say "GitHub'dan indiriliyor → $WWW"
  tmp="$(mktemp -d)"
  fetch "$REPO/dist.tar.gz" "$tmp/dist.tar.gz"
  tar -xzf "$tmp/dist.tar.gz" -C "$WWW" || die "dist.tar.gz açılamadı."
  fetch "$REPO/files/usr/share/rpcd/acl.d/hx21-panel.json" "$ACL"
  rm -rf "$tmp"
fi
[ -f "$WWW/index.html" ] || die "Web dosyaları eksik (index.html yok)."

# ── 3) kök yönlendirme: / → /ui/  (LuCI gidince kök boş kalmasın) ──
# eski /www/panel (önceki taban) varsa temizle
rm -rf /www/panel 2>/dev/null || true
cat > /www/index.html <<'EOF'
<!doctype html><html lang="tr"><head><meta charset="utf-8">
<meta http-equiv="refresh" content="0; url=/ui/">
<script>location.replace("/ui/");</script>
<title>hx21-panel</title></head>
<body><a href="/ui/">hx21-panel &rarr;</a></body></html>
EOF

# ── 4) uhttpd: /ubus açık + kökte index.html servis edilsin ───────────
# ubus köprüsü
uci -q get uhttpd.main.ubus_prefix >/dev/null 2>&1 || uci set uhttpd.main.ubus_prefix='/ubus'
# index_page'i temizle ve index.html'e ayarla. LuCI, index_page'i
# 'cgi-bin/luci'ye kuruyordu; LuCI gidince o dosya olmadığından kök boş
# kalıyor / dizin listesi çıkıyordu. Sıfırlayıp index.html'e sabitliyoruz.
uci -q delete uhttpd.main.index_page 2>/dev/null || true
uci add_list uhttpd.main.index_page='index.html'
# dizin listelemeyi kapat: index.html yoksa bile kök dosya listesi göstermesin
uci set uhttpd.main.no_dirlists='1'
uci commit uhttpd

# ── 5) LuCI web arayüzünü kaldır (backend ubus/rpcd KORUNUR) ──────────
if [ "$KEEP_LUCI" = "0" ]; then
  if [ "$PM" = apk ]; then
    luci_pkgs="$(apk info 2>/dev/null | grep '^luci' || true)"
  else
    luci_pkgs="$(opkg list-installed 2>/dev/null | awk '{print $1}' | grep '^luci' || true)"
  fi
  if [ -n "$luci_pkgs" ]; then
    say "LuCI web arayüzü kaldırılıyor (rpcd-mod-luci/uhttpd-mod-ubus/iwinfo korunur):"
    echo "$luci_pkgs" | tr '\n' ' '; echo
    pm_del $luci_pkgs
  else
    say "LuCI zaten kurulu değil."
  fi
else
  say "KEEP_LUCI=1 → LuCI korunuyor."
fi

# ── 6) servisleri yenile ──────────────────────────────────────────────
rm -f /tmp/luci-indexcache /tmp/luci-modulecache/* 2>/dev/null || true
/etc/init.d/rpcd restart 2>/dev/null || true
/etc/init.d/uhttpd restart 2>/dev/null || true

IP="$(uci -q get network.lan.ipaddr 2>/dev/null || echo 192.168.1.1)"
say "Kurulum tamam. → http://$IP/ui/  (root şifrenle giriş)"
[ "$KEEP_LUCI" = "0" ] && say "LuCI kaldırıldı. Geri kurmak için: sh uninstall.sh (internet gerekir)."
