#!/bin/sh
# hx21-panel kaldırma betiği
#   wget -qO- https://raw.githubusercontent.com/ulas/hx21-panel/main/uninstall.sh | sh
#
# • Paneli kaldırır
# • Kurulumda kaldırılan LuCI paketlerini (/etc/hx21-luci.list) GERİ KURAR (internet gerekir)
# • Ağ/Wi-Fi ayarlarına dokunmaz
# Seçenek: HX21_PURGE=1 → panelin eklediği misafir ağı / engelleme kurallarını da sil
LUCI_LIST=/etc/hx21-luci.list
say() { echo "[hx21] $*"; }

if command -v apk >/dev/null 2>&1; then PM=apk; elif command -v opkg >/dev/null 2>&1; then PM=opkg; else PM=; fi

/etc/init.d/hx21 disable >/dev/null 2>&1 || true
rm -f /etc/init.d/hx21
rm -rf /www/hx21
rm -f /usr/share/rpcd/ucode/hx21.uc /usr/share/rpcd/acl.d/hx21.json
grep -q 'hx21-panel\|url=/hx21/' /www/index.html 2>/dev/null && rm -f /www/index.html
grep -v '# hx21-wifi' /etc/crontabs/root > /tmp/cron.hx21 2>/dev/null && mv /tmp/cron.hx21 /etc/crontabs/root
/etc/init.d/cron restart >/dev/null 2>&1 || true

if [ "$HX21_PURGE" = 1 ]; then
	for s in $(uci -q show wireless | sed -n "s/^wireless\.\(hx21_guest_[a-z0-9_]*\)=.*/\1/p"); do uci -q delete wireless.$s; done
	for s in $(uci -q show firewall | sed -n "s/^firewall\.\(hx21_[a-z0-9_]*\)=.*/\1/p"); do uci -q delete firewall.$s; done
	uci -q delete network.guest; uci -q delete network.hx21_guest_br; uci -q delete dhcp.guest
	rm -f /etc/config/hx21
	uci commit; /etc/init.d/network reload; /etc/init.d/firewall reload; wifi reload
	say "Misafir ağı ve engelleme kuralları silindi"
fi
say "hx21-panel kaldırıldı."

# firmware yükseltme koruma listesinden çıkar
[ -f /etc/sysupgrade.conf ] && sed -i '/# hx21-panel başla/,/# hx21-panel bitir/d' /etc/sysupgrade.conf

# ── LuCI'yi geri kur ──
if [ -z "$PM" ]; then
	say "Paket yöneticisi yok; LuCI elle kurulmalı."
else
	pkgs="luci"
	[ -s "$LUCI_LIST" ] && pkgs="$(tr '\n' ' ' < "$LUCI_LIST")"
	say "LuCI geri kuruluyor: $(echo $pkgs | wc -w) paket…"
	if [ "$PM" = apk ]; then
		apk update >/dev/null 2>&1
		apk add $pkgs >/dev/null 2>&1 || { say "Listenin tamamı kurulamadı, temel LuCI kuruluyor"; apk add luci >/dev/null 2>&1; }
	else
		opkg update >/dev/null 2>&1
		opkg install $pkgs >/dev/null 2>&1 || { say "Listenin tamamı kurulamadı, temel LuCI kuruluyor"; opkg install luci >/dev/null 2>&1; }
	fi
	# LuCI kurulu mu? (25.12: ucode ile çalışır; eski sürümler: /www/cgi-bin/luci)
	if [ -e /usr/share/ucode/luci/uhttpd.uc ] || [ -e /www/cgi-bin/luci ]; then
		rm -f "$LUCI_LIST"
		# uhttpd → LuCI bağlantısı (luci-base postinst satır varsa eklemez; garanti altına al)
		if [ -e /usr/share/ucode/luci/uhttpd.uc ] && ! uci -q get uhttpd.main.ucode_prefix | grep -q '/cgi-bin/luci'; then
			uci add_list uhttpd.main.ucode_prefix='/cgi-bin/luci=/usr/share/ucode/luci/uhttpd.uc'
		fi
		uci -q delete uhttpd.main.index_page || true
		uci commit uhttpd
		# ana sayfa yönlendirmesi: LuCI'nin kendi index.html'i yoksa yaz
		if ! grep -q 'cgi-bin/luci' /www/index.html 2>/dev/null; then
			cat > /www/index.html <<'HTML'
<!DOCTYPE html>
<html><head><meta http-equiv="Cache-Control" content="no-cache, no-store, must-revalidate" />
<meta http-equiv="refresh" content="0; URL=cgi-bin/luci/" /></head>
<body><a href="cgi-bin/luci/">LuCI - Lua Configuration Interface</a></body></html>
HTML
		fi
		rm -rf /tmp/luci-indexcache* /tmp/luci-modulecache 2>/dev/null
		say "LuCI geri kuruldu → http://$(uci -q get network.lan.ipaddr | cut -d/ -f1)/"
	else
		say "HATA: LuCI kurulamadı (internet bağlantısını kontrol edin). Liste: $LUCI_LIST"
	fi
fi

/etc/init.d/rpcd restart
/etc/init.d/uhttpd restart
