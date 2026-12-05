<script setup>
import { onMounted, onUnmounted, computed } from "vue";
import { useRouter } from "vue-router";
import Panel from "../components/Panel.vue";
import Field from "../components/Field.vue";
import RealtimeChart from "../components/RealtimeChart.vue";
import { useDashboard } from "../lib/dashboard";
import * as ubus from "../lib/ubus";
import { fmtBytes, fmtUptime, fmtRate, fmtPct, fmtDateTime } from "../lib/format";
import {
  EthernetPort, RotateCw, Save, ScrollText, Package, TriangleAlert,
} from "lucide-vue-next";

const router = useRouter();
const d = useDashboard();
onMounted(() => d.start());
onUnmounted(() => d.stop());

// ubus erişim reddi (code 6) veya genel yetki hatası tespiti.
const accessDenied = computed(() => {
  const m = d.errors && d.errors.sys;
  return !!m && /reddedildi|denied|izin/i.test(String(m));
});

const memBars = computed(() => [
  { key: "used", label: "Kullanılan", val: d.mem.used, color: "var(--color-acc)" },
  { key: "cached", label: "Önbellek", val: d.mem.cached, color: "var(--color-sage)" },
  { key: "buffered", label: "Tampon", val: d.mem.buffered, color: "#AF946A" },
  { key: "free", label: "Boş", val: d.mem.free, color: "#bdb6a7" },
]);

const histRx = computed(() => d.traffic.hist.map((h) => h.rx));
const histTx = computed(() => d.traffic.hist.map((h) => h.tx));

function portColor(p) {
  if (!p.up) return "bg-[#cfccc4]";
  if (p.speed >= 1000) return "bg-[#3b7bbf]"; // 1G mavi
  if (p.speed >= 100) return "bg-[#5a9e7a]"; // 100M yeşil
  return "bg-[#c79a4a]"; // 10M amber
}
function portSpeed(p) {
  if (!p.up) return "bağlı değil";
  return (p.speed >= 1000 ? p.speed / 1000 + " Gbps" : p.speed + " Mbps") + " " + p.duplex;
}

async function reboot() {
  if (!confirm("Router yeniden başlatılsın mı?")) return;
  try {
    await ubus.call("system", "reboot", {});
    alert("Yeniden başlatma komutu gönderildi.");
  } catch (e) {
    alert("Yeniden başlatılamadı: " + e.message);
  }
}
</script>

<template>
  <div class="mx-auto max-w-[1120px] p-5">
    <div v-if="accessDenied" class="mb-4 flex items-start gap-2.5 rounded-lg border border-danger bg-[#fbf1ec] px-4 py-3 text-[12.5px] text-danger">
      <TriangleAlert class="mt-0.5 h-4 w-4 flex-none" />
      <div>
        <b>ubus erişimi reddedildi.</b> Oturumun ubus izinleri yok — bu genelde ACL güncel değilken
        veya LuCI kaldırıldıktan sonra eski oturumla girildiğinde olur. Çözüm:
        <b>Çıkış yapıp yeniden giriş yap</b>; sorun sürerse <code class="font-mono">sh install.sh</code> ile
        yeniden kur (ACL + rpcd yenilenir), sonra tekrar giriş yap.
      </div>
    </div>
    <!-- 1. Sistem -->
    <Panel title="Sistem" icon-name="Settings">
      <div class="grid grid-cols-1 gap-x-7 sm:grid-cols-2">
        <Field k="Router Modeli">{{ d.sys.model || "—" }}</Field>
        <Field k="Mimari">{{ d.sys.arch || "—" }}</Field>
        <Field k="Firmware">{{ d.sys.firmware || "—" }}</Field>
        <Field k="Çekirdek">{{ d.sys.kernel || "—" }}</Field>
        <Field k="Yerel Saat">{{ fmtDateTime(d.sys.localtime) }}</Field>
        <Field k="Çalışma Süresi">{{ fmtUptime(d.sys.uptime) }}</Field>
        <Field k="CPU Yükü (1/5/15)">
          {{ d.sys.load.map((l) => l.toFixed(2)).join(" · ") }}
        </Field>
        <Field k="CPU Sıcaklığı">{{ d.sys.temp != null ? d.sys.temp + " °C" : "—" }}</Field>
        <Field k="Aktif Bağlantı">{{ d.sys.conns || "—" }}</Field>
      </div>

      <div class="mt-3">
        <div class="mb-2 flex justify-between text-[12px]">
          <span class="text-muted">Bellek</span>
          <b>{{ fmtBytes(d.mem.used) }} / {{ fmtBytes(d.mem.total) }} ({{ fmtPct(d.mem.used, d.mem.total) }})</b>
        </div>
        <!-- her metrik ayrı çubuk -->
        <div class="space-y-2">
          <div v-for="m in memBars" :key="m.key">
            <div class="mb-0.5 flex justify-between text-[11.5px]">
              <span class="flex items-center gap-1.5 text-ink/80">
                <em class="inline-block h-2.5 w-2.5 rounded-sm" :style="{ background: m.color }" />{{ m.label }}
              </span>
              <span class="text-muted"><b class="text-ink">{{ fmtBytes(m.val) }}</b> · {{ fmtPct(m.val, d.mem.total) }}</span>
            </div>
            <div class="h-2 overflow-hidden rounded-full bg-track">
              <i class="block h-full rounded-full" :style="{ width: fmtPct(m.val, d.mem.total), background: m.color }" />
            </div>
          </div>
        </div>
      </div>

      <div v-for="s in d.storage" :key="s.name" class="mt-3">
        <div class="mb-1 flex justify-between text-[12px]">
          <span class="text-muted">{{ s.label }}</span>
          <b>{{ fmtBytes(s.used) }} / {{ fmtBytes(s.total) }} ({{ fmtPct(s.used, s.total) }})</b>
        </div>
        <div class="h-2.5 overflow-hidden rounded-full bg-track">
          <i class="block h-full rounded-full bg-acc" :style="{ width: fmtPct(s.used, s.total) }" />
        </div>
      </div>
    </Panel>

    <!-- 2. Ethernet Port Durumu -->
    <Panel title="Ethernet Port Durumu" icon-name="EthernetPort">
      <div v-if="d.ports.length" class="flex flex-wrap gap-3.5">
        <div v-for="p in d.ports" :key="p.name" class="w-19 text-center">
          <div class="relative flex h-11.5 items-center justify-center rounded-lg border border-line bg-[#fbfaf7]">
            <EthernetPort class="h-5.5 w-5.5 opacity-80" />
            <span class="absolute right-1.5 top-1.5 h-2 w-2 rounded-full" :class="portColor(p)" />
          </div>
          <div class="mt-1.5 text-[11.5px] font-semibold">{{ p.name }}</div>
          <div class="text-[10.5px] text-muted">{{ portSpeed(p) }}</div>
        </div>
      </div>
      <p v-else class="text-[12.5px] text-muted">Port bilgisi alınamadı (luci-rpc gerekli).</p>
    </Panel>

    <!-- 3. WAN -->
    <Panel title="WAN (Internet)" icon-name="Network">
      <div class="grid grid-cols-1 gap-x-7 sm:grid-cols-2">
        <Field k="Durum">
          <span class="rounded-full px-2.5 py-0.5 text-[11px] font-bold text-off"
            :class="d.wan.up ? 'bg-acc' : 'bg-[#9a5a45]'">
            {{ d.wan.up ? "Bağlı" : "Bağlı değil" }}
          </span>
        </Field>
        <Field k="Protokol">{{ d.wan.proto || "—" }}</Field>
        <Field k="IP Adresi">{{ d.wan.ip || "—" }}</Field>
        <Field k="Ağ Geçidi">{{ d.wan.gw || "—" }}</Field>
        <Field k="DNS">{{ d.wan.dns.join(", ") || "—" }}</Field>
        <Field k="Bağlantı Süresi">{{ fmtUptime(d.wan.uptime) }}</Field>
        <Field k="RX / TX">{{ fmtBytes(d.wan.rx) }} / {{ fmtBytes(d.wan.tx) }}</Field>
        <Field k="MTU">{{ d.wan.mtu || "—" }}</Field>
        <Field v-if="d.wan6.addr || d.wan6.prefix" k="IPv6 Adresi">{{ d.wan6.addr || "—" }}</Field>
        <Field v-if="d.wan6.prefix" k="IPv6 Prefix (delege)">{{ d.wan6.prefix }}</Field>
      </div>
    </Panel>

    <!-- 4. LAN -->
    <Panel title="LAN" icon-name="Server">
      <div class="grid grid-cols-1 gap-x-7 sm:grid-cols-2">
        <Field k="Router IP">{{ d.lan.ip || "—" }}</Field>
        <Field k="Ağ Maskesi">{{ d.lan.mask || "—" }}</Field>
        <Field k="DHCP Aralığı">{{ d.lan.dhcp || "—" }}</Field>
        <Field k="Aktif Kiralama">{{ d.lan.leases }} cihaz</Field>
      </div>
    </Panel>

    <!-- 5. Kablosuz (her radyo) -->
    <Panel v-for="(r, i) in d.radios" :key="i" :title="`Kablosuz (${r.band})`" icon-name="Wifi">
      <div class="grid grid-cols-1 gap-x-7 sm:grid-cols-2">
        <Field k="Durum">
          <span class="rounded-full px-2.5 py-0.5 text-[11px] font-bold text-off"
            :class="r.up ? 'bg-acc' : 'bg-[#9a5a45]'">{{ r.up ? "Aktif" : "Kapalı" }}</span>
        </Field>
        <Field k="SSID">{{ r.ssid }}</Field>
        <Field k="Kanal">{{ r.channel }} {{ r.width }}</Field>
        <Field k="Güvenlik">{{ r.enc }}</Field>
        <Field k="BSSID">{{ r.bssid }}</Field>
        <Field k="Bağlı İstemci">{{ r.clients }}</Field>
      </div>
      <div v-if="r.stations && r.stations.length" class="mt-3 overflow-x-auto">
        <table class="w-full text-[12px]">
          <thead><tr class="border-b border-line text-left text-muted">
            <th class="py-1.5 pr-3 font-semibold">İstasyon (MAC)</th>
            <th class="py-1.5 pr-3 font-semibold">Sinyal</th>
            <th class="py-1.5 pr-3 font-semibold">Gürültü</th>
            <th class="py-1.5 pr-3 font-semibold">RX</th>
            <th class="py-1.5 font-semibold">TX</th>
          </tr></thead>
          <tbody>
            <tr v-for="(s, si) in r.stations" :key="si" class="border-b border-[#f4f2ec]">
              <td class="py-1.5 pr-3 font-mono">{{ s.mac }}</td>
              <td class="py-1.5 pr-3">{{ s.signal != null ? s.signal + " dBm" : "—" }}</td>
              <td class="py-1.5 pr-3">{{ s.noise != null ? s.noise + " dBm" : "—" }}</td>
              <td class="py-1.5 pr-3">{{ s.rx ? s.rx.toFixed(0) + " Mbit/s" : "—" }}</td>
              <td class="py-1.5">{{ s.tx ? s.tx.toFixed(0) + " Mbit/s" : "—" }}</td>
            </tr>
          </tbody>
        </table>
      </div>
    </Panel>

    <!-- 6. Canlı Trafik -->
    <Panel title="Canlı Trafik · WAN" icon-name="TrendingUp">
      <RealtimeChart :rx="histRx" :tx="histTx" :height="150" />
      <p v-if="!d.traffic.hist.length" class="mt-1 text-[12px] text-muted">Veri toplanıyor…</p>
    </Panel>

    <!-- 7. Bağlı İstemciler -->
    <Panel title="Bağlı İstemciler" icon-name="Users">
      <div v-if="d.clients.length" class="overflow-x-auto">
        <table class="w-full text-[12.5px]">
          <thead>
            <tr class="border-b border-line text-left text-muted">
              <th class="py-1.5 pr-3 font-semibold">Ad</th>
              <th class="py-1.5 pr-3 font-semibold">IP</th>
              <th class="py-1.5 pr-3 font-semibold">MAC</th>
              <th class="py-1.5 pr-3 font-semibold">Bağlantı</th>
              <th class="py-1.5 pr-3 font-semibold">Sinyal</th>
              <th class="py-1.5 font-semibold">Kiralama</th>
            </tr>
          </thead>
          <tbody>
            <tr v-for="(c, i) in d.clients" :key="i" class="border-b border-[#f4f2ec]">
              <td class="py-1.5 pr-3 font-semibold">{{ c.host }}</td>
              <td class="py-1.5 pr-3">{{ c.ip }}</td>
              <td class="py-1.5 pr-3 font-mono text-[11.5px]">{{ c.mac }}</td>
              <td class="py-1.5 pr-3">
                <span class="rounded-full px-2 py-0.5 text-[10.5px] font-semibold"
                  :class="c.wifi ? 'bg-sage/20 text-acc' : 'bg-track text-muted'">{{ c.iface }}</span>
              </td>
              <td class="py-1.5 pr-3">{{ c.signal != null ? c.signal + " dBm" : "—" }}</td>
              <td class="py-1.5">{{ c.lease ? fmtUptime(c.lease) : "—" }}</td>
            </tr>
          </tbody>
        </table>
      </div>
      <p v-else class="text-[12.5px] text-muted">Kiralama bilgisi alınamadı.</p>
    </Panel>

    <!-- 8. Hızlı Eylemler -->
    <Panel title="Hızlı Eylemler" icon-name="Activity">
      <div class="flex flex-wrap gap-2.5">
        <button class="flex items-center gap-2 rounded-lg border border-line px-3.5 py-2 text-[13px] text-ink/75 hover:bg-off" @click="router.push('/admin/backup')">
          <Save class="h-4 w-4 opacity-70" /> Yapılandırmayı Yedekle
        </button>
        <button class="flex items-center gap-2 rounded-lg border border-line px-3.5 py-2 text-[13px] text-ink/75 hover:bg-off" @click="router.push('/status/logs')">
          <ScrollText class="h-4 w-4 opacity-70" /> Sistem Günlüğü
        </button>
        <button class="flex items-center gap-2 rounded-lg border border-line px-3.5 py-2 text-[13px] text-ink/75 hover:bg-off" @click="router.push('/admin/firmware')">
          <Package class="h-4 w-4 opacity-70" /> Firmware / Paketler
        </button>
        <button class="flex items-center gap-2 rounded-lg border border-[#e4c9c0] px-3.5 py-2 text-[13px] text-danger hover:bg-off" @click="reboot">
          <RotateCw class="h-4 w-4" /> Yeniden Başlat
        </button>
      </div>
    </Panel>
  </div>
</template>
