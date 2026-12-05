// Paket tespit + kurulum yardımcıları (apk/opkg otomatik)
import { exec } from "./exec";

let _pm = null; // "apk" | "opkg"
export async function pkgManager() {
  if (_pm) return _pm;
  try {
    const r = await exec("sh", ["-c", "command -v apk >/dev/null && echo apk || echo opkg"]);
    _pm = (r.stdout || "opkg").trim() === "apk" ? "apk" : "opkg";
  } catch {
    _pm = "opkg";
  }
  return _pm;
}

export function installLine(pm, pkg) {
  return pm === "apk"
    ? `apk update && apk add ${pkg}`
    : `opkg update && opkg install ${pkg}`;
}

// config: /etc/config/<config> var mı; bin: PATH'te komut var mı
export async function checkInstalled({ config, bin }) {
  try {
    const tests = [];
    if (config) tests.push(`[ -f /etc/config/${config} ]`);
    if (bin) tests.push(`command -v ${bin} >/dev/null`);
    const expr = tests.join(" || ") || "false";
    const r = await exec("sh", ["-c", `${expr} && echo YES || echo NO`]);
    return (r.stdout || "").includes("YES");
  } catch {
    return false;
  }
}

export async function installPkg(pkg) {
  const pm = await pkgManager();
  return exec("sh", ["-c", installLine(pm, pkg)]);
}
