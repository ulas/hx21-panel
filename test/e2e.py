#!/usr/bin/env python3
"""Tarayıcı testi: gerçek rpcd/uhttpd üzerinde paneli tıklayarak dolaşır.
Her sayfada konsol hatası ve görünen hata kutusu arar, ekran görüntüsü alır."""
import sys, os, re
from playwright.sync_api import sync_playwright

BASE = os.environ.get("HX21_BASE", "http://127.0.0.1:8080/")
OUT = sys.argv[1] if len(sys.argv) > 1 else "/tmp/shots"
os.makedirs(OUT, exist_ok=True)
PAGES = ["status/overview", "status/clients", "status/traffic", "status/logs", "network/internet", "network/lan",
         "network/ports", "network/forward", "network/statics", "wireless/wifi", "wireless/guest",
         "system/general", "system/password", "system/services", "system/power", "system/backup",
         "system/reboot", "tools/diag",
         # 2.1 ile gelen sayfalar
         "status/realtime", "status/processes", "status/tables", "status/storage",
         "network/interfaces", "network/dhcp", "network/routes", "network/firewall", "network/sqm", "network/adblock",
         "wireless/advanced", "system/admin", "system/cron", "system/packages", "system/firmware",
         "vpn/wireguard", "vpn/openvpn", "vpn/ddns", "vpn/upnp", "system/uci"]
problems = []
AXE = open(os.environ.get("AXE_JS", "/tmp/axe/node_modules/axe-core/axe.min.js")).read()
contrast = {}

def set_layout(pg, name):
    """Üst çubuktaki Düzen menüsünden düzen seç (Sol menü (GL.iNet) / Üst menü (Brovi) / ASUS)"""
    pg.click("button[aria-label='Düzen']")
    item = pg.locator(f"button[role=menuitemradio][aria-label^='{name}']")
    assert item.inner_text().strip() == "", "düzen menüsünde ad yazısı olmamalı, yalnız ikon"
    item.click()


def audit(pg, name):
    """axe-core ile WCAG 2.1 AA: renk kontrastı + temel erişilebilirlik"""
    pg.add_script_tag(content=AXE)
    res = pg.evaluate("""async () => (await axe.run(document, {runOnly: {type:'tag', values:['wcag2a','wcag2aa']},
        rules: {'color-contrast': {enabled: true}}})).violations.map(v => ({id: v.id, impact: v.impact,
        nodes: v.nodes.slice(0, 12).map(n => (n.target.join(' ') + ' → ' + (n.any[0]?.message || n.failureSummary || '')).slice(0, 220))}))""")
    for v in res:
        contrast.setdefault(v["id"], []).append((name, v["nodes"]))
    # axe 4.5:1'i geçse de algıda kötü olan durum: orta/koyu renkli zeminde koyu yazı
    bad = pg.evaluate("""() => {
      const L = (c) => { const m = c.match(/[\\d.]+/g); if (!m) return null; const a = m.length > 3 ? +m[3] : 1; if (a < .5) return null;
        const f = (x) => { x /= 255; return x <= .04045 ? x / 12.92 : ((x + .055) / 1.055) ** 2.4; };
        return .2126 * f(+m[0]) + .7152 * f(+m[1]) + .0722 * f(+m[2]); };
      const out = [];
      for (const el of document.querySelectorAll('body *')) {
        const txt = [...el.childNodes].some((n) => n.nodeType === 3 && n.textContent.trim());
        if (!txt || !el.offsetParent) continue;
        const cs = getComputedStyle(el);
        let p = el, bg = null;
        while (p && bg === null) { bg = L(getComputedStyle(p).backgroundColor); p = p.parentElement; }
        const fg = L(cs.color);
        if (bg !== null && fg !== null && bg < 0.4 && fg < 0.1) out.push((el.tagName + '.' + el.className + ' "' + el.textContent.trim().slice(0, 30) + '"'));
      }
      return out.slice(0, 5);
    }""")
    if bad:
        contrast.setdefault("koyu-zemin-koyu-yazı", []).append((name, bad))


with sync_playwright() as p:
    b = p.chromium.launch()
    pg = b.new_page(viewport={"width": 1366, "height": 900})
    pg.on("console", lambda m: m.type == "error" and problems.append(f"console: {m.text}"))
    pg.on("pageerror", lambda e: problems.append(f"pageerror: {e}"))

    pg.goto(BASE)
    pg.wait_for_selector("text=Giriş yap")
    pg.wait_for_selector("h1:has-text('HX21')")  # giriş ekranında router adı
    MODEL = "Imou HX21"  # test ortamındaki board.json modeli: arayüzde hiçbir yerde görünmemeli
    assert MODEL not in pg.inner_text("body"), "girişte model adı görünüyor"
    pg.screenshot(path=f"{OUT}/00-login.png")
    audit(pg, "login")
    pg.fill("input[autocomplete=current-password]", "yanlis")
    pg.click("button:has-text('Giriş yap')")
    pg.wait_for_selector(".note.err")
    assert "hatalı" in pg.inner_text(".note.err"), pg.inner_text(".note.err")
    pg.fill("input[autocomplete=current-password]", "test1234")
    pg.click("button:has-text('Giriş yap')")
    pg.wait_for_selector("h1:has-text('Genel Bakış')")

    for i, path in enumerate(PAGES, 1):
        pg.goto(BASE + "#/" + path)
        pg.wait_for_timeout(300)
        try:
            pg.wait_for_function("!document.querySelector('.content .loading')", timeout=8000)
        except Exception:
            problems.append(f"{path}: yükleme bitmedi")
        if path in ("status/overview", "status/traffic"):
            pg.wait_for_timeout(4500)  # grafik birkaç örnek toplasın
        err = pg.query_selector(".content .note.err")
        if err:
            problems.append(f"{path}: hata kutusu → {err.inner_text()}")
        if MODEL in pg.inner_text("body"): problems.append(f"{path}: model adı görünüyor")
        pg.screenshot(path=f"{OUT}/{i:02d}-{path.replace('/', '-')}.png", full_page=True)
        audit(pg, path)
        print("ok", path)

    # ── etkileşimler ──
    pg.goto(BASE + "#/wireless/wifi"); pg.wait_for_selector("text=Ağ adı (SSID)")
    pg.locator("form.panel").first.locator("input.inp").first.fill("E2E-WiFi")
    pg.locator("form.panel").first.locator("button:has-text('Kaydet')").click()
    pg.wait_for_selector(".toast:has-text('kaydedildi')")
    pg.locator("button:has-text('Tara')").first.click()
    pg.wait_for_selector("text=En az kalabalık kanal")
    pg.screenshot(path=f"{OUT}/30-scan.png")
    audit(pg, "modal: kanal tarama")
    pg.click("button:has-text('Bu kanalı kullan')")

    pg.goto(BASE + "#/network/forward"); pg.wait_for_selector("text=NAS-Web")
    pg.click("button:has-text('Kural ekle')")
    m = pg.locator(".modal")
    audit(pg, "modal: port yönlendirme kuralı")
    m.locator("input").nth(0).fill("Kamera")
    m.locator("input").nth(1).fill("554")
    m.locator("input").nth(2).fill("192.168.1.50")
    m.locator("button:has-text('Kaydet')").click()
    pg.wait_for_selector("td:has-text('Kamera')")
    pg.click("button:has-text('Kural ekle')")
    m = pg.locator(".modal")
    m.locator("input").nth(1).fill("99999")
    m.locator("input").nth(2).fill("192.168.1.50")
    m.locator("button:has-text('Kaydet')").click()
    pg.wait_for_selector(".toast.err:has-text('Dış port geçersiz')")
    m.locator("button:has-text('Vazgeç')").click()

    pg.goto(BASE + "#/status/clients"); pg.wait_for_selector("text=Sekonic-Laptop")
    pg.locator("tr:has-text('Sekonic-Laptop') button[aria-label='Sabit IP']").click()
    pg.locator(".modal button:has-text('Kaydet')").click()
    pg.wait_for_selector(".toast:has-text('Sabit IP atandı')")
    audit(pg, "bildirim (toast)")

    # cihaz ayrıntısı: yeniden adlandırma (DHCP kaydına) + MAC üretici sorgusu
    pg.locator("tr:has-text('Sekonic-Laptop') button[aria-label^='Cihazı düzenle']").click()
    pg.wait_for_selector(".modal")
    pg.click(".modal button:has-text('Sorgula')")
    pg.wait_for_selector(".modal .kv:has-text('Beijing Xiaomi')", timeout=20000)
    pg.screenshot(path=f"{OUT}/33-device-modal.png"); audit(pg, "cihaz ayrıntısı")
    pg.locator(".modal input").first.fill("calisma-laptop")
    pg.click(".modal-f button:has-text('Kaydet')"); pg.wait_for_selector(".toast:has-text('Ad kaydedildi')")
    pg.wait_for_selector("td b:text-is('calisma-laptop')", timeout=10000)
    assert "calisma-laptop" in open("/etc/config/dhcp").read()
    print("ok cihaz yeniden adlandırma (DHCP) + MAC sorgusu")

    pg.goto(BASE + "#/wireless/guest"); pg.wait_for_selector("label:has-text('Misafir ağı')")
    pg.locator(".tg").first.click()
    pg.locator("input[type=password]").fill("misafir2026")
    pg.click("button:has-text('Kaydet')")
    pg.wait_for_selector(".toast:has-text('Misafir ağı açılıyor')")
    pg.wait_for_timeout(4500)
    pg.screenshot(path=f"{OUT}/31-guest-on.png", full_page=True)

    pg.goto(BASE + "#/network/lan"); pg.wait_for_selector("text=Router IP adresi")
    pg.locator("input.inp").first.fill("192.168.5.1")
    pg.click("button:has-text('Kaydet ve uygula')")
    pg.wait_for_selector(".modal:has-text('Router adresi değişecek')")
    audit(pg, "modal: onay penceresi")
    pg.click(".modal button:has-text('Devam et')")
    pg.wait_for_selector(".modal:has-text('Ağ değişikliği uygulanıyor')")
    pg.screenshot(path=f"{OUT}/32-rollback.png")
    audit(pg, "modal: geri alma")
    pg.click(".modal button:has-text('Geri al')")
    pg.wait_for_selector(".toast:has-text('Eski ayarlar')")

    pg.keyboard.press("Control+k")
    pg.keyboard.type("parola")
    pg.screenshot(path=f"{OUT}/33-cmdk.png")
    audit(pg, "modal: komut paleti")
    pg.keyboard.press("Enter")
    pg.wait_for_selector("h1:has-text('Parola')")


    # ── 2.1: yeni sayfaların sekmeleri ve düzenleme akışları ──
    def tabs_of(path, n0):
        pg.goto(BASE + "#/" + path); pg.wait_for_selector(".seg button")
        if path == "status/realtime": pg.wait_for_timeout(12000)  # grafik örnek toplasın
        for j, t in enumerate(pg.locator(".seg button").all_inner_texts()):
            pg.click(f".seg button:has-text('{t}')"); pg.wait_for_timeout(700)
            if pg.query_selector(".content .note.err"): problems.append(f"{path}/{t}: hata kutusu → {pg.inner_text('.content .note.err')}")
            pg.screenshot(path=f"{OUT}/{n0}-{path.replace('/', '-')}-{j}.png", full_page=True)
            audit(pg, f"{path}#{t}")
    for k, path in enumerate(["network/interfaces", "network/firewall", "network/dhcp", "wireless/advanced", "status/realtime",
                              "status/tables", "system/admin", "network/adblock", "system/packages"]):
        tabs_of(path, 60 + k)
    print("ok tüm sekmeler")

    def keep_changes():
        # ağ/güvenlik duvarı/kablosuz değişikliklerinde onay penceresi
        try:
            pg.wait_for_selector("button:has-text('Çalışıyor, onayla')", timeout=3000)
            pg.click("button:has-text('Çalışıyor, onayla')"); pg.wait_for_timeout(800)
        except Exception: pass

    def modal_save():
        pg.click(".modal-f button:has-text('Kaydet')")
        pg.wait_for_timeout(1000); keep_changes()
        pg.wait_for_selector(".modal", state="detached", timeout=8000)

    # güvenlik duvarı: kural ekle, sırala, kapat
    pg.goto(BASE + "#/network/firewall"); pg.click(".seg button:has-text('Trafik kuralları')")
    pg.wait_for_selector("text=Allow-Ping")
    n = pg.locator("tbody tr").count()
    pg.click("button:has-text('Ekle')"); pg.wait_for_selector(".modal")
    pg.screenshot(path=f"{OUT}/70-fw-rule-modal.png"); audit(pg, "fw kural modal")
    pg.fill(".modal input[aria-label='Ad']", "SSH-WAN")
    pg.fill(".modal input[aria-label='Hedef port']", "22")
    modal_save(); pg.wait_for_selector("td:has-text('SSH-WAN')")
    assert pg.locator("tbody tr").count() == n + 1
    pg.locator("tr:has-text('SSH-WAN') button[aria-label='Yukarı']").click(); pg.wait_for_timeout(800); keep_changes()
    pg.locator("tr:has-text('SSH-WAN') button.tg").click(); pg.wait_for_timeout(800); keep_changes()
    # geçersiz değer reddedilmeli
    pg.locator("tr:has-text('SSH-WAN') button[aria-label='Düzenle']").click()
    pg.fill(".modal input[aria-label='Hedef port']", "99999")
    pg.click(".modal-f button:has-text('Kaydet')"); pg.wait_for_selector(".toast", timeout=5000)
    assert pg.query_selector(".modal"), "geçersiz port kabul edildi"
    pg.click(".modal-f button:has-text('Vazgeç')")
    pg.locator("tr:has-text('SSH-WAN') button[aria-label='Sil']").click()
    pg.click(".modal-f button:has-text('Sil')"); pg.wait_for_timeout(1000); keep_changes()
    assert not pg.query_selector("td:has-text('SSH-WAN')")
    print("ok güvenlik duvarı kuralı ekle/sırala/kapat/sil + doğrulama")
    keep_changes()

    # DHCP/DNS: alan adı kaydı
    pg.goto(BASE + "#/network/dhcp"); pg.click(".seg button:has-text('DNS kayıtları')")
    pg.locator("button:has-text('Ekle')").first.click(); pg.wait_for_selector(".modal")
    pg.fill(".modal input[aria-label='Alan adı']", "nas.lan"); pg.fill(".modal input[aria-label='IP adresi']", "192.168.1.20")
    modal_save(); pg.wait_for_selector("td:has-text('nas.lan')")
    print("ok DNS kaydı eklendi")

    # arabirim düzenleme: protokole göre alanlar
    pg.goto(BASE + "#/network/interfaces"); pg.wait_for_selector("td:has-text('wan')")
    pg.locator("tr:has(td b:text-is('wan')) button[aria-label='Düzenle']").click(); pg.wait_for_selector(".modal")
    pg.select_option(".modal select[aria-label='Protokol']", "pppoe")
    pg.wait_for_selector(".modal input[aria-label='PPPoE kullanıcı adı']")
    pg.screenshot(path=f"{OUT}/71-iface-pppoe.png"); audit(pg, "arabirim modal")
    pg.click(".modal-f button:has-text('Vazgeç')")
    print("ok arabirim formu protokole göre değişiyor")

    # kablosuz: yeni SSID
    pg.goto(BASE + "#/wireless/advanced"); pg.wait_for_selector("th:has-text('SSID')")
    pg.click("button:has-text('Ekle')"); pg.wait_for_selector(".modal")
    pg.fill(".modal input[aria-label='Ağ adı (SSID)']", "IoT")
    pg.fill(".modal input[aria-label='Parola']", "iotparola123")
    modal_save(); pg.wait_for_selector("td:has-text('IoT')")
    keep_changes()
    print("ok yeni SSID")

    # zamanlı görevler
    pg.goto(BASE + "#/system/cron"); pg.wait_for_selector("textarea")
    ta = pg.locator("textarea").first
    ta.fill("bozuk satir"); pg.locator("button:has-text('Kaydet')").first.click(); pg.wait_for_selector(".toast:has-text('satır')")
    ta.fill("0 4 * * 1 reboot"); pg.locator("button:has-text('Kaydet')").first.click(); pg.wait_for_selector(".toast:has-text('Kaydedildi')")
    assert "0 4 * * 1 reboot" in open("/etc/crontabs/root").read()
    print("ok crontab doğrulama + kayıt")

    # paketler: yazarken açılan liste + kurulum onayı + güncellemeler
    pg.goto(BASE + "#/system/packages"); pg.click(".seg button:has-text('Yeni paket bul')")
    pg.wait_for_selector(".note:has-text('Paket listesi')")          # liste indirilmemiş uyarısı
    pg.locator("input[aria-label='Paket ara']").press_sequentially("adbl", delay=60)
    pg.wait_for_selector("#pkg-sug li[role=option]:has-text('adblock-fast')", timeout=15000)
    first = pg.inner_text("#pkg-sug li[role=option] >> nth=0")
    assert first.startswith("adblock-fast"), "baştan eşleşen önce gelmeli: " + first
    pg.screenshot(path=f"{OUT}/71b-pkg-autocomplete.png"); audit(pg, "paket otomatik tamamlama")
    pg.keyboard.press("Enter")
    pg.wait_for_selector(".modal:has-text('DNS tabanlı reklam engelleme')", timeout=15000)
    pg.click(".modal-f button:has-text('Kur')")
    pg.wait_for_selector(".modal .badge:has-text('Tamamlandı')", timeout=30000)
    pg.screenshot(path=f"{OUT}/72-pkg-job.png")
    pg.click(".modal-f button:has-text('Kapat')")
    pg.click(".seg button:has-text('Güncellemeler')")
    pg.wait_for_selector("td b:text-is('tcpdump')", timeout=20000)
    assert pg.is_visible("tr:has(td b:text-is('busybox')) .badge.warn"), "busybox firmware ile işaretlenmedi"
    pg.screenshot(path=f"{OUT}/72b-pkg-updates.png"); audit(pg, "paket güncellemeleri")
    pg.click("button[aria-label='Güncelle tcpdump']"); pg.click(".modal-f button:has-text('Güncelle')")
    pg.wait_for_selector(".modal .badge:has-text('Tamamlandı')", timeout=30000)
    assert "apk add -u tcpdump" in open("/tmp/hx21-stub.log").read()
    pg.click(".modal-f button:has-text('Kapat')")
    print("ok paket arama listesi, kurulum onayı, paket güncelleme")

    def confirm_rb():
        pg.wait_for_selector(".modal:has-text('Ağ değişikliği uygulanıyor')", timeout=10000)
        pg.click(".modal button:has-text('Çalışıyor, onayla')"); pg.wait_for_selector(".modal:has-text('Ağ değişikliği uygulanıyor')", state="detached", timeout=10000)
    # ── İnternet (WAN): LuCI'deki gibi VLAN, MAC değiştirme, PPPoE gelişmiş, DSL (modem varsa)
    import subprocess as _sp
    _uci = lambda p: _sp.run(["/opt/owrt/bin/uci", "-q", "get", p], capture_output=True, text=True).stdout.strip()
    pg.goto(BASE + "#/network/internet"); pg.wait_for_selector("h1:has-text('İnternet')")
    assert not pg.locator(".form [role=tablist]").count(), "İnternet sayfasında sekme olmamalı (ayarlar bağlantı türünün altında)"
    pg.click(".form .seg button:has-text('PPPoE')")
    secs = pg.locator(".form .fsec").all_inner_texts()
    assert secs == ["PPPoE hesabı", "Fiber / VDSL2: VLAN ve MAC", "PPPoE gelişmiş", "DNS ve yönlendirme"], f"PPPoE bölümleri: {secs} (DSL'siz cihazda DSL bölümü olmamalı)"
    assert pg.is_visible(".note:has-text('dahili DSL modem yok')")
    pg.fill("input[aria-label='Kullanıcı adı']", "test@ttnet"); pg.fill(".field:has(label:text-is('Şifre')) input", "gizli")
    pg.fill("input[aria-label='VLAN kimliği']", "35"); pg.wait_for_selector("text=WAN cihazı: wan.35")
    pg.select_option("select[aria-label='Bir cihazdan kopyala']", index=1)
    mac = pg.input_value("input[aria-label='MAC adresi']"); assert len(mac) == 17, mac
    pg.screenshot(path=f"{OUT}/48-internet-vlan-mac.png"); audit(pg, "İnternet VLAN/MAC")
    pg.fill("input[aria-label='Servis adı']", "TTNET"); pg.fill("input[aria-label='LCP yankı hata eşiği']", "5")
    pg.select_option("select[aria-label='IPv6 adresi al']", "0")
    pg.screenshot(path=f"{OUT}/49-internet-advanced.png"); audit(pg, "İnternet gelişmiş")
    pg.click(".form .actions button:has-text('Kaydet ve uygula')"); confirm_rb()
    assert _uci("network.wan.device") == "wan.35" and _uci("network.wan.service") == "TTNET" and _uci("network.wan.keepalive") == "5 1" and _uci("network.wan.ppp_ipv6") == "0", "WAN kaydı"
    pg.wait_for_timeout(4500); pg.wait_for_selector(".kv dd:has-text('35')")
    # DSL'li cihaz: DSL sekmesi + modem durumu
    open("/etc/board.json", "w").write('{"model":{"id":"t","name":"Imou HX21"},"dsl":{"modem":{"type":"vdsl"}}}')
    try:
        pg.reload(); pg.wait_for_selector(".fsec:has-text('VDSL2 / ADSL hattı')"); pg.wait_for_selector(".panel:has(h2:text-is('DSL')) dd:has-text('49.99 Mbit/s')")
        assert not pg.is_visible(".note:has-text('dahili DSL modem yok')")
        pg.select_option("select[aria-label='Annex']", "b"); pg.select_option("select[aria-label='Kodlama kipi']", "ptm")
        pg.click("button:has-text('ATM köprüsü ekle')")
        pg.screenshot(path=f"{OUT}/50-internet-dsl.png", full_page=True); audit(pg, "İnternet DSL")
        pg.click(".form .actions button:has-text('Kaydet ve uygula')"); confirm_rb()
        assert _uci("network.dsl.annex") == "b" and _uci("network.dsl.xfer_mode") == "ptm" and _uci("network.@atm-bridge[0].vci") == "35", "DSL kaydı"
    finally:
        import os as _os; _os.remove("/etc/board.json")
    # PPPoA: paket yokken uyarı; paket varken VPI/VCI/kapsülleme kaydedilir
    pg.reload(); pg.wait_for_selector("h1:has-text('İnternet')")
    pg.click(".form .seg button:has-text('PPPoA')"); pg.wait_for_selector(".note:has-text('ppp-mod-pppoa')")
    import os as _os
    _os.makedirs("/usr/lib/pppd/2.5.2", exist_ok=True); open("/usr/lib/pppd/2.5.2/pppoatm.so", "w").close()
    try:
        pg.reload(); pg.wait_for_selector("h1:has-text('İnternet')")
        pg.click(".form .seg button:has-text('PPPoA')")
        assert not pg.is_visible(".note:has-text('ppp-mod-pppoa')")
        pg.fill("input[aria-label='Kullanıcı adı']", "adsl@ttnet"); pg.fill(".field:has(label:text-is('Şifre')) input", "gizli")
        pg.fill("input[aria-label='VPI']", "8"); pg.fill("input[aria-label='VCI']", "35"); pg.select_option("select[aria-label='PPPoA kapsülleme']", "llc")
        pg.screenshot(path=f"{OUT}/51-internet-pppoa.png"); audit(pg, "İnternet PPPoA")
        assert not pg.is_visible("input[aria-label='Servis adı']"), "PPPoA'da PPPoE servis adı görünmemeli"
        assert not pg.is_visible("input[aria-label='VLAN kimliği']"), "PPPoA'da VLAN görünmemeli"
        assert pg.is_visible("input[aria-label='LCP yankı hata eşiği']")
        pg.click(".form .actions button:has-text('Kaydet ve uygula')"); confirm_rb()
        assert _uci("network.wan.proto") == "pppoa" and _uci("network.wan.vpi") == "8" and _uci("network.wan.vci") == "35" and _uci("network.wan.encaps") == "llc", "PPPoA kaydı"
    finally:
        _os.remove("/usr/lib/pppd/2.5.2/pppoatm.so"); _os.rmdir("/usr/lib/pppd/2.5.2"); _os.rmdir("/usr/lib/pppd")
    # geri al: DHCP, VLAN ve MAC yok
    pg.reload(); pg.wait_for_selector("h1:has-text('İnternet')")
    pg.click(".form .seg button:has-text('Otomatik (DHCP)')")
    pg.fill("input[aria-label='VLAN kimliği']", ""); pg.click("button:has-text('Varsayılana dön')")
    pg.click(".form .actions button:has-text('Kaydet ve uygula')"); confirm_rb()
    assert _uci("network.wan.device") == "wan" and _uci("network.wan.proto") == "dhcp", "WAN geri alındı"
    print("ok İnternet: VLAN + MAC kopyalama, PPPoE gelişmiş, PPPoA, DSL sekmesi/durumu/ATM köprüsü")

    # ── Servisler (VPN dahil): yalnız paket kuruluyken menüde
    pg.goto(BASE + "#/vpn/wireguard"); pg.wait_for_selector("h1:has-text('WireGuard')")
    pg.click(".page-head button:has-text('Arayüz ekle')"); pg.wait_for_selector(".modal:has-text('Yeni WireGuard arayüzü')")
    pg.click(".modal button:has-text('Üret')"); pg.wait_for_function("document.querySelector('.modal input[aria-label=\"Gizli anahtar\"]').value.length === 44")
    pg.fill(".modal input[aria-label='Arayüz adresi']", "10.9.0.1/24")
    pg.screenshot(path=f"{OUT}/90-wg-create.png"); audit(pg, "wireguard oluştur")
    pg.click(".modal-f button:has-text('Oluştur')"); confirm_rb()
    pg.wait_for_selector(".card-h h2:text-is('wg0')")
    assert "Allow-WireGuard-wg0" in open("/etc/config/firewall").read()
    pg.click(".card-h:has-text('Eşler') button:has-text('Ekle')"); pg.wait_for_selector(".modal:has-text('Yeni eş')")
    pg.fill(".modal input[placeholder='ör. Telefon']", "Telefon")
    pg.click(".modal button:has-text('Anahtar üret')")
    pg.wait_for_function("document.querySelector('.modal input[aria-label=\"İstemcinin açık anahtarı\"]').value.length === 44")
    assert pg.is_visible(".modal .badge:has-text('10.9.0.2/32')"), "önerilen istemci adresi yok"
    pg.click(".modal-f button:has-text('Kaydet')"); confirm_rb()
    pg.wait_for_selector("td b:text-is('Telefon')")
    pg.screenshot(path=f"{OUT}/91-wireguard.png", full_page=True); audit(pg, "wireguard")
    pg.click("button[aria-label='.conf indir Telefon']"); pg.wait_for_function("document.querySelector('.modal textarea')?.value.includes('[Interface]')")
    pg.fill(".modal input[aria-label='Sunucu adresi']", "evim.duckdns.org"); pg.keyboard.press("Tab")
    pg.wait_for_function("document.querySelector('.modal textarea').value.includes('Endpoint = evim.duckdns.org:51820')")
    pg.screenshot(path=f"{OUT}/92-wg-conf.png"); audit(pg, "wireguard .conf")
    with pg.expect_download() as dl: pg.click(".modal-f button:has-text('İndir')")
    assert "PrivateKey = " in open(dl.value.path()).read() and dl.value.suggested_filename == "Telefon.conf"
    pg.click(".modal-f button:has-text('Kapat')")
    print("ok WireGuard arayüz + eş + .conf indirme")

    pg.goto(BASE + "#/vpn/openvpn"); pg.wait_for_selector("td b:text-is('sample_client')")
    pg.click(".page-head button:has-text('.ovpn içe aktar')")
    pg.set_input_files(".modal input[type=file]", files=[{"name": "isyeri.ovpn", "mimeType": "text/plain",
        "buffer": b"client\ndev tun\nproto udp\nremote vpn.example.com 1194\nauth-user-pass\n"}])
    pg.click(".modal-f button:has-text('İçe aktar')"); pg.wait_for_selector(".modal:has-text('kullanıcı adı ve parola istiyor')")
    pg.fill(".modal input[aria-label='Kullanıcı adı']", "ali"); pg.fill(".modal input[type=password]", "p4ss")
    pg.screenshot(path=f"{OUT}/93-ovpn-import.png"); audit(pg, "openvpn içe aktar")
    pg.click(".modal-f button:has-text('İçe aktar')"); pg.wait_for_selector("td b:text-is('isyeri')")
    assert open("/etc/openvpn/isyeri.auth").read() == "ali\np4ss\n"
    pg.click("button[aria-label='Dosyayı düzenle isyeri']"); pg.wait_for_selector(".modal textarea")
    pg.click(".modal-f button:has-text('Vazgeç')")
    pg.screenshot(path=f"{OUT}/94-openvpn.png"); audit(pg, "openvpn")
    print("ok OpenVPN .ovpn içe aktarma (kullanıcı adı/parola dosyası)")

    pg.goto(BASE + "#/vpn/ddns"); pg.wait_for_selector("td:has-text('81.214.10.20')")
    pg.screenshot(path=f"{OUT}/95-ddns.png"); audit(pg, "ddns")
    pg.click("button[aria-label='Günlük myddns']"); pg.wait_for_selector(".modal pre:has-text('Güncelleme başarılı')")
    pg.keyboard.press("Escape"); pg.click(".modal button[aria-label='Kapat']") if pg.is_visible(".modal") else None
    pg.click("button[aria-label='Düzenle']"); pg.wait_for_selector(".modal:has-text('DDNS kaydı düzenle')")
    audit(pg, "ddns düzenle"); pg.click(".modal-f button:has-text('Vazgeç')")
    print("ok DDNS")

    pg.goto(BASE + "#/vpn/upnp"); pg.wait_for_selector("td b:text-is('Plex Media Server')")
    pg.screenshot(path=f"{OUT}/96-upnp.png"); audit(pg, "upnp")
    pg.click(".seg button:has-text('İzin kuralları')"); pg.wait_for_selector("td b:text-is('Default deny')")
    pg.click(".seg button:has-text('Ayarlar')"); pg.wait_for_selector("text=Güvenli mod"); audit(pg, "upnp ayarlar")
    print("ok UPnP")

    pg.goto(BASE + "#/system/uci"); pg.wait_for_selector("button.uci-f:text-is('ddns')")
    pg.click("button.uci-f:text-is('ddns')"); pg.wait_for_selector(".uci-sec:has-text('evim.duckdns.org')")
    assert not pg.is_visible(".uci-sec td:text-is('token123')"), "parola açıkta görünüyor"
    pg.click("button[aria-label='Göster password']"); pg.wait_for_selector(".uci-sec td:has-text('token123')")
    pg.click("button[aria-label='Gizle password']")
    pg.click("button[aria-label='Bölümü düzenle myddns']"); pg.wait_for_selector(".modal input[aria-label='Değer check_interval']")
    pg.fill(".modal input[aria-label='Değer check_interval']", "7")
    pg.screenshot(path=f"{OUT}/97-uci-edit.png"); audit(pg, "gelişmiş ayarlar düzenle")
    pg.click(".modal-f button:has-text('Kaydet')"); pg.wait_for_selector(".uci-sec td:text-is('7')")
    assert "check_interval '7'" in open("/etc/config/ddns").read()
    pg.fill("input[aria-label='Bölüm ya da ayar ara']", "duckdns")
    assert "token123" not in pg.inner_text(".uci-main"), "parola gizlenmedi"
    pg.screenshot(path=f"{OUT}/98-uci.png", full_page=True); audit(pg, "gelişmiş ayarlar")
    print("ok Gelişmiş ayarlar (UCI düzenleyici)")

    # işlemler: tablo dolu, CPU yüzdeleri sayı
    pg.goto(BASE + "#/status/processes"); pg.wait_for_selector("td:has-text('rpcd')"); pg.wait_for_timeout(3500)
    assert "NaN" not in pg.inner_text(".tbl")
    print("ok işlemler")

    # firmware: geçersiz imaj reddedilmeli
    open("/tmp/junk.bin", "wb").write(b"JUNK" * 1000)
    pg.goto(BASE + "#/system/firmware"); pg.wait_for_selector(".fdrop")
    pg.screenshot(path=f"{OUT}/74-firmware-empty.png"); audit(pg, "firmware boş")
    pg.set_input_files("input[type=file]", "/tmp/junk.bin")
    pg.wait_for_selector(".ffile:has-text('junk.bin')")
    pg.click("button:has-text('Yükle ve doğrula')")
    pg.wait_for_selector("text=Uygun değil", timeout=20000)
    assert pg.locator("button:has-text(\"Firmware'i yaz\")").is_disabled()
    pg.screenshot(path=f"{OUT}/73-firmware-invalid.png"); audit(pg, "firmware sonuç")
    pg.click("button:has-text('Vazgeç ve dosyayı sil')")
    print("ok firmware doğrulaması geçersiz imajı reddetti")

    # TailAdmin teması (varsayılan): glrail gibi ikon çubuğu + yanda açılan panel, TailAdmin biçiminde
    pg.set_viewport_size({"width": 1366, "height": 900}); pg.goto(BASE + "#/status/overview"); pg.wait_for_selector(".rail")
    assert pg.evaluate("document.documentElement.dataset.theme") == "tailadmin", "varsayılan tema TailAdmin Açık değil"
    assert pg.evaluate("Math.round(document.querySelector('.rail').getBoundingClientRect().width)") == 90, "TailAdmin ikon çubuğu 90 px değil"
    pg.hover(".rail-item:has-text('Ağ')"); pg.wait_for_selector(".rail-fly :text('Portlar')")
    fly = pg.evaluate("""(() => { const f = document.querySelector('.rail-fly'), r = f.getBoundingClientRect(), cs = getComputedStyle(f);
      const top = document.elementFromPoint(r.left + r.width / 2, r.top + r.height / 2);
      return { radius: cs.borderTopLeftRadius, minw: cs.minWidth, ontop: f.contains(top), icons: f.querySelectorAll('.rail-link svg').length }; })()""")
    assert fly["radius"] == "16px" and fly["minw"] == "260px" and fly["ontop"] and fly["icons"] >= 3, fly
    pg.screenshot(path=f"{OUT}/37-ta-rail.png"); audit(pg, "TailAdmin ikon çubuğu panel")
    pg.click(".rail-fly :text('Portlar')"); pg.wait_for_selector("h1:has-text('Portlar')")
    pg.goto(BASE + "#/status/overview"); pg.wait_for_selector("h1:has-text('Genel Bakış')")
    print("ok TailAdmin: ikon çubuğu + açılan panel (TailAdmin biçimi, içeriğin üstünde)")
    # GL.iNet ikon çubuğu testleri için GL temasına geç
    pg.click("button[aria-label='Tema']"); pg.locator("button[role=menuitemradio]").filter(has_text=re.compile(r"^\s*Varsayılan\s*$")).click()
    pg.wait_for_selector(".rail")

    # dar ikon çubuğu: grubun üzerine gelince sayfalar yanda açılır
    pg.set_viewport_size({"width": 1366, "height": 768})
    assert pg.evaluate("document.querySelector('.rail-items').scrollHeight <= document.querySelector('.rail-items').clientHeight"), "ikon çubuğu sığmıyor"
    assert not pg.is_visible(".gl-side"), "masaüstünde eski uzun menü görünüyor"
    pg.hover(".rail-item:has-text('Ağ')"); pg.wait_for_selector(".rail-fly :text('Portlar')")
    pg.screenshot(path=f"{OUT}/36-rail-flyout.png"); audit(pg, "ikon çubuğu açılır panel")
    pg.click(".rail-fly :text('Portlar')"); pg.wait_for_selector("h1:has-text('Portlar')")
    pg.wait_for_selector(".rail-fly", state="detached")
    pg.click(".rail-item:has-text('Sistem')"); pg.wait_for_selector(".rail-fly :text('Yedekleme')")
    pg.keyboard.press("Escape"); pg.wait_for_selector(".rail-fly", state="detached")
    assert not pg.is_visible(".rail-item:has-text('Genel Bakış')"), "menüde Genel Bakış var"
    pg.click(".rail-brand"); pg.wait_for_selector("h1:has-text('Genel Bakış')")
    pg.set_viewport_size({"width": 1366, "height": 900})
    print("ok ikon çubuğu sığıyor, açılır panel fare/tıklama/Esc ile çalışıyor")

    # cihaz adı değişince logo da değişmeli
    pg.goto(BASE + "#/system/general"); pg.wait_for_selector("text=Cihaz adı")
    pg.locator("input.inp").first.fill("Ev-Router")
    pg.click("button:has-text('Kaydet')")
    pg.wait_for_selector(".rail-host:has-text('Ev-Router')")
    print("ok logo cihaz adıyla güncellendi")
    pg.screenshot(path=f"{OUT}/34-brand.png")

    # Brovi (üst menü) düzeni
    set_layout(pg, "Üst menü"); pg.wait_for_selector(".topnav")
    pg.goto(BASE + "#/status/overview"); pg.wait_for_timeout(2500)
    pg.screenshot(path=f"{OUT}/35-layout-top.png")
    audit(pg, "top-layout/overview")

    # ASUS düzeni: başlık düğmeleri, durum satırı, Genel/Gelişmiş menü grupları, sekmeler, Ağ Haritası, form tablosu
    set_layout(pg, "ASUS"); pg.wait_for_selector(".as-menu")
    assert "layout 'asus'" in open("/etc/config/hx21").read(), "düzen router'a yazılmadı"
    pg.goto(BASE + "#/status/overview"); pg.wait_for_selector(".nm-side")
    assert pg.locator(".as-split").all_inner_texts() == ["Genel", "Gelişmiş ayarlar"], pg.locator(".as-split").all_inner_texts()
    assert pg.is_visible(".as-tbtn:has-text('Oturumu kapat')") and pg.is_visible(".as-tbtn:has-text('Yeniden Başlat')")
    assert "Firmware sürümü" in pg.inner_text(".as-status") and "OpenWrt" in pg.inner_text(".as-status")
    assert pg.inner_text(".nm-title").strip() == "Sistem durumu"
    pg.click(".nm-hit[aria-label='İstemciler']"); pg.wait_for_selector(".nm-list li")
    assert pg.inner_text(".nm-title").strip() == "İstemci durumu"
    pg.click(".nm-node.wide >> nth=0"); pg.wait_for_selector(".nm-title:text-is('İnternet durumu')")
    pg.screenshot(path=f"{OUT}/35a-layout-asus.png"); audit(pg, "asus/overview")
    pg.click(".as-item:has-text('Ağ')"); pg.wait_for_selector(".as-tab.on:has-text('Yerel Ağ')")
    lab = pg.locator(".as-box .field > label").first.bounding_box()
    assert 200 <= lab["width"] <= 262, f"form tablosu etiket sütunu {lab['width']}"
    pg.click(".as-tab:has-text('Arabirimler')"); pg.wait_for_selector(".as-tab.on:has-text('Arabirimler')")
    pg.goto(BASE + "#/wireless/wifi"); pg.wait_for_timeout(1500)
    pg.screenshot(path=f"{OUT}/35b-layout-asus-wifi.png"); audit(pg, "asus/wifi")
    set_layout(pg, "Sol menü"); pg.wait_for_selector(".rail")
    print("ok ASUS düzeni: başlık, durum satırı, menü grupları, sekmeler, Ağ Haritası, form tablosu")

    # mobil görünüm
    pg.set_viewport_size({"width": 390, "height": 844})
    pg.goto(BASE + "#/status/overview"); pg.wait_for_timeout(2500)
    pg.screenshot(path=f"{OUT}/40-mobile-overview.png", full_page=True)
    pg.goto(BASE + "#/wireless/wifi"); pg.wait_for_timeout(1200)
    pg.screenshot(path=f"{OUT}/41-mobile-wifi.png", full_page=True)
    pg.click(".gl-burger"); pg.wait_for_timeout(400)
    pg.screenshot(path=f"{OUT}/42-mobile-drawer.png")
    audit(pg, "mobil menü")
    pg.mouse.click(370, 400)

    pg.set_viewport_size({"width": 1366, "height": 900})
    # ── tema ve dil (üst çubuk; router'da saklanır) ──
    for th, name in (("dark", "Koyu"), ("classic", "Klasik"), ("tailadmin-dark", "TailAdmin Koyu"), ("tailadmin", "TailAdmin Açık"), ("default", "Varsayılan")):
        pg.click("button[aria-label='Tema']"); pg.locator("button[role=menuitemradio]").filter(has_text=re.compile(f"^\\s*{name}\\s*$")).click()
        pg.wait_for_function(f"document.documentElement.dataset.theme === '{th}'")
        for path in ("status/overview", "network/firewall", "status/realtime", "system/firmware", "status/clients", "network/ports", "wireless/wifi"):
            pg.goto(BASE + "#/" + path); pg.wait_for_timeout(1500)
            pg.screenshot(path=f"{OUT}/80-theme-{th}-{path.replace('/', '-')}.png")
            audit(pg, f"tema {th}: {path}")
            if path == "status/clients":   # MAC adresi bilgisi (üretici sorgusu) her temada satırda görünür düğme
                pg.locator("tr:has-text('calisma-laptop') button[aria-label^='MAC adresi bilgisi']").click()
                pg.wait_for_selector(".modal .kv:has-text('Beijing Xiaomi')", timeout=20000)
                pg.click(".modal-f button:has-text('Vazgeç')"); pg.wait_for_selector(".modal", state="detached")
    assert "theme 'default'" in open("/etc/config/hx21").read(), "tema router'a yazılmadı"
    print("ok temalar (TailAdmin Açık/TailAdmin Koyu/Varsayılan/Klasik/Koyu) erişilebilirlik taramasından geçti")
    pg.click("button.pref-btn"); pg.click("button[role=menuitemradio]:has-text('English')")
    pg.wait_for_selector(".rail :text('Clients')", timeout=15000)
    assert "lang 'en'" in open("/etc/config/hx21").read()
    pg.goto(BASE + "#/network/firewall"); pg.wait_for_timeout(1500)
    pg.screenshot(path=f"{OUT}/85-english-firewall.png"); audit(pg, "english firewall")
    pg.goto(BASE + "#/status/overview"); pg.wait_for_timeout(2500)
    pg.screenshot(path=f"{OUT}/86-english-overview.png")
    pg.click("button.pref-btn"); pg.click("button[role=menuitemradio]:has-text('Türkçe')")
    pg.wait_for_selector(".rail :text('Cihazlar')", timeout=15000)
    print("ok dil değiştirme (TR ⇄ EN)")

    # kalıcı ayarlar: tarayıcı verisi silinmiş yeni bir oturumda da dil/tema/düzen/grafik süresi router'dan gelmeli
    pg.click("button[aria-label='Tema']"); pg.locator("button[role=menuitemradio]").filter(has_text=re.compile(r"^\s*Koyu\s*$")).click()
    pg.goto(BASE + "#/status/realtime"); pg.wait_for_selector(".seg-sm button")
    pg.click(".seg-sm button:has-text('15 dk')"); pg.wait_for_timeout(800)
    set_layout(pg, "Üst menü"); pg.wait_for_timeout(800)
    cfg = open("/etc/config/hx21").read()
    assert "layout 'top'" in cfg and "range '900'" in cfg and "theme 'dark'" in cfg, cfg
    ctx2 = b.new_context(viewport={"width": 1366, "height": 900}); p2 = ctx2.new_page()
    p2.goto(BASE); p2.wait_for_function("document.documentElement.dataset.theme === 'dark'", timeout=10000)
    p2.fill("input[autocomplete=current-password]", "test1234"); p2.click("button:has-text('Giriş yap')")
    p2.wait_for_selector(".topnav", timeout=10000)   # üst menü düzeni geldi
    p2.goto(BASE + "#/status/realtime"); p2.wait_for_selector(".seg-sm button.on:has-text('15 dk')")
    p2.screenshot(path=f"{OUT}/87-persist-new-session.png")
    ctx2.close()
    set_layout(pg, "Sol menü"); pg.wait_for_selector(".rail")
    pg.click("button[aria-label='Tema']"); pg.locator("button[role=menuitemradio]").filter(has_text=re.compile(r"^\s*Varsayılan\s*$")).click(); pg.wait_for_timeout(500)
    print("ok ayarlar router'da kalıcı (yeni oturumda dil/tema/düzen/grafik süresi korunuyor)")

    # oturum düşerse girişe dönmeli (eski panelin "hep hata" sorunu)
    pg.set_viewport_size({"width": 1366, "height": 900})
    pg.evaluate("sessionStorage.setItem('hx21.sid','deadbeefdeadbeefdeadbeefdeadbeef')")
    pg.goto(BASE + "#/status/overview"); pg.reload()
    pg.wait_for_selector("text=Giriş yap", timeout=8000)
    print("ok oturum süresi dolunca giriş ekranına dönüyor")
    b.close()

import json; json.dump(contrast, open("/tmp/axe.json", "w"), ensure_ascii=False, indent=1)
print("\nERİŞİLEBİLİRLİK (axe-core, WCAG 2.1 AA):")
if not contrast: print("  ihlal yok")
for rid, items in contrast.items():
    print(f"  [{rid}] {len(items)} sayfada")
    for name, nodes in items[:3]:
        for n in nodes[:2]: print(f"     {name}: {n}")
    problems.append(f"axe: {rid}")
real = [x for x in problems if "401" not in x and "Oturum" not in x]
print("\nSORUNLAR:" if real else "\nTARAYICI TESTİ TEMİZ", *real, sep="\n  ")
sys.exit(1 if real else 0)
