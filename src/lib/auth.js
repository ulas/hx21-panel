import { reactive } from "vue";
import * as ubus from "./ubus";

const KEY = "hx21.session";
const UKEY = "hx21.user";

export const auth = reactive({ user: "", in: false });

// Sayfa yenilemede oturumu koru (sessionStorage).
const saved = sessionStorage.getItem(KEY);
if (saved) {
  ubus.setSession(saved);
  auth.in = true;
  auth.user = sessionStorage.getItem(UKEY) || "root";
}

export async function doLogin(username, password) {
  const d = await ubus.login(username, password);
  sessionStorage.setItem(KEY, ubus.getSession());
  sessionStorage.setItem(UKEY, username);
  auth.user = username;
  auth.in = true;
  return d;
}

export async function doLogout() {
  await ubus.logout();
  sessionStorage.removeItem(KEY);
  sessionStorage.removeItem(UKEY);
  auth.in = false;
  auth.user = "";
}

// Token hâlâ geçerli mi? Değilse oturumu düşür.
export async function verify() {
  if (!auth.in) return false;
  const ok = await ubus.touch();
  if (!ok) {
    sessionStorage.removeItem(KEY);
    auth.in = false;
  }
  return ok;
}
