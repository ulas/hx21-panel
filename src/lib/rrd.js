// collectd RRD verisini `rrdtool xport` ile çekip grafiğe uygun hale getirir.
// Depo düzeni: /tmp/rrd/<host>/<plugin[-inst]>/<type[-inst]>.rrd
import { exec } from "./exec";

export const RRD_ROOT = "/tmp/rrd";

// Tüm .rrd dosyalarını bul, plugin klasörüne göre grupla.
export async function listRrd() {
  const r = await exec("sh", ["-c", `find ${RRD_ROOT} -name '*.rrd' 2>/dev/null | sort`]);
  const files = (r.stdout || "").split("\n").map((s) => s.trim()).filter(Boolean);
  // { "interface-eth1": [{file,label}], ... }
  const groups = {};
  for (const f of files) {
    const parts = f.split("/");
    const plugin = parts[parts.length - 2] || "diğer";
    const type = (parts[parts.length - 1] || "").replace(/\.rrd$/, "");
    (groups[plugin] = groups[plugin] || []).push({ file: f, type });
  }
  return groups;
}

// Bir RRD dosyasındaki veri kaynaklarını (DS) bul.
export async function rrdDs(file) {
  const r = await exec("sh", ["-c", `rrdtool info "${file}" 2>/dev/null | sed -n 's/^ds\\[\\([^]]*\\)\\].type.*/\\1/p' | sort -u`]);
  return (r.stdout || "").split("\n").map((s) => s.trim()).filter(Boolean);
}

// xport: dosyadaki tüm DS'leri AVERAGE olarak aralık boyunca çek.
// Dönüş: { step, start, labels:[t...], series:[{name,data:[]}] }
export async function rrdExport(file, dses, seconds, cf = "AVERAGE") {
  if (!dses || !dses.length) dses = await rrdDs(file);
  if (!dses.length) return { step: 0, start: 0, labels: [], series: [] };
  const defs = dses
    .map((ds, i) => `DEF:v${i}="${file}":${ds}:${cf} XPORT:v${i}:${ds}`)
    .join(" ");
  const cmd = `rrdtool xport --json --start now-${seconds} --end now ${defs} 2>/dev/null`;
  const r = await exec("sh", ["-c", cmd]);
  let j;
  try { j = JSON.parse(r.stdout || "{}"); } catch { return { step: 0, start: 0, labels: [], series: [] }; }
  const meta = j.meta || {};
  const legend = meta.legend || dses;
  const rows = j.data || [];
  const series = legend.map((name, i) => ({
    name,
    data: rows.map((row) => {
      const v = Array.isArray(row) ? row[i] : null;
      return v == null || v === "nan" || Number.isNaN(+v) ? 0 : +v;
    }),
  }));
  const step = meta.step || 0;
  const start = meta.start || 0;
  const labels = rows.map((_, k) => start + k * step);
  return { step, start, labels, series };
}

export const RANGES = [
  { value: 3600, label: "Son 1 saat" },
  { value: 21600, label: "Son 6 saat" },
  { value: 86400, label: "Son 24 saat" },
  { value: 604800, label: "Son 7 gün" },
  { value: 2592000, label: "Son 30 gün" },
];
