// Menü: OpenWrt/LuCI mantığıyla gruplanmıştır (Durum, Ağ, Güvenlik Duvarı,
// VPN, USB/NAS, Sistem, Araçlar). Üst menü = gruplar, sol menü = grup öğeleri.
// pkg: ilgili OpenWrt paketi; kurulu değilse "kur" ipucu gösterilir.

export const MENU = [
  {
    id: "status",
    label: "Durum",
    icon: "Activity",
    items: [
      { label: "Genel Bakış", path: "/", icon: "LayoutDashboard" },
      { label: "Cihaz Listesi", path: "/status/devices", icon: "Users" },
      { label: "Gerçek Zamanlı Trafik", path: "/bandwidth/realtime", icon: "Activity" },
      { label: "Trafik Geçmişi", path: "/bandwidth/history", pkg: "vnstat", icon: "TrendingUp" },
      { label: "Bağlantılar", path: "/adv/conntrack", icon: "Share2" },
      { label: "Yönlendirme Tablosu", path: "/status/routes", icon: "Route" },
      { label: "Süreçler", path: "/status/processes", icon: "Cpu" },
      { label: "İstatistikler", path: "/status/statistics", pkg: "collectd", icon: "TrendingUp" },
      { label: "Günlükler", path: "/status/logs", icon: "ScrollText" },
    ],
  },
  {
    id: "network",
    label: "Ağ",
    icon: "Network",
    items: [
      { label: "Arayüzler", path: "/basic/network", icon: "Network" },
      { label: "Kablosuz", path: "/basic/wireless", icon: "Wifi" },
      { label: "DHCP & Statik Kiralama", path: "/basic/dhcp", icon: "Server" },
      { label: "DHCP / DNS", path: "/adv/dnsmasq", icon: "Globe" },
      { label: "Statik DNS", path: "/basic/staticdns", icon: "BookMarked" },
      { label: "IPv6", path: "/basic/ipv6", icon: "Globe" },
      { label: "Statik Yönlendirme", path: "/adv/routing", icon: "Route" },
      { label: "VLAN / Switch", path: "/adv/vlan", icon: "Network" },
      { label: "QoS (SQM)", path: "/qos/sqm", pkg: "sqm-scripts", icon: "Gauge" },
      { label: "MultiWAN", path: "/adv/mwan", pkg: "mwan3", icon: "Split" },
      { label: "Dinamik DNS (DDNS)", path: "/basic/ddns", pkg: "ddns-scripts", icon: "Globe" },
    ],
  },
  {
    id: "firewall",
    label: "Güvenlik Duvarı",
    icon: "Shield",
    items: [
      { label: "Genel Ayarlar", path: "/adv/firewall", icon: "Shield" },
      { label: "Port Yönlendirme", path: "/pf/forward", icon: "ArrowRightLeft" },
      { label: "DMZ", path: "/pf/dmz", icon: "ShieldAlert" },
      { label: "MAC Filtresi", path: "/adv/mac", icon: "ShieldBan" },
      { label: "UPnP / NAT-PMP", path: "/pf/upnp", pkg: "miniupnpd", icon: "Shuffle" },
      { label: "Adblock", path: "/adv/adblock", pkg: "adblock", icon: "Ban" },
    ],
  },
  {
    id: "vpn",
    label: "VPN",
    icon: "Lock",
    items: [
      { label: "OpenVPN", path: "/vpn/openvpn", pkg: "openvpn-openssl", icon: "Lock" },
      { label: "WireGuard", path: "/vpn/wireguard", pkg: "wireguard-tools", icon: "KeyRound" },
      { label: "IPSec", path: "/vpn/ipsec", pkg: "strongswan-default", icon: "Shield" },
      { label: "PPTP", path: "/vpn/pptp", pkg: "pptpd", icon: "Lock" },
    ],
  },
  {
    id: "nas",
    label: "USB ve NAS",
    icon: "HardDrive",
    items: [
      { label: "USB Aygıtları", path: "/nas/usb", icon: "HardDrive" },
      { label: "Samba / CIFS", path: "/nas/samba", pkg: "samba4-server", icon: "FolderShare" },
      { label: "FTP", path: "/nas/ftp", pkg: "vsftpd", icon: "Server" },
      { label: "DLNA Medya", path: "/nas/dlna", pkg: "minidlna", icon: "MonitorPlay" },
      { label: "NFS", path: "/nas/nfs", pkg: "nfs-kernel-server", icon: "FolderShare" },
    ],
  },
  {
    id: "system",
    label: "Sistem",
    icon: "Settings",
    items: [
      { label: "Sistem Ayarları", path: "/admin/system", icon: "Settings" },
      { label: "Erişim (SSH/Parola)", path: "/admin/access", icon: "KeyRound" },
      { label: "Saat (NTP)", path: "/basic/time", icon: "Clock" },
      { label: "Yazılım (Paketler)", path: "/admin/software", icon: "Package" },
      { label: "Servisler (Başlangıç)", path: "/admin/services", icon: "Server" },
      { label: "Zamanlayıcı (Cron)", path: "/admin/cron", icon: "Clock" },
      { label: "Betikler", path: "/admin/scripts", icon: "FileCode" },
      { label: "LED Yapılandırma", path: "/admin/leds", icon: "Activity" },
      { label: "Yedek / Geri Yükle", path: "/admin/backup", icon: "Archive" },
      { label: "Firmware Yükseltme", path: "/admin/firmware", icon: "HardDriveDownload" },
      { label: "Yeniden Başlat", path: "/admin/reboot", icon: "RotateCcw" },
    ],
  },
  {
    id: "tools",
    label: "Araçlar",
    icon: "Wrench",
    items: [
      { label: "Ping", path: "/tools/ping", icon: "Activity" },
      { label: "Traceroute", path: "/tools/traceroute", icon: "Milestone" },
      { label: "Kablosuz Tarama", path: "/tools/wifiscan", icon: "Wifi" },
      { label: "Wake-on-LAN", path: "/tools/wol", icon: "Power" },
      { label: "Komut", path: "/tools/exec", icon: "Terminal" },
    ],
  },
];

// Hangi grup bir yolu içeriyor? (etkin grubu belirlemek için)
export function groupForPath(path) {
  for (const g of MENU) if (g.items.some((i) => i.path === path)) return g.id;
  return null;
}

export function groupById(id) {
  return MENU.find((g) => g.id === id) || null;
}
