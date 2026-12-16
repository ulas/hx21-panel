# hx21-panel 2

OpenWrt için hafif, LuCI'den bağımsız yönetim arayüzü. GL.iNet (oui) mantığıyla
yazıldı ama 256 MB RAM'li cihazlar için sadeleştirildi. **Ek servis çalıştırmaz**:
backend, zaten çalışan `rpcd`'ye eklenen tek bir ucode dosyasıdır.

![Genel bakış](docs/overview.png)

Kurulum: [aşağıda](#kurulum) · Kaldırma: [aşağıda](#kaldırma) · [Ekran görüntüleri](#ekran-görüntüleri)

## Neden v1 hata veriyordu, v2'de ne değişti

| v1 sorunu | v2 |
|---|---|
| Kurulum LuCI'yi siliyordu ama panel LuCI'nin `luci-rpc` nesnesine ve LuCI ACL'lerine bağımlıydı | Hiçbir LuCI parçasına bağımlı değil; LuCI silinince de çalışır, kaldırınca LuCI aynen geri gelir |
| Tarayıcı `/bin/sh` çalıştırıp çıktı ayrıştırıyordu (ACL'ye ve komut sürümüne kırılgan) | Tüm iş router'da `hx21` ubus nesnesinde; tarayıcı yalnız `hx21.*` çağırır |
| Oturum düşünce rpcd `error -32002` döner, panel bunu genel hata sanıyordu | Oturum düşerse giriş ekranına döner; ağ/kurulum/uygulama hataları ayrı mesajlarla |
| Yanlış ağ ayarı → router'a erişim kaybı | WAN/LAN değişikliği **90 sn içinde onaylanmazsa otomatik geri alınır** |
| `uci add` önbellek hataları | Her çağrıda yeni UCI cursor, doğrulama sunucuda |

## Özellikler

**Durum**
- Genel bakış: bağlantı şeması, canlı WAN grafiği, CPU/RAM/depolama/conntrack, sıcaklık
- Cihazlar: DHCP + ARP + Wi-Fi istemcileri birleşik; sinyal, hız, trafik; tek tıkla **sabit IP**, **internet engelleme** ya da **MAC adresi bilgisi** (üretici sorgusu; her tema ve düzende satırdaki düğmeyle)
- Anlık trafik, **gerçek zamanlı grafikler** (yük, işlemci/bellek, bağlantı sayısı, kablosuz sinyal/gürültü)
- **İşlemler** (CPU/bellek sıralı, sonlandırma), **ağ tabloları** (IPv4/IPv6 rotalar, ARP/komşular, izlenen bağlantılar)
- **Depolama:** disk kullanımı, takılı aygıtlar, bağlama noktaları ve swap (block-mount kuruluysa)
- Günlükler

**Ağ**
- İnternet (DHCP/PPPoE/**PPPoA**/Statik) — LuCI'deki WAN seçenekleriyle, sekme yok: seçilen bağlantı türünün tüm ayarları (hesap, fiber/VDSL2 VLAN ve MAC, dahili modemde VDSL2/ADSL hattı, gelişmiş) aynı sayfada altında: **VLAN (802.1q) etiketi ve QoS eşlemesi, MAC adresi değiştirme (bağlı bir cihazdan kopyalama)**, PPPoE gelişmiş (AC, servis adı, IPv6, LCP yankı, Host-Uniq, boşta kapanma), **PPPoA** (ADSL: VPI/VCI, VC-Mux/LLC kapsülleme, ATM cihazı; `ppp-mod-pppoa` paketi gerekir), DHCP gelişmiş (gönderilen ad, yayın bayrağı, client/vendor ID), varsayılan rota ve metrik; **DSL modemli cihazlarda** annex, ton, ATM/PTM, hat kipi, SNR ofseti, firmware, **ATM köprüleri (ADSL VPI/VCI)** ve hat durumu (hız, SNR)
- Yerel ağ, port görünümü, port yönlendirme, sabit IP
- **Arabirimler:** ekle/düzenle/sil, yeniden bağlan/durdur; statik/DHCP/DHCPv6/PPPoE (WireGuard arayüzleri WireGuard sayfasında), IPv6 önek devri; **cihazlar, köprüler, 802.1q VLAN, köprü VLAN filtreleme**
- **Güvenlik duvarı:** genel politika + flow offload, bölgeler, bölgeler arası yönlendirme, **trafik kuralları (sıralanabilir)**, port yönlendirme, NAT kuralları
- **DHCP ve DNS:** dnsmasq ayarları (yönlendirme, rebind koruması, önbellek…), arabirim başına DHCP/DHCPv6/RA, statik kiralar, A/AAAA ve CNAME kayıtları
- **Statik rotalar** (IPv4/IPv6)
- **SQM / QoS** (yalnız `sqm-scripts` kuruluysa görünür)
- **Reklam engelleme** (yalnız `adblock-fast` kuruluysa görünür): ayarlar, izin/engel alanları, engelleme listeleri

**Servisler** (her sayfa yalnız ilgili paket kuruluysa menüde görünür; Paketler'den kurunca hemen eklenir)
- **WireGuard** (`wireguard-tools`): arayüz oluştur (anahtar üret, LAN bölgesine ekle, WAN'da UDP portunu aç), eş ekle/düzenle, son el sıkışma ve trafik, istemci için hazır **.conf indirme**
- **OpenVPN** (`openvpn-*`): **.ovpn içe aktarma** (kullanıcı adı/parola isteyen dosyalar için yalnız root'un okuyabildiği `.auth` dosyası), aç/kapat, dosyayı düzenleme
- **Dinamik DNS** (`ddns-scripts`): sağlayıcı listesi, kayıtlı IP ve son güncelleme, günlük
- **UPnP** (`miniupnpd`): açık port eşlemeleri, ayarlar, izin kuralları

**Kablosuz**
- Bant başına ayar, çevre tarama + en boş kanal önerisi, misafir ağı
- **Gelişmiş:** çoklu SSID (ekle/sil), MAC süzgeci, 802.11r/w, istemci/mesh modu; radyo ayrıntıları; **istemci modu** (taranan ağa tek tıkla bağlan → wwan)

**Sistem**
- Cihaz adı, saat, parola, başlangıç (init.d servisleri), enerji (governor, LED, gece Wi-Fi), yedekleme, yeniden başlat
- **Yönetim:** SSH (dropbear) ayarları, yetkili SSH anahtarları, HTTPS yönlendirme (ustream kuruluysa), LED kuralları
- **Zamanlı görevler** (crontab, satır doğrulamalı) ve **açılış komutları** (rc.local)
- **Gelişmiş ayarlar:** `/etc/config` altındaki her dosyayı bölüm bölüm düzenleme (LuCI'nin UCI düzenleyicisi gibi); ayrı sayfası olmayan paketlerin ayarları da buradan
- **Paketler:** kurulu paketler, arama, kur/kaldır (canlı çıktı); panelin çalışması için gerekli paketler kaldırılamaz
- **Firmware yükseltme:** yükle → `sysupgrade -T` ile doğrula → ayarları koruyarak ya da sıfırlayarak yaz. **Panel yükseltmeden sonra da açılır** (dosyaları `/etc/sysupgrade.conf`'a eklenir)

**Araçlar:** ping/traceroute/nslookup

**Görünüm**
- GL.iNet daraltılmış menüsü gibi dar ikon çubuğu: Genel Bakış, İnternet, Kablosuz ve Cihazlar tek tıkla; İzleme, Ağ, Güvenlik ve Sistem gruplarının sayfaları simgenin üzerine gelince yanda açılır. Her ekranda sığar
- GL.iNet kart düzeni: her bölüm gri başlık şeritli ayrı kart; tablolarda satır işlemleri küçük simge düğmeleri; Portlar sayfasında GL tarzı cihaz arka paneli
- Temalar: GL.iNet **Varsayılan**, **Koyu**, **Klasik** (renkler GL firmware'inin kendi tema belirteçlerinden), **TailAdmin Açık** ve **TailAdmin Koyu** (TailAdmin Vue paleti, Outfit yazı tipi) ve **Sistemle aynı**; dil: **English / Türkçe**. Yeni kurulumda tema **TailAdmin Açık**, dil **English**; ikisi de üst çubuktan değiştirilir ve router'da saklanır (her tarayıcıda aynı). Grafik çizgileri yumuşak (monoton eğri)
- Grafikler (uPlot): üzerine gelince o anki saat ve değerler, birimli eksenler, 1 dk / 5 dk / 15 dk / 1 sa süre seçimi; geçmiş sayfa değiştirince kaybolmaz
- Üzerine gelince bilgi kartları: port kartları (hız, dupleks, anlık/toplam trafik, MAC), cihazlar (IPv4/IPv6, sinyal, bağlantı hızı, kira bitişi), ayarların yanındaki (i) simgesi (ne işe yarar + OpenWrt'deki adı)

Ctrl+K komut paleti, mobil uyum, üç yerleşim (üst çubuktaki **Düzen** menüsünden): **sol menü** (varsayılan), **Brovi tarzı üst menü** ya da **ASUS** (ASUSWRT arayüzü gibi). Sol menü dar ikon çubuğu + üzerine gelince yanda açılan paneldir (glrail gibi); TailAdmin temalarında çubuk ve panel TailAdmin biçimindedir (90 px çubuk, TailAdmin açılır menü kutusu). ASUS düzeni demoui.asus.com ölçülerine göre: 998 px ortalı çerçeve, Oturumu kapat / Yeniden başlat düğmeli başlık ve dil listesi, durum satırı (model, firmware, SSID), *Genel* ve *Gelişmiş ayarlar* gruplu ikonlu sol menü, bölüm sayfaları üstte sekme, ayarlar 260 px etiket sütunlu form tablosu, Genel Bakış yerine tıklanabilir **Ağ Haritası** + Sistem durumu paneli. Üç düzen de beş temanın renkleriyle çalışır.
Adres kısa kalır (GL.iNet gibi `192.168.1.1/#/login`): `?lang=`, `?next=` gibi parametreler adrese yazılmaz. Dar ekranda yana kayan tablolar klavyeyle de (Tab + ok tuşları) kaydırılabilir. Genel Bakış router durumunu 5 sn'de bir sorar (router işlemcisini yormamak için).
Ağ, güvenlik duvarı, DHCP ve kablosuz değişiklikleri **90 sn içinde onaylanmazsa otomatik geri alınır**. Tüm girdiler router tarafında doğrulanır.

## Kurulum

Router'a SSH ile bağlanın:

```sh
wget -qO- https://raw.githubusercontent.com/ulas/hx21-panel/main/install.sh | sh
```

Sonra doğrudan **`http://192.168.1.1/`** adresine gidip root parolasıyla girin.

> **Dikkat:** Kurulum LuCI'yi kaldırır. Geri istemek için kaldırma betiğini çalıştırın; kaldırılan paketlerin hepsi geri kurulur.

### Kurulum betiği ne yapar

1. Panelin ihtiyaç duyduğu paketleri kurar: `rpcd rpcd-mod-ucode ucode-mod-fs ucode-mod-uci ucode-mod-ubus ucode-mod-uloop uhttpd uhttpd-mod-ubus cgi-io rpcd-mod-iwinfo`.
2. Bu paketleri "elle kurulmuş" olarak işaretler; LuCI kaldırılırken bağımlılık olarak silinmezler.
3. Paneli `/www/hx21/` klasörüne, backend'i `/usr/share/rpcd/` altına kurar.
4. Panelin backend'i yüklendiğini doğrular; **hata olursa LuCI'ye dokunmadan durur**.
5. **Tüm `luci-*` paketlerini kaldırır** (arayüz, temalar, uygulamalar, dil paketleri). Kaldırılan liste `/etc/hx21-luci.list` dosyasına yazılır.
6. Paneli ana sayfaya koyar (`http://192.168.1.1/`), `/ubus` köprüsünü açar, `rpcd` ve `uhttpd`'yi yeniden başlatır.
7. Panel dosyalarını `/etc/sysupgrade.conf`'a ekler: firmware yükseltmede (ayarlar korunarak) panel silinmez.

Ağ, Wi-Fi ve güvenlik duvarı ayarlarına dokunmaz. v1'in kalıntılarını (`/www/ui`, `hx21-panel.json`) temizler.

> GitHub'a yeni sürüm yükledikten hemen sonra kuruyorsanız, `raw.githubusercontent.com` eski dosyayı 5 dakikaya kadar önbellekten verebilir. Önbelleği atlamak için:
> `wget -qO- "https://raw.githubusercontent.com/ulas/hx21-panel/main/install.sh?$(date +%s)" | sh`

## Kaldırma

```sh
wget -qO- https://raw.githubusercontent.com/ulas/hx21-panel/main/uninstall.sh | sh
```

- Panel dosyalarını, backend'i, ACL dosyasını ve açılış betiğini siler.
- **Kurulumda kaldırılan LuCI paketlerinin hepsini geri kurar** (`/etc/hx21-luci.list`; internet gerekir). Liste yoksa temel `luci` paketini kurar.
- Panelin kurduğu Wi-Fi zamanlayıcı satırlarını crontab'dan, panel satırlarını `/etc/sysupgrade.conf`'tan çıkarır.
- Ana sayfa yönlendirmesini ve LuCI'nin uhttpd bağlantısını (`ucode_prefix`) geri yükler; `http://192.168.1.1/` yine LuCI'yi açar.
- Ayarlarınıza dokunmaz. Panelle açtığınız misafir ağı, engelleme kuralları ve enerji ayarları **olduğu gibi kalır**.

Panelin eklediği misafir ağını, cihaz engelleme kurallarını ve enerji ayarlarını da silmek için:

```sh
wget -qO- https://raw.githubusercontent.com/ulas/hx21-panel/main/uninstall.sh | HX21_PURGE=1 sh
```

## Ekran görüntüleri

| | |
|---|---|
| ![Giriş](docs/login.png) **Giriş** | ![Genel bakış](docs/overview.png) **Genel bakış:** bağlantı şeması, canlı trafik |
| ![Cihazlar](docs/clients.png) **Cihazlar:** sinyal, hız, sabit IP, engelleme | ![Portlar](docs/ports.png) **Portlar** |
| ![Wi-Fi](docs/wifi.png) **Wi-Fi:** bant başına ayar | ![Tarama](docs/scan.png) **Kanal tarama** ve en boş kanal önerisi |
| ![Misafir ağı](docs/guest.png) **Misafir ağı** | ![Port yönlendirme](docs/forward.png) **Port yönlendirme** |
| ![Enerji](docs/power.png) **Enerji:** governor, LED, Wi-Fi zamanlayıcı | ![Geri alma](docs/rollback.png) **Güvenli uygulama:** onaylanmazsa geri alınır |
| ![Üst menü](docs/layout-top.png) **Alternatif yerleşim:** üst menü (luci-theme-hx21 düzeni) | ![Mobil](docs/mobile.png) **Mobil** menü |
| ![ASUS düzeni](docs/layout-asus.png) **ASUS düzeni:** Ağ Haritası ve Sistem durumu | ![ASUS form tablosu](docs/layout-asus-wifi.png) **ASUS düzeni:** form tablosu |
| ![Arabirimler](docs/interfaces.png) **Arabirimler** | ![Güvenlik duvarı](docs/firewall.png) **Güvenlik duvarı:** sıralanabilir kurallar |
| ![DHCP ve DNS](docs/dhcp-dns.png) **DHCP ve DNS** | ![Kablosuz gelişmiş](docs/wifi-advanced.png) **Çoklu SSID**, MAC süzgeci, istemci modu |
| ![Grafikler](docs/realtime.png) **Gerçek zamanlı grafikler** | ![Paketler](docs/packages.png) **Paket yöneticisi** |
| ![Firmware](docs/firmware.png) **Firmware yükseltme:** uyumsuz imaj reddedilir | ![Koyu tema](docs/theme-dark.png) **Koyu tema** (GL.iNet dark) |
| ![Klasik tema](docs/theme-classic.png) **Klasik tema** (GL.iNet classic) | ![English](docs/english.png) **English** arayüz |
| ![TailAdmin menü](docs/ta-rail.png) **TailAdmin menüsü:** ikon çubuğu + açılan panel | |
| ![İnternet VLAN ve MAC](docs/internet-vlan-mac.png) **İnternet:** PPPoE altında fiber/VDSL2 VLAN ve MAC | ![İnternet DSL](docs/internet-dsl.png) **DSL** ayarları, ATM köprüsü ve hat durumu |
| ![İnternet PPPoA](docs/internet-pppoa.png) **PPPoA** (ADSL): VPI/VCI ve kapsülleme | |
| ![TailAdmin Açık](docs/theme-tailadmin.png) **TailAdmin Açık** teması (varsayılan) | ![TailAdmin Koyu](docs/theme-tailadmin-dark.png) **TailAdmin Koyu** teması |
| ![Menü](docs/menu.png) **İkon çubuğu menü:** grup sayfaları yanda açılır | ![Cihaz](docs/device.png) **Cihaz adı** ve MAC üretici sorgusu |
| ![WireGuard](docs/wireguard.png) **WireGuard:** eşler, el sıkışma, .conf indirme | ![OpenVPN](docs/openvpn.png) **OpenVPN:** .ovpn içe aktarma |
| ![Gelişmiş ayarlar](docs/uci-editor.png) **Gelişmiş ayarlar:** tüm /etc/config dosyaları | |

## Mimari

```
Tarayıcı (Vue 3, ~230 KB)  ──POST /ubus JSON-RPC──▶  uhttpd-mod-ubus
                                                       │ oturum + ACL (rpcd)
                                                       ▼
                                   rpcd ── ucode eklentisi /usr/share/rpcd/ucode/hx21.uc
                                            ├─ uci (okuma/yazma/commit)
                                            ├─ ubus: network.*, hostapd.*, iwinfo, service, system
                                            └─ arka planda servis yeniden yükleme
```

| Dosya | Görev |
|---|---|
| `root/usr/share/rpcd/ucode/hx21.uc` | Tüm backend: 62 yöntem, doğrulama, geri alma zamanlayıcısı |
| `root/usr/share/rpcd/acl.d/hx21.json` | Okuma/yazma yetki ayrımı |
| `root/etc/init.d/hx21` | Açılışta governor ve LED ayarını uygular |
| `root/www/hx21/` | Derlenmiş arayüz (sayfa başına ayrı, hash'li parça) |
| `web/` | Vue kaynak kodu |

GL.iNet'ten farkları: nginx + Lua + ayrı oturum servisi yerine stok uhttpd + rpcd
kullanılır (ek RAM ~0); sayfalar `eval()` yerine Vite'ın dinamik `import()`'uyla
yüklenir ve tarayıcı önbelleği çalışır.

## Geliştirme ve test

```sh
cd web && npm ci && npm run build      # → root/www/hx21
```

`test/` klasörü gerçek OpenWrt bileşenleriyle (libubox, ubus, uci, ucode, rpcd,
uhttpd kaynaktan derlenmiş) yerel test ortamı kurar; netifd/hostapd gibi sistem
nesnelerini `mock-ubus.uc` taklit eder:

```sh
sh test/up.sh                 # http://127.0.0.1:8080/  (root / test1234)
python3 test/api_test.py      # backend: her yöntem + hatalı girdi + geri alma
python3 test/api_test2.py     # 2.1 yöntemleri: şema doğrulama, firewall/dhcp/wifi CRUD, paket işleri, firmware
python3 test/e2e.py           # tarayıcı: tüm sayfalar, etkileşimler, axe-core WCAG 2.1 AA taraması
sh test/musl-check.sh         # backend'i musl ile derlenmiş ucode'da ayrıştırır (OpenWrt musl kullanır)
sh test/all.sh                # hepsi + README görüntülerini yenile
```

Test ortamı OpenWrt 25.12 paketlerindeki ucode, rpcd ve uhttpd commit'leriyle derlenir
(`test/build-openwrt-host.sh`). `iwinfo` nesnesi gerçekteki gibi rpcd'nin içinde çalışır;
kurulum betiği yalnız busybox komutlarıyla sınanır.

GL temalarının renkleri GL.iNet gl-sdk4 firmware'indeki `/www/theme/*.css` belirteçlerinden
`tools/gl-tokens.py` ile birebir üretilir (`web/src/style.css`, `--gl-*` / `--g-*`). TailAdmin temaları
TailAdmin Vue şablonunun paletini (`--ta-*`) kullanır. Bir referans rengi WCAG AA'yı geçmiyorsa aynı
paletten bir ton koyusu/açığı kullanılır; `style.css`'te bu satırlar `AA:` yorumuyla, asıl değerle birlikte işaretlidir.
Beş temada da axe-core taraması (WCAG 2.1 AA) temiz geçer; yazı kontrastı ≥4.5:1, denetim kenarları ≥3:1.

## Lisans

MIT. Montserrat ve Outfit yazı tipleri SIL OFL 1.1. TailAdmin renk paleti TailAdmin Vue şablonundan (MIT).
