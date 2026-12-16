import { t as $t } from './i18n';
// ubus JSON-RPC istemcisi (uhttpd-mod-ubus → /ubus).
// Eski paneldeki "hep hata" sorunlarının çoğu burada çözülür:
//  • Oturum düşünce rpcd JSON-RPC "error -32002" döndürür → girişe yönlendir.
//  • Ağ hatası / zaman aşımı / eksik paket ayrı, anlaşılır mesajlarla raporlanır.
//  • Backend yöntem başına {error:"…"} döndürür → aynı yoldan kullanıcıya gösterilir.
import { reactive } from 'vue';

const NULL_SID = '00000000000000000000000000000000';
const KEY = 'hx21.sid';
let rid = 0;

export const session = reactive({
  sid: sessionStorage.getItem(KEY) || NULL_SID,
  user: sessionStorage.getItem('hx21.user') || '',
  get active() { return this.sid !== NULL_SID; },
});

export class ApiError extends Error {
  constructor(message, kind = 'app', code = null) {
    super(message);
    this.kind = kind; // app | auth | net | setup
    this.code = code;
  }
}

const UBUS_MSG = {
  1: $t('Geçersiz komut'),
  2: $t('Geçersiz değer gönderildi'),
  3: $t('Router tarafında yöntem bulunamadı. hx21 backend yüklü mü? (rpcd yeniden başlatılmalı)'),
  4: $t('Router tarafında nesne bulunamadı. hx21 backend yüklü değil: install.sh çalıştırın'),
  5: $t('Veri yok'),
  6: $t('Yetki yok'),
  7: $t('Router işlemi zamanında bitiremedi'),
  8: $t('Desteklenmiyor'),
  9: $t('Router tarafında bilinmeyen hata'),
  10: $t('Bağlantı hatası'),
};

let onExpired = () => {};
export function setExpiredHandler(fn) { onExpired = fn; }

function setSid(sid, user = '') {
  session.sid = sid || NULL_SID;
  session.user = user;
  if (sid && sid !== NULL_SID) {
    sessionStorage.setItem(KEY, sid);
    sessionStorage.setItem('hx21.user', user);
  } else {
    sessionStorage.removeItem(KEY);
    sessionStorage.removeItem('hx21.user');
  }
}

export async function rpc(object, method, args = {}, { timeout = 20000, sid = session.sid } = {}) {
  const ctl = new AbortController();
  const timer = setTimeout(() => ctl.abort(), timeout);
  let res;
  try {
    res = await fetch('/ubus', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ jsonrpc: '2.0', id: ++rid, method: 'call', params: [sid, object, method, args] }),
      signal: ctl.signal,
      cache: 'no-store',
    });
  } catch (e) {
    throw new ApiError(e.name === 'AbortError' ? $t('Router yanıt vermedi (zaman aşımı)') : $t('Router’a ulaşılamıyor'), 'net');
  } finally {
    clearTimeout(timer);
  }
  if (res.status === 404) throw new ApiError('/ubus adresi yok: uhttpd-mod-ubus kurulu değil ya da ubus_prefix ayarlı değil', 'setup');
  if (!res.ok) throw new ApiError($t('Router HTTP {0} döndürdü', res.status), 'net');

  let j;
  try { j = await res.json(); } catch { throw new ApiError($t('Router’dan geçersiz yanıt'), 'net'); }

  if (j.error) {
    if (j.error.code === -32002) {
      if (sid !== NULL_SID) { setSid(NULL_SID); onExpired(); }
      throw new ApiError(sid === NULL_SID ? $t('Yetki yok') : $t('Oturum süresi doldu, yeniden giriş yapın'), 'auth', -32002);
    }
    throw new ApiError(j.error.message || $t('RPC hatası'), 'app', j.error.code);
  }
  const [code, data] = Array.isArray(j.result) ? j.result : [9];
  if (code !== 0) throw new ApiError(UBUS_MSG[code] || $t('ubus hata kodu {0}', code), code === 3 || code === 4 ? 'setup' : 'app', code);
  if (data && typeof data === 'object' && typeof data.error === 'string') throw new ApiError(data.error, 'app');
  return data ?? {};
}

export const hx = (method, args, opts) => rpc('hx21', method, args, opts);

export async function login(username, password) {
  let d;
  try {
    d = await rpc('session', 'login', { username, password, timeout: 1800 }, { sid: NULL_SID });
  } catch (e) {
    if (e.kind === 'auth' || e.code === 6) throw new ApiError($t('Kullanıcı adı ya da parola hatalı'), 'auth');
    throw e;
  }
  if (!d.ubus_rpc_session) throw new ApiError($t('Kullanıcı adı ya da parola hatalı'), 'auth');
  const acl = d.acls?.ubus?.hx21;
  if (!acl) throw new ApiError($t('Giriş başarılı ama hx21 yetkisi yok: /usr/share/rpcd/acl.d/hx21.json eksik, rpcd yeniden başlatılmalı'), 'setup');
  setSid(d.ubus_rpc_session, username);
  return d;
}

export async function logout() {
  const sid = session.sid;
  setSid(NULL_SID);
  try { await rpc('session', 'destroy', { ubus_rpc_session: sid }, { sid, timeout: 3000 }); } catch { /* önemli değil */ }
}

export function dropSession() { setSid(NULL_SID); }
