import * as ubus from "./ubus";

// Komut çalıştırma (rpcd `file` `exec`) ve log/dosya yardımcıları.
// Tüm komutlar tek bir /bin/sh -c yoluyla çalışır: ACL'de yalnızca /bin/sh
// exec izni yeterli olur ve pipe/redirect gibi kabuk özellikleri kullanılabilir.

function shq(s) {
  return "'" + String(s).replace(/'/g, "'\\''") + "'";
}

// command "sh"/"/bin/sh" ise params=["-c", betik] doğrudan çalıştırılır;
// değilse komut + argümanlar güvenli biçimde tırnaklanıp kabuğa verilir.
export async function exec(command, params = []) {
  let line;
  if (command === "sh" || command === "/bin/sh") {
    const i = params.indexOf("-c");
    line = i >= 0 ? params[i + 1] : params.join(" ");
  } else {
    line = [command, ...params].map(shq).join(" ");
  }
  const r = await ubus.call("file", "exec", { command: "/bin/sh", params: ["-c", line] });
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
