// Biçimlendirme yardımcıları.

export function fmtBytes(n, bits = false) {
  n = Number(n) || 0;
  if (bits) n *= 8;
  const units = bits
    ? ["bit", "Kbit", "Mbit", "Gbit", "Tbit"]
    : ["B", "KiB", "MiB", "GiB", "TiB"];
  const base = bits ? 1000 : 1024;
  let i = 0;
  while (n >= base && i < units.length - 1) {
    n /= base;
    i++;
  }
  return `${n.toFixed(i === 0 ? 0 : 2)} ${units[i]}`;
}

export function fmtRate(bytesPerSec) {
  return fmtBytes(bytesPerSec, true) + "/s";
}

export function fmtUptime(sec) {
  sec = Math.max(0, Math.floor(Number(sec) || 0));
  const d = Math.floor(sec / 86400);
  const h = Math.floor((sec % 86400) / 3600);
  const m = Math.floor((sec % 3600) / 60);
  const s = sec % 60;
  const p = [];
  if (d) p.push(`${d}g`);
  if (h || d) p.push(`${h}s`);
  p.push(`${m}d`);
  if (!d && !h) p.push(`${s}sn`);
  return p.join(" ");
}

export function fmtPct(part, total) {
  if (!total) return "0%";
  return Math.round((part / total) * 100) + "%";
}

export function fmtDateTime(epochSec) {
  if (!epochSec) return "—";
  const d = new Date(epochSec * 1000);
  return d.toLocaleString("tr-TR", {
    day: "2-digit",
    month: "short",
    year: "numeric",
    hour: "2-digit",
    minute: "2-digit",
  });
}
