import * as ubus from "./ubus";

// ── UCI yardımcıları (ubus `uci` nesnesi) ─────────────────────────────
// Yazma/commit için rpcd write izni gerekir (root girişinde vardır).

export async function uciGetAll(config) {
  const r = await ubus.call("uci", "get", { config });
  return r.values || {};
}

export async function uciGet(config, section, option) {
  const r = await ubus.call("uci", "get", { config, section, option });
  return option ? r.value : r.values;
}

export async function uciSet(config, section, values) {
  return ubus.call("uci", "set", { config, section, values });
}

export async function uciAdd(config, type, values) {
  const r = await ubus.call("uci", "add", { config, type, values: values || {} });
  return r.section; // yeni bölüm adı
}

export async function uciDelete(config, section, option) {
  return ubus.call("uci", "delete", option ? { config, section, option } : { config, section });
}

export async function uciReorder(config, section, index) {
  return ubus.call("uci", "order", { config, sections: [section], index });
}

export async function uciCommit(config) {
  return ubus.call("uci", "commit", { config });
}

export async function uciChanges(config) {
  const r = await ubus.call("uci", "changes", config ? { config } : {});
  return r.changes || {};
}

// Bir config içindeki belirli türdeki bölümleri dizi olarak döndür.
export function sectionsOfType(values, type) {
  return Object.entries(values || {})
    .filter(([, s]) => s[".type"] === type)
    .map(([name, s]) => ({ ".name": name, ...s }));
}
