import { reactive, ref } from "vue";
import * as ubus from "./ubus";

// Dashboard veri katmanı. Her bölüm kendi try/catch'i ile; biri başarısız
// olsa da arayüz çizilir. ubus nesneleri: system, network.interface.*,
// network.device, network.wireless, iwinfo, luci-rpc, file.

export function useDashboard() {
  const sys = reactive({
    model: "", arch: "", firmware: "", kernel: "",
    localtime: 0, uptime: 0, load: [0, 0, 0], temp: null, conns: 0,
  });
  const mem = reactive({ total: 0, used: 0, free: 0, cached: 0, buffered: 0 });
  const storage = ref([]); // [{name,label,used,total}]
  const wan = reactive({
    up: false, proto: "", ip: "", gw: "", dns: [], uptime: 0, mtu: null,
    rx: 0, tx: 0, dev: "",
  });
  const wan6 = reactive({ up: false, proto: "", addr: "", prefix: "", gw: "" });
  const lan = reactive({ ip: "", mask: "", dhcp: "", leases: 0 });
  const radios = ref([]); // [{band,ssid,channel,width,enc,bssid,clients,up,stations:[]}]
  const ports = ref([]);  // [{name,up,speed,duplex}]
  const clients = ref([]); // [{host,ip,mac,iface,signal,lease,wifi}]
  const traffic = reactive({ rx: 0, tx: 0, hist: [] });
  const errors = reactive({});

  let last = null; // {t, rx, tx} — hız hesabı için
  let assoc = {};  // mac(lower) -> {signal, rx, tx} (kablosuz istasyonlar)

  async function loadStatic() {
    try {
      const b = await ubus.call("system", "board", {});
      sys.model = b.model || b.board_name || "";
      sys.kernel = b.kernel || "";
      sys.arch = (b.system || "").toString();
      const r = b.release || {};
      sys.firmware =
        r.description || [r.distribution, r.version].filter(Boolean).join(" ");
    } catch (e) { errors.sys = e.message; }

    try {
      const lanst = await ubus.call("network.interface.lan", "status", {});
      const a = (lanst["ipv4-address"] || [])[0];
      if (a) { lan.ip = a.address; lan.mask = cidr2mask(a.mask); }
    } catch {}

    try {
      const dh = await ubus.call("uci", "get", {
        config: "dhcp", section: "lan",
      });
      const v = dh.values || {};
      if (v.start && v.limit)
        lan.dhcp = `.${v.start} – .${Number(v.start) + Number(v.limit) - 1}`;
    } catch {}

    loadPorts();
    loadWireless();
  }

  async function loadPorts() {
    try {
      const d = await ubus.call("luci-rpc", "getNetworkDevices", {});
      const out = [];
      for (const [name, info] of Object.entries(d || {})) {
        if (!info || info.devtype !== "ethernet") continue;
        if (name.includes(".")) continue; // vlan alt arayüzü atla
        const link = info.link || {};
        out.push({
          name,
          up: !!(link.carrier ?? info.carrier),
          speed: link.speed || info.speed || 0,
          duplex: (link.duplex ?? info.duplex) ? "FD" : "HD",
        });
      }
      out.sort((a, b) => a.name.localeCompare(b.name));
      ports.value = out;
    } catch (e) { errors.ports = e.message; }
  }

  async function loadWireless() {
    try {
      const w = await ubus.call("network.wireless", "status", {});
      const list = [];
      const amap = {};
      for (const [, radio] of Object.entries(w || {})) {
        for (const iface of radio.interfaces || []) {
          const ifname = iface.ifname;
          const cfg = iface.config || {};
          let info = {};
          let stations = [];
          try {
            info = await ubus.call("iwinfo", "info", { device: ifname });
          } catch {}
          try {
            const al = await ubus.call("iwinfo", "assoclist", { device: ifname });
            stations = (al.results || []).map((s) => {
              const mac = (s.mac || "").toLowerCase();
              const st = {
                mac,
                signal: s.signal,
                noise: s.noise,
                rx: (s.rx && s.rx.rate) ? s.rx.rate / 1000 : 0, // Mbit/s
                tx: (s.tx && s.tx.rate) ? s.tx.rate / 1000 : 0,
              };
              amap[mac] = st;
              return st;
            });
          } catch {}
          const freq = info.frequency || 0;
          list.push({
            band: freq >= 5000 ? "5 GHz" : "2.4 GHz",
            ssid: info.ssid || cfg.ssid || "—",
            channel: info.channel || cfg.channel || "—",
            width: info.htmode || "",
            enc: encName(info.encryption || cfg.encryption),
            bssid: info.bssid || "—",
            clients: stations.length,
            stations,
            up: !!radio.up,
          });
        }
      }
      radios.value = list;
      assoc = amap;
    } catch (e) { errors.wifi = e.message; }
  }

  async function loadClients() {
    try {
      // kablosuz istasyonları güncel tut (sinyal eşlemesi için)
      await loadWireless().catch(() => {});
      const d = await ubus.call("luci-rpc", "getDHCPLeases", {});
      const rows = (d.dhcp_leases || []).map((l) => {
        const mac = (l.macaddr || "").toLowerCase();
        const st = assoc[mac];
        return {
          host: l.hostname || "?",
          ip: l.ipaddr,
          mac: l.macaddr,
          iface: st ? "Wi-Fi" : "LAN",
          wifi: !!st,
          signal: st ? st.signal : null,
          rate: st ? Math.round(Math.max(st.rx, st.tx)) : null,
          lease: l.expires || 0,
        };
      });
      clients.value = rows;
      lan.leases = rows.length;
    } catch (e) { errors.clients = e.message; }
  }

  async function loadStorage() {
    try {
      const r = await ubus.call("file", "exec", {
        command: "df",
        params: ["-k", "/overlay", "/tmp"],
      });
      const lines = (r.stdout || "").trim().split("\n").slice(1);
      const out = [];
      for (const ln of lines) {
        const p = ln.split(/\s+/);
        if (p.length < 6) continue;
        const total = Number(p[1]) * 1024;
        const used = Number(p[2]) * 1024;
        const mnt = p[5];
        out.push({
          name: mnt,
          label: mnt === "/tmp" ? "Geçici (tmp)" : "Depolama (overlay)",
          used, total,
        });
      }
      storage.value = out;
    } catch (e) { errors.storage = e.message; }
  }

  async function loadDynamic() {
    // system.info: uptime, load, memory
    try {
      const inf = await ubus.call("system", "info", {});
      sys.uptime = inf.uptime || 0;
      sys.localtime = inf.localtime || 0;
      sys.load = (inf.load || [0, 0, 0]).map((x) => x / 65536);
      const m = inf.memory || {};
      mem.total = m.total || 0;
      mem.free = m.free || 0;
      mem.buffered = m.buffered || 0;
      mem.cached = m.cached || 0;
      mem.used = mem.total - mem.free - mem.buffered - mem.cached;
    } catch (e) { errors.sys = e.message; }

    // WAN durumu + cihaz istatistiği (hız)
    try {
      const st = await ubus.call("network.interface.wan", "status", {});
      wan.up = !!st.up;
      wan.proto = st.proto || "";
      wan.uptime = st.uptime || 0;
      wan.dev = st.l3_device || st.device || "";
      const a = (st["ipv4-address"] || [])[0];
      wan.ip = a ? a.address : "";
      const rt = (st.route || []).find(
        (r) => r.target === "0.0.0.0" || r.mask === 0,
      );
      wan.gw = rt ? rt.nexthop : "";
      wan.dns = st["dns-server"] || [];
    } catch (e) { errors.wan = e.message; }

    // WAN IPv6
    try {
      const st6 = await ubus.call("network.interface.wan6", "status", {});
      wan6.up = !!st6.up;
      wan6.proto = st6.proto || "";
      const a6 = (st6["ipv6-address"] || [])[0];
      wan6.addr = a6 ? `${a6.address}/${a6.mask}` : "";
      const p6 = (st6["ipv6-prefix"] || [])[0];
      wan6.prefix = p6 ? `${p6.address}/${p6.mask}` : "";
    } catch { /* wan6 yoksa */ }

    // aktif bağlantı sayısı (conntrack)
    try {
      const c = await ubus.call("file", "read", { path: "/proc/sys/net/netfilter/nf_conntrack_count" });
      const n = parseInt(c.data, 10);
      if (!isNaN(n)) sys.conns = n;
    } catch { /* yoksay */ }

    if (wan.dev) {
      try {
        const d = await ubus.call("network.device", "status", { name: wan.dev });
        const s = d.statistics || {};
        wan.mtu = d.mtu || null;
        wan.rx = s.rx_bytes || 0;
        wan.tx = s.tx_bytes || 0;
        const now = Date.now();
        if (last && now > last.t) {
          const dt = (now - last.t) / 1000;
          traffic.rx = Math.max(0, (wan.rx - last.rx) / dt);
          traffic.tx = Math.max(0, (wan.tx - last.tx) / dt);
          traffic.hist.push({ rx: traffic.rx, tx: traffic.tx });
          if (traffic.hist.length > 30) traffic.hist.shift();
        }
        last = { t: now, rx: wan.rx, tx: wan.tx };
      } catch (e) { errors.traffic = e.message; }
    }
  }

  // temp (opsiyonel): /sys/class/thermal/thermal_zone0/temp
  async function loadTemp() {
    try {
      const r = await ubus.call("file", "read", {
        path: "/sys/class/thermal/thermal_zone0/temp",
      });
      const v = parseInt(r.data, 10);
      if (!isNaN(v)) sys.temp = Math.round(v / 1000);
    } catch {}
  }

  let timer = null;
  let slow = null;
  async function start() {
    await loadStatic();
    await loadDynamic();
    loadClients();
    loadStorage();
    loadTemp();
    timer = setInterval(loadDynamic, 5000);
    // istemci/depolama daha seyrek
    slow = setInterval(() => {
      loadClients();
      loadStorage();
    }, 20000);
  }
  function stop() {
    if (timer) clearInterval(timer);
    if (slow) clearInterval(slow);
  }

  // reactive() ile sar: iç içe ref'ler (storage/ports/radios/clients) template'te
  // otomatik unwrap olur; reactive nesneler (mem/wan/lan/traffic) aynen kalır.
  return reactive({
    sys, mem, storage, wan, wan6, lan, radios, ports, clients, traffic, errors,
    start, stop,
  });
}

function cidr2mask(bits) {
  bits = Number(bits);
  if (isNaN(bits)) return "";
  const m = [];
  for (let i = 0; i < 4; i++) {
    const n = Math.min(8, Math.max(0, bits - i * 8));
    m.push(256 - Math.pow(2, 8 - n));
  }
  return m.join(".");
}

function encName(enc) {
  if (!enc) return "Açık";
  if (typeof enc === "string") return enc.toUpperCase();
  if (enc.enabled === false) return "Açık";
  const wpa = enc.wpa || [];
  if (wpa.includes(3)) return "WPA3";
  if (wpa.includes(2)) return "WPA2-PSK";
  if (wpa.includes(1)) return "WPA-PSK";
  return "Şifreli";
}
