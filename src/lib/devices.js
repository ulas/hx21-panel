import { reactive } from "vue";
import * as ubus from "./ubus";

// Bağlı cihaz listesi: luci-rpc getHostHints + getDHCPLeases + kablosuz
// assoclist birleştirilir. MAC anahtarıyla eşleştirilir.

export function useDevices() {
  const state = reactive({ rows: [], loading: false, error: "", updated: 0 });
  let timer = null;

  async function load() {
    state.loading = true;
    state.error = "";
    const byMac = {};
    const mac = (m) => (m || "").toLowerCase();
    const ensure = (m) =>
      (byMac[m] = byMac[m] || { mac: m, name: "", ip: "", iface: "Kablolu", signal: null, lease: 0, rx: 0, tx: 0 });

    // 1) host hints (ARP + statik + DHCP adları)
    try {
      const h = await ubus.call("luci-rpc", "getHostHints", {});
      for (const [m0, info] of Object.entries(h || {})) {
        const m = mac(m0);
        const r = ensure(m);
        r.name = info.name || r.name;
        const ips = info.ipaddrs || (info.ipv4 ? [info.ipv4] : []);
        if (ips.length) r.ip = ips[0];
      }
    } catch (e) {
      state.error = e.message;
    }

    // 2) DHCP kiralamaları (ad + bitiş süresi)
    try {
      const d = await ubus.call("luci-rpc", "getDHCPLeases", {});
      for (const l of d.dhcp_leases || []) {
        const m = mac(l.macaddr);
        const r = ensure(m);
        if (!r.name || r.name === "?") r.name = l.hostname || r.name;
        if (!r.ip) r.ip = l.ipaddr || r.ip;
        r.lease = l.expires || 0;
      }
    } catch {}

    // 3) kablosuz istemciler (band + sinyal + hız)
    try {
      const w = await ubus.call("network.wireless", "status", {});
      for (const radio of Object.values(w || {})) {
        for (const iface of radio.interfaces || []) {
          const ifname = iface.ifname;
          let band = "Kablosuz";
          try {
            const inf = await ubus.call("iwinfo", "info", { device: ifname });
            band = (inf.frequency || 0) >= 5000 ? "5 GHz" : "2.4 GHz";
          } catch {}
          try {
            const al = await ubus.call("iwinfo", "assoclist", { device: ifname });
            for (const c of al.results || []) {
              const m = mac(c.mac);
              const r = ensure(m);
              r.iface = band;
              r.signal = c.signal;
              r.rx = (c.rx && c.rx.rate) || 0;
              r.tx = (c.tx && c.tx.rate) || 0;
            }
          } catch {}
        }
      }
    } catch {}

    const rows = Object.values(byMac).filter((r) => r.ip || r.name);
    rows.sort((a, b) => ipNum(a.ip) - ipNum(b.ip));
    state.rows = rows;
    state.updated = Date.now();
    state.loading = false;
  }

  function start() {
    load();
    timer = setInterval(load, 10000);
  }
  function stop() {
    if (timer) clearInterval(timer);
  }

  return reactive({ state, load, start, stop });
}

function ipNum(ip) {
  if (!ip) return 1e12;
  const p = ip.split(".").map(Number);
  if (p.length !== 4) return 1e12;
  return ((p[0] * 256 + p[1]) * 256 + p[2]) * 256 + p[3];
}
