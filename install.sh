#!/bin/sh
# hx21-panel 2 kurulum betiği (OpenWrt 23.05+ / 24.10 / 25.12)
#
#   wget -qO- https://raw.githubusercontent.com/ulas/hx21-panel/main/install.sh | sh
#   (ya da çıkarılmış arşiv içinden:  sh install.sh)
#
# Ne yapar:
#   • Panelin ihtiyaç duyduğu paketleri kurar ve korumaya alır
#     (rpcd, rpcd-mod-ucode, ucode-mod-fs/uci/ubus/uloop, uhttpd, uhttpd-mod-ubus, cgi-io, rpcd-mod-iwinfo)
#   • Paneli kurar; http://router/ adresinde açılır
#   • Panel backend'i doğrulandıktan sonra TÜM luci-* paketlerini kaldırır. Kaldırılan liste /etc/hx21-luci.list dosyasına
#     yazılır; uninstall.sh aynı paketleri geri kurar.
set -e

REPO="${HX21_REPO:-https://raw.githubusercontent.com/ulas/hx21-panel/main}"
LUCI_LIST=/etc/hx21-luci.list
say() { echo "[hx21] $*"; }
die() { echo "[hx21] HATA: $*" >&2; exit 1; }

[ -f /etc/openwrt_release ] || die "Bu betik OpenWrt üzerinde çalışır."
[ "$(id -u)" = 0 ] || die "root olarak çalıştırın."

if command -v apk >/dev/null 2>&1; then PM=apk; elif command -v opkg >/dev/null 2>&1; then PM=opkg; else die "apk/opkg yok."; fi

# kurulu paket adları (sürümsüz), satır satır
installed() {
	if [ "$PM" = apk ]; then sed -n 's/^P://p' /lib/apk/db/installed 2>/dev/null
	else opkg list-installed 2>/dev/null | awk '{print $1}'; fi
}
has_pkg() { installed | grep -qx "$1"; }
pm_add() { if [ "$PM" = apk ]; then apk add "$@"; else opkg install "$@"; fi; }
pm_update() { if [ "$PM" = apk ]; then apk update >/dev/null 2>&1 || true; else opkg update >/dev/null 2>&1 || true; fi; }
fetch() { uclient-fetch -qO "$2" "$1" 2>/dev/null || wget -qO "$2" "$1" 2>/dev/null || die "İndirilemedi: $1"; }

# ── 1) bağımlılıklar ──
need="rpcd rpcd-mod-ucode ucode-mod-fs ucode-mod-uci ucode-mod-ubus ucode-mod-uloop uhttpd uhttpd-mod-ubus cgi-io"
opt="rpcd-mod-iwinfo"
miss=""; for p in $need; do has_pkg "$p" || miss="$miss $p"; done
optmiss=""; for p in $opt; do has_pkg "$p" || optmiss="$optmiss $p"; done
if [ -n "$miss$optmiss" ]; then say "Paket listesi güncelleniyor…"; pm_update; fi
if [ -n "$miss" ]; then
	say "Gerekli paketler kuruluyor:$miss"
	pm_add $miss || die "Paketler kurulamadı:$miss (internet bağlantısını kontrol edin)"
fi
if [ -n "$optmiss" ]; then
	say "Wi-Fi tarama paketi kuruluyor:$optmiss"
	pm_add $optmiss >/dev/null 2>&1 || say "  kurulamadı, panel yine çalışır (Wi-Fi tarama kapalı olur)"
fi

# LuCI kaldırılırken bağımlılık olarak silinmesinler diye panel paketlerini
# "elle kurulmuş" olarak işaretle (apk: world listesine ekle; opkg: user bayrağı)
keep=""; for p in $need $opt; do has_pkg "$p" && keep="$keep $p"; done
if [ "$PM" = apk ]; then apk add $keep >/dev/null 2>&1 || die "Panel paketleri korumaya alınamadı:$keep"
else opkg flag user $keep >/dev/null 2>&1 || true; fi

# ── 2) panel dosyaları ──
SELF="$(cd "$(dirname "$0")" 2>/dev/null && pwd || true)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
if [ -n "$SELF" ] && [ -d "$SELF/root/www/hx21" ]; then
	SRC="$SELF/root"
	say "Yerel dosyalar kullanılıyor: $SRC"
else
	say "GitHub'dan indiriliyor…"
	fetch "$REPO/release/hx21-panel.tar.gz" "$TMP/p.tar.gz"
	tar -xzf "$TMP/p.tar.gz" -C "$TMP" || die "Arşiv açılamadı"
	SRC="$TMP/root"
fi
[ -f "$SRC/usr/share/rpcd/ucode/hx21.uc" ] || die "Paket eksik (hx21.uc yok)"

# eski hx21-panel v1 kalıntıları
rm -rf /www/ui /www/panel 2>/dev/null || true
rm -f /usr/share/rpcd/acl.d/hx21-panel.json /www/index.html.luci 2>/dev/null || true

rm -rf /www/hx21
mkdir -p /www/hx21 /usr/share/rpcd/ucode /usr/share/rpcd/acl.d
cp -r "$SRC/www/hx21/." /www/hx21/
# not: busybox'ta "install" komutu yok → cp + chmod
cp "$SRC/usr/share/rpcd/ucode/hx21.uc" /usr/share/rpcd/ucode/hx21.uc
chmod 0644 /usr/share/rpcd/ucode/hx21.uc   # rpcd herkese yazılabilir betiği yüklemez
cp "$SRC/usr/share/rpcd/acl.d/hx21.json" /usr/share/rpcd/acl.d/hx21.json
chmod 0644 /usr/share/rpcd/acl.d/hx21.json
cp "$SRC/etc/init.d/hx21" /etc/init.d/hx21
chmod 0755 /etc/init.d/hx21
[ -f /etc/config/hx21 ] || { cp "$SRC/etc/config/hx21" /etc/config/hx21; chmod 0644 /etc/config/hx21; }
/etc/init.d/hx21 enable >/dev/null 2>&1 || true

# ── 2b) backend'i LuCI'ye dokunmadan önce dene ──
# hata olursa LuCI yerinde kalır, web arayüzü kaybolmaz
/etc/init.d/rpcd restart
i=0; while [ $i -lt 10 ] && ! ubus list hx21 >/dev/null 2>&1; do sleep 1; i=$((i+1)); done
if ! ubus list hx21 >/dev/null 2>&1; then
	logread 2>/dev/null | grep -i 'ucode\|rpcd' | tail -5
	command -v ucode >/dev/null 2>&1 && ucode /usr/share/rpcd/ucode/hx21.uc 2>&1 </dev/null | grep -A6 -i 'error' | head -12
	die "Panel backend'i yüklenemedi; LuCI'ye dokunulmadı (yukarıdaki hatayı bildirin)"
fi
say "Backend doğrulandı"

# ── 3) LuCI'yi kaldır (tüm luci-* paketleri) ──
luci="$(installed | grep -E '^luci($|-)' | tr '\n' ' ')"
if [ -n "$luci" ]; then
	# listeyi sakla (yeniden kurulumda öncekilerle birleştir)
	{ [ -f "$LUCI_LIST" ] && cat "$LUCI_LIST"; echo "$luci" | tr ' ' '\n'; } | grep . | sort -u > "$LUCI_LIST.tmp"
	mv "$LUCI_LIST.tmp" "$LUCI_LIST"
	say "LuCI kaldırılıyor ($(echo $luci | wc -w) paket; liste: $LUCI_LIST)"
	if [ "$PM" = apk ]; then apk del $luci >/dev/null || die "LuCI kaldırılamadı"
	else opkg remove $luci >/dev/null || die "LuCI kaldırılamadı"; fi
	# panel paketleri yerinde mi?
	for p in $need; do has_pkg "$p" || die "$p LuCI ile birlikte silindi; tekrar çalıştırın"; done
else
	say "LuCI kurulu değil."
fi
rm -rf /tmp/luci-indexcache /tmp/luci-modulecache 2>/dev/null || true
# 25.12: LuCI uhttpd'ye ucode_prefix ile bağlanır; LuCI gidince bu satır boşa çıkar
for v in $(uci -q get uhttpd.main.ucode_prefix); do
	case "$v" in /cgi-bin/luci=*) uci -q del_list uhttpd.main.ucode_prefix="$v" ;; esac
done

# ── 4) panel ana sayfada: http://router/ ──
cp /www/hx21/index.html /www/index.html
uci -q delete uhttpd.main.index_page || true
uci add_list uhttpd.main.index_page='index.html'
uci set uhttpd.main.ubus_prefix='/ubus'
uci commit uhttpd

# ── 4b) firmware yükseltmede panel korunsun ──
# sysupgrade ayarları korurken yalnız /etc/sysupgrade.conf'ta listelenen dosyaları saklar
SUC=/etc/sysupgrade.conf
touch "$SUC"
sed -i '/# hx21-panel başla/,/# hx21-panel bitir/d' "$SUC"
cat >> "$SUC" <<'EOT'
# hx21-panel başla
/www/hx21/
/www/index.html
/usr/share/rpcd/ucode/hx21.uc
/usr/share/rpcd/acl.d/hx21.json
/etc/init.d/hx21
/etc/rc.d/S99hx21
/etc/hx21-luci.list
# hx21-panel bitir
EOT

# ── 5) servisleri yenile ──
/etc/init.d/rpcd restart
/etc/init.d/uhttpd restart
i=0; while [ $i -lt 10 ] && ! ubus list hx21 >/dev/null 2>&1; do sleep 1; i=$((i+1)); done

# ── 6) doğrulama ──
if ubus list hx21 >/dev/null 2>&1; then
	say "Backend hazır: $(ubus call hx21 ping 2>/dev/null | tr -d '\n\t ')"
else
	logread 2>/dev/null | grep -i 'ucode\|rpcd' | tail -5
	# sözdizimi/çalışma hatasını doğrudan göster
	command -v ucode >/dev/null 2>&1 && ucode /usr/share/rpcd/ucode/hx21.uc 2>&1 </dev/null | grep -A6 -i 'error' | head -12
	die "rpcd hx21 nesnesini yüklemedi (yukarıdaki günlüğe bakın)"
fi

IP="$(uci -q get network.lan.ipaddr | cut -d/ -f1)"
say "Kurulum tamam → http://${IP:-192.168.1.1}/  (root parolasıyla giriş)"
[ -f "$LUCI_LIST" ] && say "LuCI kaldırıldı. Geri kurmak için: uninstall.sh (internet gerekir)"
exit 0
