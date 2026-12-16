#!/bin/sh
# Yerel test ortamı: gerçek ubusd + rpcd (ucode eklentisiyle) + uhttpd (/ubus).
# Kullanım: sh test/run-env.sh [webroot]   → http://127.0.0.1:8080/hx21/
# Gereken: /opt/owrt altında derlenmiş libubox/ubus/uci/ucode/rpcd/uhttpd.
set -e
P=/opt/owrt
HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/.." && pwd)"
# Router'daki kurulumun aynısı: /www/hx21/ + ana sayfada panelin index.html'i
WEB="${1:-/tmp/hx21-www}"
if [ -z "$1" ]; then
	mkdir -p "$WEB/cgi-bin"; rm -rf "$WEB/hx21"; cp -r "$ROOT/root/www/hx21" "$WEB/hx21"; cp "$WEB/hx21/index.html" "$WEB/index.html"
	ln -sf /opt/owrt/bin/cgi-io "$WEB/cgi-bin/cgi-upload"
fi

pkill -f "$P/" 2>/dev/null || true
pkill -f mock-ubus.uc 2>/dev/null || true
sleep 0.5

# OpenWrt dosya düzeni (yalnız test konteynerinde!)
mkdir -p /etc/config /var/run/ubus /etc/crontabs /etc/rc.d /tmp
for f in "$HERE"/fixtures/config/*; do
	n=$(basename "$f"); [ -f /etc/config/$n.keep ] || cp "$f" /etc/config/$n
done
cp "$ROOT/root/etc/config/hx21" /etc/config/hx21
# testler Türkçe metinlerle tıklar: test ortamında dil Türkçe (paketin varsayılanı İngilizce)
sed -i "s/option lang 'en'/option lang 'tr'/" /etc/config/hx21
rm -rf /tmp/hx21-pkg-lists /tmp/hx21-jobs /tmp/hx21-firmware.bin
sed -i "s#option home '/www'#option home '$WEB'#" /etc/config/uhttpd
cat > /tmp/dhcp.leases <<EOF
$(( $(date +%s) + 40000 )) c8:3a:35:aa:01:02 192.168.1.142 Sekonic-Laptop *
$(( $(date +%s) + 30000 )) f0:18:98:77:66:55 192.168.1.150 iPhone *
$(( $(date +%s) + 20000 )) 3c:22:fb:12:34:56 192.168.1.163 * *
$(( $(date +%s) + 10000 )) aa:bb:cc:00:00:10 192.168.1.10 nas *
EOF
echo "DISTRIB_DESCRIPTION='OpenWrt 25.12.6 r32561'" > /etc/openwrt_release

# OpenWrt komutlarının taklitleri (PATH başında)
STUB=/opt/owrt/stub; mkdir -p $STUB
for c in wifi reboot firstboot logger; do printf '#!/bin/sh\necho "$(date) %s $*" >> /tmp/hx21-stub.log\n' $c > $STUB/$c; done
cat > $STUB/logread <<'EOF'
#!/bin/sh
for i in $(seq 1 40); do echo "Mon Dec 14 08:$((10+i%50)):00 2026 daemon.info dnsmasq-dhcp[1234]: DHCPACK(br-lan) 192.168.1.$((100+i)) aa:bb:cc:dd:ee:$i host$i"; done
echo "Mon Dec 14 09:01:00 2026 user.notice hx21: test kaydı"
EOF
cat > $STUB/sysupgrade <<'EOF'
#!/bin/sh
[ "$1" = "-b" ] && { tar -czf "$2" -C / etc/config >/dev/null 2>&1; exit 0; }
echo "$(date) sysupgrade $*" >> /tmp/hx21-stub.log
EOF
printf '#!/bin/sh\ncat >/dev/null; echo "$(date) passwd $*" >> /tmp/hx21-stub.log\n' > $STUB/passwd
# yavaş traceroute: rpcd'nin bloklanmadığını sınamak için 6 sn sürer
printf '#!/bin/sh\nfor i in 1 2 3; do sleep 2; echo " $i  10.0.0.$i  1.2 ms"; done\n' > $STUB/traceroute
# block (fstools), sysupgrade -T ve apk taklitleri
cat > /sbin/block <<'EOB'
#!/bin/sh
[ "$1" = info ] && { echo '/dev/sda1: UUID="1234-ABCD" LABEL="USB" VERSION="FAT32" TYPE="vfat"'; echo '/dev/ubiblock0_1: UUID="aa-bb" VERSION="4.0" MOUNT="/rom" TYPE="squashfs"'; }
echo "$(date) block $*" >> /tmp/hx21-stub.log
EOB
chmod +x /sbin/block
cat > $STUB/sysupgrade <<'EOB'
#!/bin/sh
case "$1" in
 -b) tar -czf "$2" -C / etc/config >/dev/null 2>&1; exit 0;;
 -T) [ "$(head -c 4 "$2")" = "HX21" ] && { echo "Image check passed"; exit 0; }; echo "Image metadata not present"; echo "Invalid image type."; exit 1;;
esac
echo "$(date) sysupgrade $*" >> /tmp/hx21-stub.log
EOB
# internet yok: MAC sorgusu yerel örnek sayfayı döndürür
cat > $STUB/uclient-fetch <<EOB
#!/bin/sh
echo "\$(date) uclient-fetch \$*" >> /tmp/hx21-stub.log
cat "$ROOT/test/fixtures/mac-lookup.html"
EOB
chmod +x $STUB/uclient-fetch
rm -f /tmp/hx21-oui.json
cat > $STUB/apk <<'EOB'
#!/bin/sh
case "$1" in
 update) echo "fetch https://downloads.openwrt.org/.../packages.adb"; sleep 2; echo "OK: 8123 distinct packages available";;
 info) printf '%s-1.2.0-r3 description:\nDNS tabanlı reklam engelleme\n\n%s-1.2.0-r3 installed size:\n96 KiB\n\n' "$4" "$4";;
 add|del) echo "($1) $2"; sleep 1; echo "OK"; echo "$(date) apk $*" >> /tmp/hx21-stub.log;;
 list) if [ "$2" = "-u" ]; then printf 'busybox-1.37.0-r7 aarch64_cortex-a53 {busybox} (GPL-2.0) [upgradable from: busybox-1.37.0-r1]\ntcpdump-4.99.6-r1 aarch64_cortex-a53 {tcpdump} (BSD-3-Clause) [upgradable from: tcpdump-4.99.5-r1]\n'; exit 0; fi
   printf 'adblock-fast-1.2.0-r3 noarch {adblock-fast} (AGPL-3.0) \nluci-app-adblock-fast-1.2.0-r3 noarch {luci-app-adblock-fast} (AGPL-3.0) \nsqm-scripts-1.6.0-r1 noarch {sqm-scripts} (GPL-2.0) \ntcpdump-4.99.5-r1 aarch64_cortex-a53 {tcpdump} (BSD-3-Clause) \n';;
esac
EOB
mkdir -p /lib/apk/db /usr/bin && printf 'P:busybox\nV:1.37.0-r1\n\nP:rpcd\nV:2026.10.04~d99f703e-r1\n\nP:sqm-scripts\nV:1.6.0-r1\n\nP:tcpdump\nV:4.99.5-r1\n' > /lib/apk/db/installed
ln -sf $STUB/apk /usr/bin/apk
# router'daki gibi busybox ip
ln -sf /tmp/bb/ip $STUB/ip
chmod +x $STUB/*
mkdir -p /etc/init.d
for s in network firewall dnsmasq system sysntpd cron led uhttpd rpcd odhcpd dropbear sqm adblock-fast openvpn ddns miniupnpd; do
	printf '#!/bin/sh\necho "$(date) init %s $*" >> /tmp/hx21-stub.log\n' $s > /etc/init.d/$s; chmod +x /etc/init.d/$s
done
cp "$ROOT/root/etc/init.d/hx21" /etc/init.d/hx21
for s in network firewall dnsmasq dropbear uhttpd rpcd; do ln -sf ../init.d/$s /etc/rc.d/S50$s; done

# WireGuard/OpenVPN/DDNS/UPnP: paketler kuruluymuş gibi
mkdir -p /lib/netifd/proto /usr/share/ddns/default /var/run/ddns /var/log/ddns /etc/openvpn
touch /lib/netifd/proto/wireguard.sh
rm -f /etc/openvpn/*
for pr in cloudflare.com-v4 duckdns.org no-ip.com; do echo '{}' > /usr/share/ddns/default/$pr.json; done
echo 81.214.10.20 > /var/run/ddns/myddns.ip; date +%s > /var/run/ddns/myddns.update
printf ' 120 : ************ Güncelleme başarılı\n 121 : Sonraki kontrol 10 dakika sonra\n' > /var/log/ddns/myddns.log
printf 'UDP:3074:192.168.1.150:3074:%s:Xbox\nTCP:32400:192.168.1.10:32400:0:Plex Media Server\n' $(( $(date +%s) + 3000 )) > /var/run/miniupnpd.leases
cat > /usr/bin/wg <<'EOB'
#!/bin/sh
# wg taklidi: anahtarlar gerçek biçimde (32 bayt base64)
case "$1" in
 genkey|genpsk) head -c 32 /dev/urandom | base64;;
 pubkey) read k; python3 -c 'import sys,hashlib,base64;print(base64.b64encode(hashlib.sha256(sys.argv[1].encode()).digest()).decode())' "$k";;
 show) [ -f /tmp/hx21-wg-dump ] && cat /tmp/hx21-wg-dump;;
esac
EOB
chmod +x /usr/bin/wg

# rpcd ACL ve ucode eklentisi
mkdir -p $P/share/rpcd/acl.d $P/share/rpcd/ucode
cp "$HERE/fixtures/unauthenticated.json" $P/share/rpcd/acl.d/
cp "$ROOT/root/usr/share/rpcd/acl.d/hx21.json" $P/share/rpcd/acl.d/
install -m 0644 "$ROOT/root/usr/share/rpcd/ucode/hx21.uc" $P/share/rpcd/ucode/hx21.uc
install -m 0644 "$HERE/mock-iwinfo.rpcd.uc" $P/share/rpcd/ucode/zz-mock-iwinfo.uc

# root parolası: test1234
echo 'root:test1234' | chpasswd

export PATH="$STUB:$P/bin:$P/sbin:$PATH" LD_LIBRARY_PATH=$P/lib
$P/sbin/ubusd -s /var/run/ubus/ubus.sock > /tmp/ubusd.log 2>&1 &
sleep 0.4
$P/bin/ucode -L $P/lib/ucode/'*.so' "$HERE/mock-ubus.uc" > /tmp/mock.log 2>&1 &
sleep 0.4
$P/sbin/rpcd -s /var/run/ubus/ubus.sock > /tmp/rpcd.log 2>&1 &
sleep 0.8
$P/bin/uhttpd -f -p 127.0.0.1:8080 -h "$WEB" -u /ubus -U /var/run/ubus/ubus.sock -x /cgi-bin -I index.html > /tmp/uhttpd.log 2>&1 &
sleep 0.4
echo "ubus nesneleri:"; $P/bin/ubus -s /var/run/ubus/ubus.sock list | tr '\n' ' '; echo
