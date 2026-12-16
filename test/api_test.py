#!/usr/bin/env python3
"""hx21 ubus API testi: gerçek uhttpd /ubus + rpcd üzerinden her yöntemi çağırır."""
import json, sys, urllib.request, subprocess, time

URL = sys.argv[1] if len(sys.argv) > 1 else "http://127.0.0.1:8080/ubus"
NULL = "0" * 32
rid = 0
fails = 0


def rpc(sid, obj, method, args=None):
    global rid
    rid += 1
    body = json.dumps({"jsonrpc": "2.0", "id": rid, "method": "call",
                       "params": [sid, obj, method, args or {}]}).encode()
    req = urllib.request.Request(URL, body, {"Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=30) as r:
        return json.load(r)


def call(sid, method, args=None, expect_error=False):
    global fails
    r = rpc(sid, "hx21", method, args)
    res = r.get("result")
    ok = isinstance(res, list) and res[0] == 0
    data = res[1] if ok and len(res) > 1 else None
    is_err = (not ok) or (isinstance(data, dict) and "error" in data)
    tag = "OK " if is_err == expect_error else "FAIL"
    if tag == "FAIL":
        fails += 1
    short = json.dumps(data if ok else r, ensure_ascii=False)
    print(f"[{tag}] {method:15s} {short[:150]}")
    return data


def uci(cfg, sec, opt):
    out = subprocess.run(["/opt/owrt/bin/uci", "-q", "get", f"{cfg}.{sec}.{opt}"],
                         capture_output=True, text=True)
    return out.stdout.strip()


# yetkisiz erişim reddedilmeli
r = rpc(NULL, "hx21", "status")
print("[OK ] yetkisiz erişim reddedildi" if r.get("error", {}).get("code") == -32002 else "[FAIL] yetkisiz erişim AÇIK!")

r = rpc(NULL, "hx21", "name")
print("[OK ] oturumsuz cihaz adı:", r["result"][1]) if r.get("result", [1])[0] == 0 else print("[FAIL] oturumsuz name kapalı", r)
r = rpc(NULL, "hx21", "caps")
print("[OK ] oturumsuz caps reddedildi" if r.get("error", {}).get("code") == -32002 else "[FAIL] caps oturumsuz AÇIK")
r = rpc(NULL, "session", "login", {"username": "root", "password": "yanlis"})
print("[OK ] yanlış parola reddedildi" if "error" in r or r["result"][0] != 0 else "[FAIL] yanlış parola kabul edildi")

r = rpc(NULL, "session", "login", {"username": "root", "password": "test1234", "timeout": 3600})
sid = r["result"][1]["ubus_rpc_session"]
print("[OK ] giriş, session", sid[:8])

for m in ["caps", "ping", "status", "traffic", "ports", "clients", "statics", "wifi_get",
          "guest_get", "lan_get", "wan_get", "portfw_list", "system_get", "services", "power_get"]:
    call(sid, m)
call(sid, "logs", {"lines": 20})
call(sid, "logs", {"lines": 20, "source": "kernel"})
import threading
t0 = time.time(); w = call(sid, "wifi_get")
assert time.time() - t0 < 3, "wifi_get yavaş: iwinfo kilitlenmesi!"
assert all(r.get("live") for r in w["radios"]), "canlı kanal bilgisi gelmedi"
sc = call(sid, "wifi_scan", {"radio": "radio0"})
encs = {x["ssid"]: x["enc"] for x in sc["results"]}
assert encs["Kat_1"] == "WPA2/3 PSK/SAE (CCMP)" and encs["Acik-Ag"].startswith("Açık"), encs
pn = [p["name"] for p in call(sid, "ports")["ports"]]
assert "eth0" not in pn and "ifb0" not in pn and "wan" in pn, pn
# uzun traceroute sürerken rpcd cevap vermeye devam etmeli
res = {}
th = threading.Thread(target=lambda: res.update(r=call(sid, "diag", {"tool": "traceroute", "host": "example.org"})))
th.start(); time.sleep(0.5)
t0 = time.time(); call(sid, "status"); dt = time.time() - t0
print(f"       traceroute sürerken status yanıt süresi: {dt:.2f} sn")
assert dt < 1.5, "rpcd bloklandı!"
th.join(); assert "10.0.0.3" in res["r"]["output"], res
call(sid, "diag", {"tool": "nslookup", "host": "localhost"})
call(sid, "diag", {"tool": "ping", "host": "127.0.0.1; rm -rf /"}, expect_error=True)

print("\n-- yazma testleri --")
call(sid, "wifi_set", {"radio": "radio0", "ssid": "Test-SSID", "key": "yenisifre99", "encryption": "psk2",
                        "channel": "6", "htmode": "HE20", "txpower": "17"})
assert uci("wireless", "default_radio0", "ssid") == "Test-SSID", "ssid yazılmadı"
assert uci("wireless", "radio0", "txpower") == "17"
call(sid, "wifi_set", {"radio": "radio0", "key": "kisa"}, expect_error=True)
call(sid, "wifi_set", {"radio": "radio0", "channel": "999"}, expect_error=True)
call(sid, "wifi_set", {"radio": "radioX"}, expect_error=True)

call(sid, "guest_set", {"enabled": True, "ssid": "Misafir", "key": "misafir123", "encryption": "psk2",
                         "radios": ["radio0", "radio1"], "isolate": True})
assert uci("network", "guest", "ipaddr") == "192.168.33.1"
assert uci("wireless", "hx21_guest_radio1", "network") == "guest"
assert uci("firewall", "hx21_guest_zone", "name") == "guest"
g = call(sid, "guest_get")
assert g["enabled"] and len(g["radios"]) == 2
call(sid, "guest_set", {"enabled": False})
assert uci("wireless", "hx21_guest_radio0", "disabled") == "1"

call(sid, "static_set", {"name": "laptop", "mac": "C8:3A:35:AA:01:02", "ip": "192.168.1.42"})
call(sid, "static_set", {"name": "dup", "mac": "11:22:33:44:55:66", "ip": "192.168.1.42"}, expect_error=True)
hosts = call(sid, "statics")["hosts"]
new = [h for h in hosts if h["name"] == "laptop"][0]
call(sid, "static_del", {"section": new["section"]})

call(sid, "client_block", {"mac": "3c:22:fb:12:34:56", "block": True})
assert uci("firewall", "hx21_block_3c22fb123456", "target") == "REJECT"
cl = call(sid, "clients")["clients"]
assert any(c.get("blocked") for c in cl)
call(sid, "client_block", {"mac": "3c:22:fb:12:34:56", "block": False})

call(sid, "portfw_set", {"name": "Kamera", "proto": "tcp udp", "src_dport": "554", "dest_ip": "192.168.1.50",
                          "dest_port": "554", "enabled": True})
call(sid, "portfw_set", {"name": "Bozuk", "proto": "tcp", "src_dport": "70000", "dest_ip": "192.168.1.50"},
     expect_error=True)
rules = call(sid, "portfw_list")["rules"]
cam = [x for x in rules if x["name"] == "Kamera"][0]
call(sid, "portfw_del", {"section": cam["section"]})

call(sid, "lan_set", {"ipaddr": "192.168.2.1", "netmask": "255.255.255.0", "dhcp": True, "start": 100,
                       "limit": 150, "leasetime": "12h"})
st = call(sid, "caps")["rollback"]
assert st["pending"], "geri alma zamanlayıcısı kurulmadı"
call(sid, "apply_revert")
time.sleep(0.3)
assert uci("network", "lan", "ipaddr") == "192.168.1.1", "geri alma çalışmadı"
call(sid, "lan_set", {"ipaddr": "192.168.1.0", "netmask": "255.255.255.0"}, expect_error=True)
call(sid, "lan_set", {"ipaddr": "192.168.1.1", "netmask": "255.255.0.255"}, expect_error=True)

call(sid, "wan_set", {"proto": "pppoe", "username": "kullanici@ttnet", "password": "sifre", "dns": [],
                       "peerdns": True, "mtu": "1492"})
assert uci("network", "wan", "proto") == "pppoe"
call(sid, "apply_confirm")
assert not call(sid, "caps")["rollback"]["pending"]
call(sid, "wan_set", {"proto": "static", "ipaddr": "1.2.3.4"}, expect_error=True)
call(sid, "wan_set", {"proto": "dhcp", "dns": ["1.1.1.1", "8.8.8.8"], "peerdns": False})
assert uci("network", "wan", "peerdns") == "0"
call(sid, "apply_confirm")

call(sid, "system_set", {"hostname": "HX21-Test", "zonename": "Europe/Istanbul", "timezone": "<+03>-3",
                          "ntp": True, "ntp_servers": ["tr.pool.ntp.org"]})
assert uci("system", "@system[0]", "hostname") == "HX21-Test"
call(sid, "system_set", {"hostname": "bad host;"}, expect_error=True)
call(sid, "password_set", {"password": "yeniparola"})
call(sid, "password_set", {"password": "123"}, expect_error=True)
sa = call(sid, "service_action", {"name": "dnsmasq", "action": "restart"})
assert sa["ok"] is True, sa
call(sid, "service_action", {"name": "../../bin/sh", "action": "start"}, expect_error=True)
call(sid, "service_action", {"name": "rpcd", "action": "stop"}, expect_error=True)
call(sid, "power_set", {"schedule": {"enabled": True, "off": "00:30", "on": "07:00", "days": "*"}})
p = call(sid, "power_get")
assert p["schedule"]["enabled"] and p["schedule"]["off"] == "00:30", p["schedule"]
call(sid, "power_set", {"schedule": {"enabled": False}})
b = call(sid, "backup")
assert b and len(b["data"]) > 100
call(sid, "restore", {"data": b["data"]})
call(sid, "restore", {"data": "bm90IGEgdGFyZ3o="}, expect_error=True)
call(sid, "factory_reset", {"confirm": "evet"}, expect_error=True)
call(sid, "reboot")

print("\nSONUÇ:", "TÜM TESTLER GEÇTİ" if fails == 0 else f"{fails} HATA")
sys.exit(1 if fails else 0)
