// FreshTomato düzeninde menü ağacı → OpenWrt fonksiyonları.
// pkg: ilgili OpenWrt paketi; kurulu değilse "kur" ipucu gösterilir.
// Not: Bu aşamada yalnız Dashboard (/) çalışır; diğerleri yer tutucudur.

export const MENU = [
  {
    id: "status",
    label: "Durum",
    icon: "Activity",
    items: [
      { label: "Genel Bakış", path: "/" },
      { label: "Cihaz Listesi", path: "/status/devices" },
      { label: "Günlükler", path: "/status/logs" },
    ],
  },
  {
    id: "bandwidth",
    label: "Bant Genişliği",
    icon: "TrendingUp",
    items: [
      { label: "Gerçek Zamanlı", path: "/bandwidth/realtime" },
      { label: "Geçmiş (Günlük/Aylık)", path: "/bandwidth/history", pkg: "vnstat" },
    ],
  },
  {
    id: "tools",
    label: "Araçlar",
    icon: "Wrench",
    items: [
      { label: "Ping", path: "/tools/ping" },
      { label: "Traceroute", path: "/tools/traceroute" },
      { label: "Kablosuz Tarama", path: "/tools/wifiscan" },
      { label: "Wake-on-LAN", path: "/tools/wol" },
      { label: "Komut", path: "/tools/exec" },
    ],
  },
  {
    id: "basic",
    label: "Temel",
    icon: "Settings",
    items: [
      { label: "Arayüzler", path: "/basic/network" },
      { label: "IPv6", path: "/basic/ipv6" },
      { label: "Kablosuz", path: "/basic/wireless" },
      { label: "DHCP & Statik Kiralama", path: "/basic/dhcp" },
      { label: "Statik DNS", path: "/basic/staticdns" },
      { label: "DDNS", path: "/basic/ddns", pkg: "ddns-scripts" },
      { label: "Saat (NTP)", path: "/basic/time" },
    ],
  },
  {
    id: "advanced",
    label: "Gelişmiş",
    icon: "SlidersHorizontal",
    items: [
      { label: "Conntrack", path: "/adv/conntrack" },
      { label: "DHCP/DNS", path: "/adv/dnsmasq" },
      { label: "Güvenlik Duvarı", path: "/adv/firewall" },
      { label: "MAC Adresi", path: "/adv/mac" },
      { label: "Yönlendirme", path: "/adv/routing" },
      { label: "MultiWAN", path: "/adv/mwan", pkg: "mwan3" },
      { label: "VLAN / Switch", path: "/adv/vlan" },
      { label: "Kablosuz (Gelişmiş)", path: "/adv/wireless" },
      { label: "Adblock", path: "/adv/adblock", pkg: "adblock" },
      { label: "Çeşitli", path: "/adv/misc" },
    ],
  },
  {
    id: "pf",
    label: "Port Yönlendirme",
    icon: "Route",
    items: [
      { label: "Port Yönlendirme", path: "/pf/forward" },
      { label: "DMZ", path: "/pf/dmz" },
      { label: "UPnP / NAT-PMP", path: "/pf/upnp", pkg: "miniupnpd" },
    ],
  },
  {
    id: "qos",
    label: "QoS",
    icon: "Gauge",
    items: [
      { label: "SQM Ayarları", path: "/qos/sqm", pkg: "sqm-scripts" },
      { label: "Sınıflandırma", path: "/qos/class" },
      { label: "Grafikler", path: "/qos/graphs" },
    ],
  },
  {
    id: "access",
    label: "Erişim Kısıtlama",
    icon: "Lock",
    items: [{ label: "Kurallar", path: "/access" }],
  },
  {
    id: "nas",
    label: "USB ve NAS",
    icon: "HardDrive",
    items: [
      { label: "USB Aygıtları", path: "/nas/usb" },
      { label: "Samba / CIFS", path: "/nas/samba", pkg: "samba4-server" },
      { label: "FTP", path: "/nas/ftp", pkg: "vsftpd" },
      { label: "DLNA Medya", path: "/nas/dlna", pkg: "minidlna" },
      { label: "NFS", path: "/nas/nfs", pkg: "nfs-kernel-server" },
    ],
  },
  {
    id: "vpn",
    label: "VPN",
    icon: "Shield",
    items: [
      { label: "OpenVPN", path: "/vpn/openvpn", pkg: "openvpn-openssl" },
      { label: "WireGuard", path: "/vpn/wireguard", pkg: "wireguard-tools" },
      { label: "IPSec", path: "/vpn/ipsec", pkg: "strongswan-default" },
      { label: "PPTP", path: "/vpn/pptp", pkg: "pptpd" },
    ],
  },
  {
    id: "admin",
    label: "Yönetim",
    icon: "Server",
    items: [
      { label: "Erişim (SSH/HTTP)", path: "/admin/access" },
      { label: "Zamanlayıcı (Cron)", path: "/admin/cron" },
      { label: "Betikler", path: "/admin/scripts" },
      { label: "Yedek / Geri Yükle", path: "/admin/backup" },
      { label: "Firmware Yükseltme", path: "/admin/firmware" },
      { label: "Yeniden Başlat", path: "/admin/reboot" },
    ],
  },
];

// Hangi grup bir yolu içeriyor? (sidebar'ı doğru grupta açmak için)
export function groupForPath(path) {
  for (const g of MENU) if (g.items.some((i) => i.path === path)) return g.id;
  return null;
}
