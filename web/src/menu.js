import { t as $t } from './lib/i18n';
// Menü kaydı (GL.iNet menu.d düzeni): sık kullanılan sayfalar tek tıkla açılan üst öğe
// (single), diğerleri her zaman açık gruplarda. `when` ile cihazın yeteneklerine göre gizlenir.
// `path` adresleri eski sürümle aynı tutar (yer imleri bozulmasın).
import {
  Activity, Network, Wifi, Settings, LayoutDashboard, MonitorSmartphone, ChartLine, ScrollText,
  Globe, House, EthernetPort, ArrowRightLeft, Pin, Users, KeyRound, Server, HardDrive, Leaf, Power,
  Stethoscope, ExternalLink, Clock, Cpu, Table2, Database, Waypoints, Shield, Route, Gauge,
  Ban, Radio, Terminal, Package, CircleArrowUp, CalendarClock, ChartArea, Network as NetIcon,
  Lock, LockKeyhole, Cable, Earth, Gamepad2, SlidersHorizontal,
} from 'lucide-vue-next';

const P = (id, label, icon, path, load, when) => ({ id, label, icon, path, load, when });

export const sections = [
  { id: 'home', label: $t('Genel Bakış'), icon: LayoutDashboard, single: true, hidden: true, pages: [ // menüde yok: logodan açılır (GL.iNet gibi)
    P('overview', $t('Genel Bakış'), LayoutDashboard, '/status/overview', () => import('./pages/Overview.vue')),
  ] },
  { id: 'internet', label: $t('İnternet'), icon: Globe, single: true, pages: [
    P('internet', $t('İnternet'), Globe, '/network/internet', () => import('./pages/Internet.vue')),
  ] },
  { id: 'wifi', label: $t('Kablosuz'), icon: Wifi, single: true, when: (c) => c.wifi, pages: [
    P('wifi', $t('Kablosuz'), Wifi, '/wireless/wifi', () => import('./pages/Wireless.vue')),
  ] },
  { id: 'clients', label: $t('Cihazlar'), icon: MonitorSmartphone, single: true, pages: [
    P('clients', $t('Cihazlar'), MonitorSmartphone, '/status/clients', () => import('./pages/Clients.vue')),
  ] },
  { id: 'monitor', label: $t('İzleme'), icon: Activity, pages: [
    P('traffic', $t('Anlık Trafik'), ChartLine, '/status/traffic', () => import('./pages/Traffic.vue')),
    P('realtime', $t('Grafikler'), ChartArea, '/status/realtime', () => import('./pages/Realtime.vue')),
    P('processes', $t('İşlemler'), Cpu, '/status/processes', () => import('./pages/Processes.vue')),
    P('tables', $t('Ağ Tabloları'), Table2, '/status/tables', () => import('./pages/NetTables.vue')),
    P('storage', $t('Depolama'), Database, '/status/storage', () => import('./pages/Storage.vue')),
    P('logs', $t('Günlükler'), ScrollText, '/status/logs', () => import('./pages/Logs.vue')),
  ] },
  { id: 'network', label: $t('Ağ'), icon: Network, pages: [
    P('lan', $t('Yerel Ağ'), House, '/network/lan', () => import('./pages/Lan.vue')),
    P('guest', $t('Misafir Ağı'), Users, '/wireless/guest', () => import('./pages/Guest.vue'), (c) => c.wifi),
    P('advanced', $t('Kablosuz (gelişmiş)'), Radio, '/wireless/advanced', () => import('./pages/WifiAdvanced.vue'), (c) => c.wifi),
    P('interfaces', $t('Arabirimler'), Waypoints, '/network/interfaces', () => import('./pages/Interfaces.vue')),
    P('ports', $t('Portlar'), EthernetPort, '/network/ports', () => import('./pages/Ports.vue')),
    P('statics', $t('Sabit IP'), Pin, '/network/statics', () => import('./pages/Statics.vue')),
    P('dhcp', $t('DHCP ve DNS'), NetIcon, '/network/dhcp', () => import('./pages/DhcpDns.vue')),
    P('routes', $t('Statik Rotalar'), Route, '/network/routes', () => import('./pages/Routes.vue')),
    P('sqm', 'SQM / QoS', Gauge, '/network/sqm', () => import('./pages/Sqm.vue'), (c) => c.sqm),
  ] },
  { id: 'security', label: $t('Güvenlik'), icon: Shield, pages: [
    P('firewall', $t('Güvenlik Duvarı'), Shield, '/network/firewall', () => import('./pages/Firewall.vue')),
    P('forward', $t('Port Yönlendirme'), ArrowRightLeft, '/network/forward', () => import('./pages/PortForward.vue')),
    P('adblock', $t('Reklam Engelleme'), Ban, '/network/adblock', () => import('./pages/Adblock.vue'), (c) => c.adblock),
  ] },
  // Yalnız ilgili paket kuruluysa görünür; hiçbiri yoksa grup da gizlenir
  { id: 'vpn', label: $t('Servisler'), icon: Lock, pages: [
    P('wireguard', 'WireGuard', LockKeyhole, '/vpn/wireguard', () => import('./pages/WireGuard.vue'), (c) => c.wireguard),
    P('openvpn', 'OpenVPN', Cable, '/vpn/openvpn', () => import('./pages/OpenVpn.vue'), (c) => c.openvpn),
    P('ddns', $t('Dinamik DNS'), Earth, '/vpn/ddns', () => import('./pages/Ddns.vue'), (c) => c.ddns),
    P('upnp', 'UPnP', Gamepad2, '/vpn/upnp', () => import('./pages/Upnp.vue'), (c) => c.upnp),
  ] },
  { id: 'system', label: $t('Sistem'), icon: Settings, pages: [
    P('general', $t('Genel'), Clock, '/system/general', () => import('./pages/SystemGeneral.vue')),
    P('password', $t('Parola'), KeyRound, '/system/password', () => import('./pages/Password.vue')),
    P('admin', $t('Yönetim'), Terminal, '/system/admin', () => import('./pages/Admin.vue')),
    P('services', $t('Başlangıç||sayfa'), Server, '/system/services', () => import('./pages/Services.vue')),
    P('uci', $t('Gelişmiş ayarlar'), SlidersHorizontal, '/system/uci', () => import('./pages/UciEditor.vue')),
    P('cron', $t('Zamanlı Görevler'), CalendarClock, '/system/cron', () => import('./pages/Scheduled.vue')),
    P('packages', $t('Paketler'), Package, '/system/packages', () => import('./pages/Packages.vue'), (c) => !!c.pkg),
    P('firmware', 'Firmware', CircleArrowUp, '/system/firmware', () => import('./pages/Firmware.vue'), (c) => c.upload),
    P('power', $t('Enerji'), Leaf, '/system/power', () => import('./pages/PowerSave.vue')),
    P('backup', $t('Yedekleme'), HardDrive, '/system/backup', () => import('./pages/Backup.vue')),
    P('diag', $t('Tanılama'), Stethoscope, '/tools/diag', () => import('./pages/Diag.vue')),
    P('reboot', $t('Yeniden Başlat'), Power, '/system/reboot', () => import('./pages/Reboot.vue')),
    { id: 'luci', label: $t('LuCI (klasik)'), icon: ExternalLink, href: '/cgi-bin/luci/', when: (c) => c.luci },
  ] },
];

export function visibleSections(caps) {
  if (!caps) return [];
  return sections
    .filter((s) => !s.when || s.when(caps))
    .map((s) => ({ ...s, pages: s.pages.filter((p) => !p.when || p.when(caps)) }))
    .filter((s) => s.pages.length);
}

export const pathOf = (s, p) => p.path || `/${s.id}/${p.id}`;
