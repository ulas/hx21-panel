// ── ubus JSON-RPC istemcisi ───────────────────────────────────────────
// OpenWrt rpcd + uhttpd-mod-ubus üzerinden /ubus adresine JSON-RPC 2.0.
// İstek:  {jsonrpc:"2.0", id, method:"call", params:[SESSION, OBJECT, METHOD, ARGS]}
// Yanıt:  result = [code, data]  (code 0 = başarılı)
// Oturum: session.login → result[1].ubus_rpc_session

const NULL_SESSION = "00000000000000000000000000000000";
const ENDPOINT =
  (typeof window !== "undefined" && window.__HX21_UBUS__) || "/ubus";

export const UBUS_STATUS = {
  0: "OK",
  1: "Geçersiz komut",
  2: "Geçersiz argüman",
  3: "Metot bulunamadı",
  4: "Bulunamadı",
  5: "Veri yok",
  6: "İzin reddedildi",
  7: "Zaman aşımı",
  8: "Desteklenmiyor",
  9: "Bilinmeyen hata",
  10: "Bağlantı hatası",
};

let session = NULL_SESSION;
let rpcId = 1;

export function setSession(s) {
  session = s || NULL_SESSION;
}
export function getSession() {
  return session;
}
export function hasSession() {
  return session && session !== NULL_SESSION;
}

async function post(payload) {
  const res = await fetch(ENDPOINT, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify(payload),
  });
  if (!res.ok) throw new UbusError(10, `HTTP ${res.status}`);
  return res.json();
}

export class UbusError extends Error {
  constructor(code, message) {
    super(message || UBUS_STATUS[code] || "ubus hatası");
    this.name = "UbusError";
    this.code = code;
  }
}

// Tek çağrı. Dönüş: data (result[1]); hata → UbusError.
export async function call(object, method, args = {}, sess = session) {
  const body = {
    jsonrpc: "2.0",
    id: rpcId++,
    method: "call",
    params: [sess, object, method, args],
  };
  const json = await post(body);
  if (json.error) throw new UbusError(9, json.error.message || "RPC hatası");
  const r = json.result;
  // Oturum hataları (örn. access denied) result = [code]
  if (!Array.isArray(r)) throw new UbusError(9, "Beklenmeyen yanıt");
  const code = r[0];
  if (code !== 0) throw new UbusError(code);
  return r[1] ?? {};
}

// Toplu çağrı. calls: [[object, method, args], ...]
// Dönüş: aynı sırada [{ok, data?, error?}]
export async function batch(calls, sess = session) {
  const reqs = calls.map((c) => ({
    jsonrpc: "2.0",
    id: rpcId++,
    method: "call",
    params: [sess, c[0], c[1], c[2] || {}],
  }));
  const json = await post(reqs);
  const arr = Array.isArray(json) ? json : [json];
  // id sırasına göre hizala
  const byId = {};
  arr.forEach((x) => (byId[x.id] = x));
  return reqs.map((req) => {
    const x = byId[req.id];
    if (!x || x.error) return { ok: false, error: new UbusError(9) };
    const r = x.result;
    if (!Array.isArray(r)) return { ok: false, error: new UbusError(9) };
    if (r[0] !== 0) return { ok: false, error: new UbusError(r[0]) };
    return { ok: true, data: r[1] ?? {} };
  });
}

// Oturum aç. Başarılıysa token saklanır ve döner.
export async function login(username, password, timeout = 3600) {
  const data = await call(
    "session",
    "login",
    { username, password, timeout },
    NULL_SESSION,
  );
  if (!data.ubus_rpc_session) throw new UbusError(6, "Giriş başarısız");
  setSession(data.ubus_rpc_session);
  return data;
}

// Oturumu yenile/doğrula (token hâlâ geçerli mi).
export async function touch() {
  if (!hasSession()) return false;
  try {
    await call("session", "list", {});
    return true;
  } catch {
    return false;
  }
}

export async function logout() {
  try {
    if (hasSession()) await call("session", "destroy", { session });
  } catch {
    /* yoksay */
  }
  setSession(NULL_SESSION);
}
