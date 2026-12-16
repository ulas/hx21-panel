#!/bin/sh
# README ekran görüntülerini son e2e çıktısından TOPLUCA yeniler (eski görüntü kalmasın)
S=${1:-/tmp/shots}; D="$(dirname "$0")/../docs"
for m in 00-login:login 01-status-overview:overview 02-status-clients:clients 07-network-ports:ports \
         08-network-forward:forward 10-wireless-wifi:wifi 11-wireless-guest:guest 15-system-power:power \
         30-scan:scan 32-rollback:rollback 35-layout-top:layout-top 35a-layout-asus:layout-asus 35b-layout-asus-wifi:layout-asus-wifi 42-mobile-drawer:mobile \
         60-network-interfaces-0:interfaces 61-network-firewall-2:firewall 62-network-dhcp-0:dhcp-dns \
         63-wireless-advanced-0:wifi-advanced 64-status-realtime-0:realtime 72-pkg-job:packages 73-firmware-invalid:firmware \
         80-theme-dark-status-overview:theme-dark 80-theme-classic-network-firewall:theme-classic 80-theme-tailadmin-status-overview:theme-tailadmin 80-theme-tailadmin-dark-network-firewall:theme-tailadmin-dark 86-english-overview:english 36-rail-flyout:menu 37-ta-rail:ta-rail 48-internet-vlan-mac:internet-vlan-mac 50-internet-dsl:internet-dsl 51-internet-pppoa:internet-pppoa \
         91-wireguard:wireguard 94-openvpn:openvpn 98-uci:uci-editor 33-device-modal:device; do
	cp "$S/${m%%:*}.png" "$D/${m##*:}.png" || { echo "eksik: ${m%%:*}"; exit 1; }
done
ls "$D"/*.png | wc -l
