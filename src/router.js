import { createRouter, createWebHashHistory } from "vue-router";
import { MENU } from "./data/menu";
import { auth } from "./lib/auth";
import Dashboard from "./pages/Dashboard.vue";
import DeviceList from "./pages/DeviceList.vue";
import Logs from "./pages/Logs.vue";
import Ping from "./pages/tools/Ping.vue";
import Traceroute from "./pages/tools/Traceroute.vue";
import WifiScan from "./pages/tools/WifiScan.vue";
import Wol from "./pages/tools/Wol.vue";
import Exec from "./pages/tools/Exec.vue";
import Time from "./pages/basic/Time.vue";
import Wireless from "./pages/basic/Wireless.vue";
import Dhcp from "./pages/basic/Dhcp.vue";
import Network from "./pages/basic/Network.vue";
import StaticDns from "./pages/basic/StaticDns.vue";
import IPv6 from "./pages/basic/IPv6.vue";
import Ddns from "./pages/basic/Ddns.vue";
import Reboot from "./pages/admin/Reboot.vue";
import Access from "./pages/admin/Access.vue";
import Backup from "./pages/admin/Backup.vue";
import Firmware from "./pages/admin/Firmware.vue";
import Cron from "./pages/admin/Cron.vue";
import Scripts from "./pages/admin/Scripts.vue";
import SystemSettings from "./pages/admin/SystemSettings.vue";
import Software from "./pages/admin/Software.vue";
import Services from "./pages/admin/Services.vue";
import Leds from "./pages/admin/Leds.vue";
import Routes from "./pages/status/Routes.vue";
import Processes from "./pages/status/Processes.vue";
import Statistics from "./pages/status/Statistics.vue";
import Forward from "./pages/pf/Forward.vue";
import Dmz from "./pages/pf/Dmz.vue";
import Upnp from "./pages/pf/Upnp.vue";
import Firewall from "./pages/adv/Firewall.vue";
import Conntrack from "./pages/adv/Conntrack.vue";
import Routing from "./pages/adv/Routing.vue";
import Mac from "./pages/adv/Mac.vue";
import DnsmasqAdv from "./pages/adv/Dnsmasq.vue";
import MultiWan from "./pages/adv/MultiWan.vue";
import Vlan from "./pages/adv/Vlan.vue";
import Adblock from "./pages/adv/Adblock.vue";
import Sqm from "./pages/qos/Sqm.vue";
import Realtime from "./pages/bandwidth/Realtime.vue";
import History from "./pages/bandwidth/History.vue";
import Usb from "./pages/nas/Usb.vue";
import Samba from "./pages/nas/Samba.vue";
import Ftp from "./pages/nas/Ftp.vue";
import Dlna from "./pages/nas/Dlna.vue";
import Nfs from "./pages/nas/Nfs.vue";
import OpenVpn from "./pages/vpn/OpenVpn.vue";
import WireGuard from "./pages/vpn/WireGuard.vue";
import IPSec from "./pages/vpn/IPSec.vue";
import Pptp from "./pages/vpn/Pptp.vue";
import Login from "./pages/Login.vue";
import Placeholder from "./pages/Placeholder.vue";

// Yapılmış gerçek sayfalar (diğer yollar yer tutucu):
const PAGES = {
  "/": Dashboard,
  "/status/devices": DeviceList,
  "/status/logs": Logs,
  "/status/routes": Routes,
  "/status/processes": Processes,
  "/status/statistics": Statistics,
  "/admin/system": SystemSettings,
  "/admin/software": Software,
  "/admin/services": Services,
  "/admin/leds": Leds,
  "/tools/ping": Ping,
  "/tools/traceroute": Traceroute,
  "/tools/wifiscan": WifiScan,
  "/tools/wol": Wol,
  "/tools/exec": Exec,
  "/basic/network": Network,
  "/basic/ipv6": IPv6,
  "/basic/wireless": Wireless,
  "/basic/dhcp": Dhcp,
  "/basic/staticdns": StaticDns,
  "/basic/ddns": Ddns,
  "/basic/time": Time,
  "/admin/access": Access,
  "/admin/cron": Cron,
  "/admin/scripts": Scripts,
  "/admin/backup": Backup,
  "/admin/firmware": Firmware,
  "/admin/reboot": Reboot,
  "/bandwidth/realtime": Realtime,
  "/bandwidth/history": History,
  "/pf/forward": Forward,
  "/pf/dmz": Dmz,
  "/pf/upnp": Upnp,
  "/adv/conntrack": Conntrack,
  "/adv/dnsmasq": DnsmasqAdv,
  "/adv/firewall": Firewall,
  "/adv/mac": Mac,
  "/adv/routing": Routing,
  "/adv/mwan": MultiWan,
  "/adv/vlan": Vlan,
  "/adv/adblock": Adblock,
  "/qos/sqm": Sqm,
  "/nas/usb": Usb,
  "/nas/samba": Samba,
  "/nas/ftp": Ftp,
  "/nas/dlna": Dlna,
  "/nas/nfs": Nfs,
  "/vpn/openvpn": OpenVpn,
  "/vpn/wireguard": WireGuard,
  "/vpn/ipsec": IPSec,
  "/vpn/pptp": Pptp,
};

// Menüdeki her yol için rota üret.
const routes = [{ path: "/", component: Dashboard, meta: { title: "Genel Bakış", group: "status" } }];
for (const g of MENU) {
  for (const it of g.items) {
    if (it.path === "/") continue;
    routes.push({
      path: it.path,
      component: PAGES[it.path] || Placeholder,
      meta: { title: it.label, group: g.id, pkg: it.pkg },
    });
  }
}
routes.push({ path: "/login", component: Login, meta: { public: true } });
routes.push({ path: "/:pathMatch(.*)*", redirect: "/" });

// Router'da /ui/ tabanıyla çakışmamak için hash history (statik servis için en güvenli).
const router = createRouter({ history: createWebHashHistory(), routes });

router.beforeEach((to) => {
  if (to.meta.public) {
    if (auth.in && to.path === "/login") return "/";
    return true;
  }
  if (!auth.in) return { path: "/login", query: { r: to.fullPath } };
  return true;
});

export default router;
