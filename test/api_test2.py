#!/usr/bin/env python3
"""hx21 v2.1 API testi: şema tabanlı UCI, ağ/kablosuz/sistem/durum yöntemleri, işler, firmware yükleme."""
import json, sys, time, subprocess, urllib.request, uuid

URL = "http://127.0.0.1:8080"
NULL = "0" * 32
fails = 0


def rpc(sid, obj, method, args=None, to=60):
    body = json.dumps({"jsonrpc": "2.0", "id": 1, "method": "call", "params": [sid, obj, method, args or {}]}).encode()
    with urllib.request.urlopen(urllib.request.Request(URL + "/ubus", body), timeout=to) as r:
        return json.load(r)


def call(m, a=None, err=False, show=True):
    global fails
    r = rpc(SID, "hx21", m, a)
    res = r.get("result")
    ok = isinstance(res, list) and res[0] == 0
    d = res[1] if ok and len(res) > 1 else None
    is_err = (not ok) or (isinstance(d, dict) and "error" in d)
    tag = "OK " if is_err == err else "FAIL"
    if tag == "FAIL":
        fails += 1
    if show or tag == "FAIL":
        print(f"[{tag}] {m:14s} {json.dumps(d if ok else r, ensure_ascii=False)[:140]}")
    return d


def uci(path):
    return subprocess.run(["/opt/owrt/bin/uci", "-q", "get", path], capture_output=True, text=True).stdout.strip()


def check(cond, msg):
    global fails
    if not cond:
        fails += 1
        print("[FAIL]", msg)


SID = rpc(NULL, "session", "login", {"username": "root", "password": "test1234"})["result"][1]["ubus_rpc_session"]

print("── şema / okuma")
sc = call("schema", show=False)
check(all(sc["schema"][c]["exists"] for c in ["network", "firewall", "dhcp", "wireless", "sqm", "adblock-fast", "dropbear", "uhttpd", "system", "fstab"]), "şema: config yok")
for c in ["network", "firewall", "dhcp", "wireless", "sqm", "adblock-fast", "dropbear", "uhttpd", "system", "fstab"]:
    d = call("cfg_get", {"config": c}, show=False)
    check(d and d["exists"] and len(d["sections"]) > 0, f"cfg_get {c}")
call("cfg_get", {"config": "rpcd"}, err=True)          # beyaz listede yok
call("cfg_get", {"config": "../../etc/shadow"}, err=True)
caps = call("caps", show=False)
check(caps["sqm"] and caps["adblock"] and caps["block"] and caps["upload"], f"caps: {caps}")

print("── arabirimler (rollback birikimi)")
r = call("cfg_set", {"config": "network", "type": "interface", "name": "iot", "values": {"proto": "static", "ipaddr": "192.168.50.1", "netmask": "255.255.255.0", "device": "br-iot"}})
check(r["pending"], "network değişikliği rollback kurmadı")
call("cfg_set", {"config": "network", "type": "device", "values": {"name": "br-iot", "type": "bridge", "ports": ["lan3"], "bridge_empty": True}})
call("cfg_set", {"config": "network", "type": "route", "values": {"interface": "iot", "target": "10.10.0.0", "netmask": "255.255.0.0", "gateway": "192.168.50.254"}})
check(uci("network.iot.ipaddr") == "192.168.50.1", "iot yazılmadı")
call("apply_revert")
time.sleep(0.3)
check(uci("network.iot.proto") == "", "art arda 3 değişiklik birlikte geri alınmadı")
call("cfg_set", {"config": "network", "type": "interface", "name": "iot", "values": {"proto": "static", "ipaddr": "300.1.1.1"}}, err=True)
call("cfg_set", {"config": "network", "type": "interface", "name": "iot", "values": {"proto": "static", "rm_rf": "x"}}, err=True)
call("cfg_set", {"config": "network", "type": "interface", "name": "bad-name", "values": {"proto": "dhcp"}}, err=True)
call("cfg_set", {"config": "network", "type": "interface", "name": "lan", "values": {"proto": "dhcp"}}, err=True)   # var olan ad
call("cfg_set", {"config": "network", "type": "route6", "values": {"target": "not-ip6", "interface": "lan"}}, err=True)
call("cfg_del", {"config": "network", "section": "loopback"}, err=True)
r = call("cfg_set", {"config": "network", "type": "interface", "name": "iot", "values": {"proto": "dhcp", "ip6assign": 64}})
call("apply_confirm")
check(uci("network.iot.proto") == "dhcp", "iot onaylandıktan sonra yok")
il = call("iface_list", show=False)
check(any(i["name"] == "lan" and i["up"] for i in il["interfaces"]) and len(il["devices"]) > 0, "iface_list")
call("iface_action", {"name": "lan", "action": "reconnect"})
call("iface_action", {"name": "yok", "action": "up"}, err=True)
call("cfg_del", {"config": "network", "section": "iot"})
call("apply_confirm", show=False)

print("── güvenlik duvarı")
call("cfg_set", {"config": "firewall", "type": "zone", "values": {"name": "lan", "input": "ACCEPT"}}, err=True)   # aynı ad
r = call("cfg_set", {"config": "firewall", "type": "rule", "values": {"name": "Allow-SSH-WAN", "src": "wan", "proto": ["tcp"], "dest_port": "22", "target": "ACCEPT", "enabled": False}})
sec = r["section"]
call("cfg_set", {"config": "firewall", "type": "rule", "values": {"name": "x", "src": "wan", "dest_port": "70000", "target": "ACCEPT"}}, err=True)
call("cfg_set", {"config": "firewall", "type": "rule", "values": {"name": "x", "target": "LOG;rm"}}, err=True)
call("cfg_set", {"config": "firewall", "type": "nat", "values": {"name": "SNAT-test", "src": "wan", "src_ip": ["192.168.1.0/24"], "target": "SNAT", "snat_ip": "1.2.3.4"}})
call("cfg_set", {"config": "firewall", "section": sec, "values": {"enabled": True}})
check(uci(f"firewall.{sec}.enabled") == "1", "kural açılmadı")
call("cfg_move", {"config": "firewall", "section": sec, "dir": -1})
call("cfg_set", {"config": "firewall", "section": "@defaults[0]", "values": {"flow_offloading": True}})
call("apply_confirm", show=False)

print("── DHCP/DNS")
call("cfg_set", {"config": "dhcp", "section": "@dnsmasq[0]", "values": {"server": ["1.1.1.1", "/lan.example/192.168.1.53"], "address": ["/ads.example.com/"], "cachesize": 1000}})
check(uci("dhcp.@dnsmasq[0].cachesize") == "1000", "dnsmasq cachesize")
call("cfg_set", {"config": "dhcp", "section": "@dnsmasq[0]", "values": {"server": ["1.1.1.1; reboot"]}}, err=True)
call("cfg_set", {"config": "dhcp", "type": "domain", "values": {"name": "nas.lan", "ip": "192.168.1.10"}})
call("cfg_set", {"config": "dhcp", "section": "lan", "values": {"ra": "server", "dhcpv6": "server", "ra_flags": ["managed-config", "other-config"]}})
call("apply_confirm", show=False)

print("── kablosuz")
call("cfg_set", {"config": "wireless", "type": "wifi-iface", "values": {"device": "radio1", "mode": "ap", "ssid": "IoT", "encryption": "psk2", "key": "kisa", "network": ["lan"]}}, err=True)
r = call("cfg_set", {"config": "wireless", "type": "wifi-iface", "values": {"device": "radio1", "mode": "ap", "ssid": "IoT-5G", "encryption": "psk2", "key": "iotsifre123", "network": ["lan"], "macfilter": "deny", "maclist": ["aa:bb:cc:dd:ee:ff"]}})
call("cfg_set", {"config": "wireless", "section": "radio0", "values": {"channel": "auto", "cell_density": 1, "country": "TR"}})
call("cfg_set", {"config": "wireless", "section": "radio0", "values": {"channel": "999"}}, err=True)
call("wifi_join", {"radio": "radio0", "ssid": "Kat_1", "encryption": "psk2", "key": "tekrarlayici1"})
check(uci("wireless.hx21_sta_radio0.mode") == "sta" and "wwan" in uci("firewall.@zone[1].network"), "istemci modu kurulmadı")
call("apply_confirm", show=False)
call("cfg_del", {"config": "wireless", "section": r["section"]})
call("apply_confirm", show=False)
rw = call("rt_wireless", show=False)
check(rw["ifaces"] and rw["ifaces"][0].get("channel") is not None, "rt_wireless iwinfo")

print("── SQM / adblock-fast")
call("cfg_set", {"config": "sqm", "section": "wan", "values": {"enabled": True, "download": 90000, "upload": 20000, "qdisc": "cake", "script": "piece_of_cake.qos"}})
call("cfg_set", {"config": "sqm", "section": "wan", "values": {"script": "../../bin/sh"}}, err=True)
call("cfg_set", {"config": "adblock-fast", "section": "config", "values": {"enabled": True, "blocked_domain": ["ads.example.com"], "allowed_domain": ["good.example.com"]}})
call("cfg_set", {"config": "adblock-fast", "type": "file_url", "values": {"name": "Test", "url": "https://example.com/list.txt", "action": "block", "enabled": True}})
call("cfg_set", {"config": "adblock-fast", "type": "file_url", "values": {"name": "Kötü", "url": "file:///etc/shadow"}}, err=True)
call("adblock_status")

print("── sistem")
call("cfg_set", {"config": "dropbear", "section": "main", "values": {"Port": 2222, "RootPasswordAuth": "off"}})
check(uci("dropbear.main.Port") == "2222", "dropbear port")
call("cfg_set", {"config": "uhttpd", "section": "main", "values": {"redirect_https": True}})
call("cfg_set", {"config": "uhttpd", "section": "main", "values": {"home": "/"}}, err=True)
call("cfg_set", {"config": "system", "section": "led_wan", "values": {"trigger": "netdev", "mode": ["link", "tx"]}})
call("cfg_set", {"config": "fstab", "type": "mount", "values": {"target": "/mnt/../etc", "uuid": "x"}}, err=True)
call("leds_info")
call("file_set", {"name": "crontab", "text": "0 4 * * * /sbin/reboot\n"})
call("file_set", {"name": "crontab", "text": "bozuk satır\n"}, err=True)
call("file_set", {"name": "authkeys", "text": "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIHx21testkeytestkeytestkey sekonic@pc\n"})
call("file_set", {"name": "authkeys", "text": "merhaba\n"}, err=True)
call("file_set", {"name": "shadow", "text": "x"}, err=True)
check(call("file_get", {"name": "crontab"}, show=False)["text"].startswith("0 4"), "crontab okunamadı")
call("file_set", {"name": "rclocal", "text": "# yerel başlangıç\nexit 0\n"})

print("── durum")
p = call("processes", show=False)
check(len(p["processes"]) > 3 and p["processes"][0]["pid"] > 0, "processes")
call("proc_kill", {"pid": 1}, err=True)
call("proc_kill", {"pid": 999999}, err=True)
t = call("net_tables", show=False)
check(len(t["routes4"]) > 0, "net_tables routes")
st = call("storage", show=False)
check(st["block"] and st["blocks"][0]["uuid"] == "1234-ABCD" and len(st["df"]) > 0, f"storage {st.get('blocks')}")
call("block_mount")

print("── paketler / işler")
pl = call("pkg_list", {"query": ""}, show=False)
check(any(x["name"] == "tcpdump" for x in pl["packages"]), "kurulu paketler")
pa = call("pkg_list", {"query": "adblock", "available": True}, show=False)
check(any(x["name"] == "adblock-fast" for x in pa["packages"]), f"paket arama {pa}")
call("pkg_list", {"query": "a;b", "available": True}, err=True)
up = call("pkg_upgradable", {}, show=False)
check(any(x["name"] == "tcpdump" and x["installed_version"] == "4.99.5-r1" and not x["risky"] for x in up["packages"]), "güncellenebilir tcpdump yok")
check(any(x["name"] == "busybox" and x["risky"] for x in up["packages"]), "busybox riskli işaretlenmedi")
pi = call("pkg_info", {"name": "adblock-fast"}, show=False)
check("reklam" in pi["desc"] and pi["size"] == "96 KiB", "pkg_info açıklama/boyut: %r" % pi)
call("pkg_info", {"name": "a b"}, err=True)
ac = call("pkg_list", {"query": "adbl", "available": True, "limit": 20}, show=False)
check(ac["packages"][0]["name"] == "adblock-fast" and len(ac["packages"]) <= 20, "sıralama/limit")
call("job_start", {"kind": "pkg_upgrade", "name": "x;y"}, err=True)
# yeniden adlandırma ve MAC sorgusu
call("client_name", {"mac": "aa:bb:cc:dd:ee:01", "name": "test-cihaz"})
check("test-cihaz" in open("/etc/config/dhcp").read(), "ad dhcp'ye yazılmadı")
call("client_name", {"mac": "aa:bb:cc:dd:ee:01", "name": "kötü ad"}, err=True)
call("client_name", {"mac": "aa:bb:cc:dd:ee:01", "name": ""})
check("test-cihaz" not in open("/etc/config/dhcp").read(), "yalnız ad kaydı silinmedi")
ml = call("mac_lookup", {"mac": "3c:bd:3e:58:5b:b4"}, show=False)
check(any(r["k"] == "Vendor" and "Xiaomi" in r["v"] for r in ml["rows"]), "üretici ayrıştırılamadı: %r" % ml)
check(call("mac_lookup", {"mac": "3c:bd:3e:00:00:01"}, show=False).get("cached"), "önbellek kullanılmadı")
check(call("mac_lookup", {"mac": "ba:30:db:00:6c:5f"}, show=False).get("random"), "rastgele MAC tanınmadı")
u = call("ui_set", {"layout": "top", "range": 900}, show=False)
check(u["layout"] == "top" and u["range"] == 900, "ui_set layout/range")
call("ui_set", {"range": 123}, err=True)
call("ui_set", {"layout": "gl", "range": 300}, show=False)
for th in ("tailadmin", "tailadmin-dark", "default", "classic", "dark", "auto"):
    check(call("ui_set", {"theme": th}, show=False)["theme"] == th, f"ui_set tema {th}")
call("ui_set", {"theme": "yok-boyle-tema"}, err=True)
call("ui_set", {"theme": "tailadmin"}, show=False)
call("job_start", {"kind": "pkg_remove", "name": "rpcd"}, err=True)
call("job_start", {"kind": "pkg_install", "name": "tcp dump"}, err=True)
j = call("job_start", {"kind": "pkg_update"})
for _ in range(20):
    s = call("job_status", {"id": j["id"]}, show=False)
    if not s["running"]:
        break
    time.sleep(0.5)
check(not s["running"] and s["rc"] == 0 and "OK" in s["log"], f"iş bitmedi: {s}")
call("job_status", {"id": "../x"}, err=True)

print("── firmware (cgi-io ile yükleme)")
def upload(data):
    b = "----hx21" + uuid.uuid4().hex
    parts = []
    for k, v in [("sessionid", SID), ("filename", "/tmp/hx21-firmware.bin"), ("filemode", "600")]:
        parts.append(f'--{b}\r\nContent-Disposition: form-data; name="{k}"\r\n\r\n{v}\r\n'.encode())
    parts.append(f'--{b}\r\nContent-Disposition: form-data; name="filedata"; filename="fw.bin"\r\nContent-Type: application/octet-stream\r\n\r\n'.encode() + data + b"\r\n")
    parts.append(f"--{b}--\r\n".encode())
    req = urllib.request.Request(URL + "/cgi-bin/cgi-upload", b"".join(parts), {"Content-Type": f"multipart/form-data; boundary={b}"})
    with urllib.request.urlopen(req, timeout=30) as r:
        return r.status, r.read().decode()

call("fw_clear", show=False)
call("fw_check", err=True, show=False)   # dosya yok
print("   yükleme:", upload(b"JUNK" + b"\0" * 5000))
f = call("fw_check")
check(f["valid"] is False and f["size"] == 5004 and f["sha256"], "geçersiz imaj tanınmadı")
upload(b"HX21" + b"\1" * 3_000_000)
f = call("fw_check")
check(f["valid"] is True and f["size"] == 3_000_004, "geçerli imaj tanınmadı")
# başka yola yazma reddedilmeli (ACL)
b = "----x"; body = (f'--{b}\r\nContent-Disposition: form-data; name="sessionid"\r\n\r\n{SID}\r\n--{b}\r\nContent-Disposition: form-data; name="filename"\r\n\r\n/etc/passwd\r\n--{b}\r\nContent-Disposition: form-data; name="filedata"; filename="x"\r\n\r\nhack\r\n--{b}--\r\n').encode()
with urllib.request.urlopen(urllib.request.Request(URL + "/cgi-bin/cgi-upload", body, {"Content-Type": f"multipart/form-data; boundary={b}"})) as r:
    resp = r.read().decode()
check("failure" in resp and "hack" not in open("/etc/passwd").read(), f"ACL dışı yazma engellenmedi: {resp}")
print("   /etc/passwd'e yazma denemesi →", json.loads(resp)["message"])
j = call("job_start", {"kind": "fw_flash", "keep": True})
time.sleep(3)
s = call("job_status", {"id": j["id"]}, show=False)
check(not s["running"], "fw_flash işi bitmedi")
call("fw_clear")

# ── Gelişmiş ayarlar (genel UCI düzenleyici)
fl = call("uci_files", show=False)["files"]
check(any(x["name"] == "ddns" for x in fl) and any(x["name"] == "network" for x in fl), "uci_files eksik")
call("uci_show", {"config": "../etc/passwd"}, err=True)
sh = call("uci_show", {"config": "upnpd"}, show=False)
check(len(sh["sections"]) == 3, "uci_show upnpd bölüm sayısı")
r = call("uci_edit", {"config": "system", "type": "hx21test", "name": "hx_t", "set": {"foo": "bar baz", "lst": ["a", "b"]}})
check(uci("system.hx_t.foo") == "bar baz", "uci_edit yeni bölüm")
call("uci_edit", {"config": "system", "section": "hx_t", "set": {"foo": "x"}, "del": ["lst"]})
check(uci("system.hx_t.foo") == "x" and uci("system.hx_t.lst") == "", "uci_edit değiştir/sil")
call("uci_edit", {"config": "system", "section": "hx_t", "set": {"foo": "a\nb"}}, err=True)
call("uci_edit", {"config": "system", "section": "hx_t", "set": {"bad-name": "1"}}, err=True)
call("uci_delsec", {"config": "system", "section": "hx_t"})
check(uci("system.hx_t") == "", "uci_delsec")
call("uci_delsec", {"config": "network", "section": "loopback"}, err=True)

# ── WireGuard
k = call("wg_keygen", show=False)
check(len(k["private_key"]) == 44 and len(k["public_key"]) == 44, "wg_keygen")
check(call("wg_pubkey", {"key": k["private_key"]}, show=False)["public_key"] == k["public_key"], "wg_pubkey")
check(len(call("wg_keygen", {"psk": True}, show=False)["psk"]) == 44, "wg_keygen psk")
call("wg_create", {"name": "wg0", "private_key": "bozuk", "listen_port": 51820, "addresses": ["10.9.0.1/24"]}, err=True)
call("wg_create", {"name": "wg0", "private_key": k["private_key"], "listen_port": 51820, "addresses": ["10.9.0.1/24"], "zone": "lan", "open_port": True})
call("apply_confirm", show=False)
check(uci("network.wg0.proto") == "wireguard", "wg arayüzü yok")
fw = open("/etc/config/firewall").read()
check("Allow-WireGuard-wg0" in fw and "'wg0'" in fw, "wg güvenlik duvarı")
pk = call("wg_keygen", show=False)
r = call("cfg_set", {"config": "network", "type": "wireguard_wg0", "values": {"description": "Telefon", "public_key": pk["public_key"], "private_key": pk["private_key"], "allowed_ips": ["10.9.0.2/32"], "persistent_keepalive": 25}})
call("apply_confirm", show=False)
call("cfg_set", {"config": "network", "type": "wireguard_wg0", "values": {"public_key": "x"}}, err=True)
call("cfg_set", {"config": "network", "type": "wireguard_../x", "values": {}}, err=True)
wl = call("wg_list", show=False)
w0 = [i for i in wl["ifaces"] if i["name"] == "wg0"][0]
check(w0["zone"] == "lan" and len(w0["peers"]) == 1 and "private_key" not in w0["peers"][0] and w0["peers"][0]["has_private_key"], "wg_list: %r" % w0)
cf = call("wg_conf", {"iface": "wg0", "peer": r["section"], "endpoint": "evim.duckdns.org"}, show=False)
check(pk["private_key"] in cf["text"] and "Address = 10.9.0.2/32" in cf["text"] and "Endpoint = evim.duckdns.org:51820" in cf["text"]
      and "DNS = 10.9.0.1" in cf["text"] and "PersistentKeepalive = 25" in cf["text"], "wg_conf: " + cf["text"])
check(cf["endpoint_guess"] == "evim.duckdns.org", "ddns adresi tahmin edilmedi")
call("wg_conf", {"iface": "wg0", "peer": r["section"], "endpoint": "a;b"}, err=True)
call("wg_delete", {"name": "wg0"})
call("apply_confirm", show=False)
check(uci("network.wg0") == "" and "Allow-WireGuard-wg0" not in open("/etc/config/firewall").read() and "wireguard_wg0" not in open("/etc/config/network").read(), "wg_delete")

# ── OpenVPN
ov = "client\ndev tun\nproto udp\nremote vpn.example.com 1194\nauth-user-pass\n<ca>\nX\n</ca>\n"
check(call("ovpn_import", {"name": "isyeri", "text": ov}, show=False).get("needs_auth"), "auth-user-pass sorulmadı")
call("ovpn_import", {"name": "isyeri", "text": ov, "username": "ali", "password": "p4ss"})
check("auth-user-pass /etc/openvpn/isyeri.auth" in open("/etc/openvpn/isyeri.ovpn").read() and open("/etc/openvpn/isyeri.auth").read() == "ali\np4ss\n", "ovpn auth dosyası")
call("ovpn_import", {"name": "kotu", "text": "merhaba dünya"}, err=True)
il = call("ovpn_list", show=False)["instances"]
check({i["name"] for i in il} == {"sample_client", "isyeri"} and [i for i in il if i["name"] == "isyeri"][0]["editable"], "ovpn_list")
check("remote vpn.example.com" in call("ovpn_file", {"name": "isyeri"}, show=False)["text"], "ovpn_file oku")
call("ovpn_file", {"name": "isyeri", "text": ov.replace("1194", "443")})
check("443" in open("/etc/openvpn/isyeri.ovpn").read(), "ovpn_file yaz")
call("ovpn_file", {"name": "sample_client"}, err=True)
call("cfg_set", {"config": "openvpn", "section": "isyeri", "values": {"enabled": False}})
check(uci("openvpn.isyeri.enabled") == "0", "ovpn kapat")
call("ovpn_delete", {"name": "isyeri"})
import os
check(not os.path.exists("/etc/openvpn/isyeri.ovpn") and not os.path.exists("/etc/openvpn/isyeri.auth"), "ovpn_delete dosyaları")

# ── DDNS ve UPnP
d = call("ddns_status", show=False)
check(d["services"][0]["ip"] == "81.214.10.20" and "duckdns.org" in d["providers"], "ddns_status")
check(len(call("ddns_log", {"name": "myddns"}, show=False)["lines"]) == 2, "ddns_log")
call("cfg_set", {"config": "ddns", "section": "myddns", "values": {"check_interval": 5, "check_unit": "minutes"}})
call("cfg_set", {"config": "ddns", "section": "myddns", "values": {"check_unit": "yıl"}}, err=True)
u = call("upnp_status", show=False)
check(len(u["rules"]) == 2 and u["rules"][1]["desc"] == "Plex Media Server", "upnp_status")
call("cfg_set", {"config": "upnpd", "section": "config", "values": {"enable_natpmp": False}})
call("cfg_set", {"config": "upnpd", "type": "perm_rule", "values": {"action": "allow", "ext_ports": "80-90", "int_addr": "192.168.1.0/24", "int_ports": "80"}})
call("cfg_set", {"config": "upnpd", "type": "perm_rule", "values": {"ext_ports": "80;x"}}, err=True)
c = call("caps", show=False)
check(c["wireguard"] and c["openvpn"] and c["ddns"] and c["upnp"], "caps paketleri")

# ── WAN: VLAN (802.1q), MAC değiştirme, PPPoE/DHCP gelişmiş, DSL + ATM köprüsü (LuCI seçenekleri) ──
import os
def dev_sec(name):
    out = subprocess.run(["/opt/owrt/bin/uci", "-q", "show", "network"], capture_output=True, text=True).stdout
    for l in out.splitlines():
        if l.endswith(f".name='{name}'"): return l.split(".")[1]
    return None
pp = {"proto": "pppoe", "username": "u@ttnet", "password": "p", "dns": [], "peerdns": True, "mtu": "1492",
      "vid": "35", "qos": ["0:1"], "macaddr": "02:11:22:33:44:55", "service": "TTNET", "ppp_ipv6": "0",
      "ka_fail": "5", "ka_int": "2", "demand": "0", "ac": "", "ac_mac": "", "host_uniq": "0a0b", "metric": "10", "defaultroute": True, "auto": True}
call("wan_set", pp); call("apply_confirm", show=False)
vs = dev_sec("wan.35")
check(uci("network.wan.device") == "wan.35" and vs and uci(f"network.{vs}.type") == "8021q" and uci(f"network.{vs}.ifname") == "wan" and uci(f"network.{vs}.vid") == "35", "wan_set VLAN 35 8021q cihazı")
check(uci(f"network.{vs}.macaddr") == "02:11:22:33:44:55" and uci(f"network.{vs}.egress_qos_mapping") == "0:1", "wan_set MAC + QoS VLAN cihazında")
check(uci("network.wan6.device") == "wan.35", "wan6 de VLAN cihazına taşındı")
check(uci("network.wan.keepalive") == "5 2" and uci("network.wan.ppp_ipv6") == "0" and uci("network.wan.service") == "TTNET" and uci("network.wan.host_uniq") == "0a0b" and uci("network.wan.metric") == "10", "PPPoE gelişmiş seçenekler")
g = call("wan_get", show=False)
check(g["vid"] == "35" and g["base"] == "wan" and g["macaddr"] == "02:11:22:33:44:55" and g["ka_fail"] == "5" and g["qos"] == ["0:1"] and g["dsl"] is None, "wan_get VLAN/MAC/DSL yok")
# VLAN'ı kaldır, MAC'i bırak (taban cihaza taşınır)
call("wan_set", {**pp, "vid": "", "qos": [], "macaddr": "02:11:22:33:44:66"}); call("apply_confirm", show=False)
check(uci("network.wan.device") == "wan" and dev_sec("wan.35") is None and uci("network.wan6.device") == "wan", "VLAN kaldırıldı")
bs = dev_sec("wan")
check(bs and uci(f"network.{bs}.macaddr") == "02:11:22:33:44:66", "MAC taban cihazda")
# geçersiz girdiler
for bad in ({"vid": "5000"}, {"macaddr": "01:00:5e:00:00:01"}, {"macaddr": "zz"}, {"qos": ["9:1"]}, {"host_uniq": "abc"},
            {"ppp_ipv6": "x"}, {"ka_fail": "", "ka_int": "3"}, {"demand": "-1"}, {"metric": "abc"}, {"ac": "a'b"}):
    call("wan_set", {**pp, **bad}, err=True, show=False)
# DHCP seçenekleri, MAC temizle
call("wan_set", {"proto": "dhcp", "dns": [], "peerdns": True, "hostname": "*", "broadcast": True, "clientid": "01aabbcc", "vendorid": "HX21", "macaddr": "", "vid": "", "qos": [], "defaultroute": False, "auto": True})
call("apply_confirm", show=False)
check(uci("network.wan.hostname") == "*" and uci("network.wan.broadcast") == "1" and uci("network.wan.clientid") == "01aabbcc" and uci("network.wan.vendorid") == "HX21" and uci("network.wan.defaultroute") == "0", "DHCP gelişmiş seçenekler")
check(uci("network.wan.username") == "" and uci("network.wan.keepalive") == "" and uci(f"network.{bs}.macaddr") == "", "PPPoE seçenekleri ve MAC temizlendi")
call("wan_set", {"proto": "dhcp", "clientid": "xyz"}, err=True, show=False)
# DSL: board.json'da modem yokken yok sayılır; varken yazılır
call("wan_set", {"proto": "dhcp", "dsl": {"annex": "b"}}); call("apply_confirm", show=False)
check(uci("network.dsl.annex") == "", "DSL modemsiz cihazda yazılmadı")
os.makedirs("/etc", exist_ok=True)
open("/etc/board.json", "w").write(json.dumps({"model": {"id": "test", "name": "Imou HX21"}, "dsl": {"modem": {"type": "vdsl", "annex": "b"}}}))
try:
    g = call("wan_get", show=False)
    check(g["dsl"] and g["dsl"]["type"] == "vdsl" and g["dsl"]["status"]["up"] and g["dsl"]["status"]["downstream"]["data_rate"] == 49993000, "wan_get DSL modem + durum")
    dsl = {"annex": "b", "tone": "bv", "xfer_mode": "ptm", "line_mode": "vdsl", "ds_snr_offset": "15", "firmware": "",
           "bridges": [{"vpi": "8", "vci": "35", "encaps": "llc", "payload": "bridged", "atmdev": "0", "unit": "0"}]}
    call("wan_set", {"proto": "pppoe", "username": "u", "password": "p", "dsl": dsl}); call("apply_confirm", show=False)
    check(uci("network.dsl.annex") == "b" and uci("network.dsl.tone") == "bv" and uci("network.dsl.xfer_mode") == "ptm" and uci("network.dsl.ds_snr_offset") == "15", "DSL ayarları")
    check(uci("network.@atm-bridge[0].vpi") == "8" and uci("network.@atm-bridge[0].vci") == "35" and uci("network.@atm-bridge[0].encaps") == "llc", "ATM köprüsü")
    for bad in ({"annex": "zz"}, {"ds_snr_offset": "7"}, {"xfer_mode": "x"}, {"firmware": "a b"},
                {"bridges": [{"vpi": "300", "vci": "35", "encaps": "llc", "payload": "bridged"}]},
                {"bridges": [{"vpi": "8", "vci": "35", "encaps": "llc", "payload": "bridged", "unit": "0"}, {"vpi": "0", "vci": "33", "encaps": "vc", "payload": "routed", "unit": "0"}]}):
        call("wan_set", {"proto": "pppoe", "username": "u", "password": "p", "dsl": {**dsl, **bad}}, err=True, show=False)
    call("wan_set", {"proto": "pppoe", "username": "u", "password": "p", "dsl": {**dsl, "bridges": [], "ds_snr_offset": "0", "tone": ""}}); call("apply_confirm", show=False)
    check(uci("network.@atm-bridge[0].vpi") == "" and uci("network.dsl.ds_snr_offset") == "" and uci("network.dsl.tone") == "", "ATM köprüsü silindi, varsayılanlar temizlendi")
finally:
    os.remove("/etc/board.json")
call("wan_set", {"proto": "dhcp", "dns": [], "peerdns": True}); call("apply_confirm", show=False)

# ── PPPoA: ppp-mod-pppoa (pppoatm.so) yokken reddedilir; varken VPI/VCI/kapsülleme yazılır ──
pa = {"proto": "pppoa", "username": "u@ttnet", "password": "p", "vpi": "8", "vci": "35", "encaps": "llc", "atmdev": "0",
      "dns": [], "peerdns": True, "ka_fail": "5", "ka_int": "1", "ppp_ipv6": "auto", "macaddr": "", "vid": "", "qos": []}
check(call("wan_get", show=False)["pppoa"] is False, "wan_get: PPPoA paketi yok")
call("wan_set", pa, err=True, show=False)
PL = "/usr/lib/pppd/2.5.2"; os.makedirs(PL, exist_ok=True); open(PL + "/pppoatm.so", "w").close()
try:
    check(call("wan_get", show=False)["pppoa"] is True, "wan_get: PPPoA paketi var")
    call("wan_set", pa); call("apply_confirm", show=False)
    check(uci("network.wan.proto") == "pppoa" and uci("network.wan.vpi") == "8" and uci("network.wan.vci") == "35" and uci("network.wan.encaps") == "llc"
          and uci("network.wan.atmdev") == "" and uci("network.wan.username") == "u@ttnet" and uci("network.wan.keepalive") == "5 1", "PPPoA ayarları")
    check(uci("network.wan.service") == "" and uci("network.wan.ac") == "", "PPPoA'da PPPoE'ye özgü seçenek yok")
    g = call("wan_get", show=False)
    check(g["proto"] == "pppoa" and g["vpi"] == "8" and g["encaps"] == "llc", "wan_get PPPoA")
    for bad in ({"vpi": "300"}, {"vci": ""}, {"vci": "70000"}, {"encaps": "x"}, {"atmdev": "12"}, {"password": ""}):
        call("wan_set", {**pa, **bad}, err=True, show=False)
    call("wan_set", {"proto": "dhcp", "dns": [], "peerdns": True}); call("apply_confirm", show=False)
    check(uci("network.wan.vpi") == "" and uci("network.wan.encaps") == "", "PPPoA seçenekleri temizlendi")
finally:
    os.remove(PL + "/pppoatm.so"); os.rmdir(PL); os.rmdir("/usr/lib/pppd")

print("\nSONUÇ:", "TÜM TESTLER GEÇTİ" if fails == 0 else f"{fails} HATA")
sys.exit(1 if fails else 0)
