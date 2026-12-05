import * as ubus from "./ubus";

// Komut çalıştırma (rpcd `file` `exec`) ve log okuma yardımcıları.
// exec için ilgili komutun rpcd ACL'inde izinli olması gerekir.

export async function exec(command, params = []) {
  const r = await ubus.call("file", "exec", { command, params });
  return { code: r.code ?? 0, stdout: r.stdout || "", stderr: r.stderr || "" };
}

export async function readFile(path) {
  const r = await ubus.call("file", "read", { path });
  return r.data || "";
}

export async function writeFile(path, data, mode) {
  return ubus.call("file", "write", mode ? { path, data, mode } : { path, data });
}

// Sistem günlüğü (logread) / çekirdek günlüğü (dmesg)
export async function logread() {
  try {
    const r = await ubus.call("log", "read", { lines: 400, stream: false });
    if (r && Array.isArray(r.log))
      return r.log
        .map((e) => `${fmtTs(e.time)} ${e.text || ""}`.trim())
        .join("\n");
  } catch {
    /* log nesnesi yoksa exec'e düş */
  }
  return (await exec("logread")).stdout;
}

export async function dmesg() {
  return (await exec("dmesg")).stdout;
}

function fmtTs(us) {
  if (!us) return "";
  const d = new Date(Math.floor(us / 1000));
  if (isNaN(d.getTime())) return "";
  return d.toLocaleTimeString("tr-TR", { hour: "2-digit", minute: "2-digit", second: "2-digit" });
}
