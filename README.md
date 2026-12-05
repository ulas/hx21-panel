# hx21-panel

LuCI'den bağımsız, Vue 3 + TailwindCSS ile yazılmış standalone OpenWrt yönetim
arayüzü. OpenWrt'nin yerel **ubus** API'siyle (rpcd + `uhttpd-mod-ubus`, `/ubus`
JSON-RPC) konuşur; oturum/yetki için ubus oturumu + rpcd ACL kullanır. hx21 renk
paleti (ink/sage/beige/off-white, Montserrat, Lucide), FreshTomato menü/dashboard
düzeni.

> Durum: **1. aşama — Dashboard (Genel Bakış)** çalışır. Diğer sayfalar yer
> tutucudur ve sonraki aşamalarda, her biri onayınla eklenecek.

## Mimari

- **Önyüz:** Vue 3 (`<script setup>`) + vue-router (hash history) + Tailwind v4.
- **ubus istemcisi:** `src/lib/ubus.js` — `/ubus` adresine JSON-RPC 2.0 `call`,
  tekli + toplu (`batch`), oturum yönetimi.
- **Auth:** `session login` (root) → `ubus_rpc_session` token; `sessionStorage`'da
  tutulur, router guard korur.
- **Yetki:** root girişi varsayılan rpcd yapılandırmasında `read *` / `write *`
  olduğundan çoğu okuma/yazma doğrudan çalışır. Dosya-tabanlı okumalar (disk df,
  CPU sıcaklığı) için `files/usr/share/rpcd/acl.d/hx21-panel.json` eklenir.

## Gereksinimler (router'da)

- `rpcd`, `uhttpd`, **`uhttpd-mod-ubus`** (LuCI kuruluysa genelde vardır).
- `/ubus` ucu açık olmalı. `/etc/config/uhttpd` içinde `main` bölümünde:
  `list ubus_prefix '/ubus'` (LuCI varsa zaten böyledir).
- Cihaz/kiralama panelleri için `rpcd-mod-luci` (luci-rpc) — LuCI kuruluysa vardır.
- Kablosuz paneli için `iwinfo`.

## Kurulum

Uygulama `/panel/` tabanına göre derlenir (`vite.config.js` → `base`) ve
router'da `/www/panel/` altına kurulur (uhttpd kökü `/www` olduğundan `/panel/`
adresinden servis edilir).

> **Önemli:** Varsayılan kurulumda **LuCI web arayüzü kaldırılır**; kaldırma
> betiği çalıştırıldığında **LuCI geri kurulur**. Kaldırma sırasında LuCI'yi
> indirmek için routerda **internet** gerekir. hx21-panel'in bağlı olduğu backend
> paketleri (**rpcd-mod-luci, uhttpd-mod-ubus, iwinfo**) LuCI kaldırılırken
> KORUNUR. LuCI'yi tutmak isterseniz: `KEEP_LUCI=1 sh install.sh`.

### A) GitHub'dan tek satır (önerilen)

Router'a SSH ile bağlanıp aşağıdaki komutlardan **yalnızca ihtiyacın olanı** çalıştır.

**Kurmak için** (LuCI kaldırılır, hx21-panel `/panel/` altına kurulur):

```sh
wget -qO- https://raw.githubusercontent.com/ulas/hx21-panel/main/install.sh | sh
```

Kurulduktan sonra: `http://192.168.1.1/panel/` — root şifrenle giriş.

**Kaldırmak için** (hx21-panel kaldırılır, LuCI geri kurulur):

```sh
wget -qO- https://raw.githubusercontent.com/ulas/hx21-panel/main/uninstall.sh | sh
```

**LuCI'yi kaldırmadan kurmak için** (ikisi bir arada çalışır):

```sh
wget -qO- https://raw.githubusercontent.com/ulas/hx21-panel/main/install.sh | KEEP_LUCI=1 sh
```

### B) Çıkarılmış arşivden (yerel)

Bu depoyu/tarball'ı routera kopyalayıp:

Kurmak için:

```sh
cd hx21-panel
sh install.sh
```

Kaldırmak için:

```sh
cd hx21-panel
sh uninstall.sh
```

### C) Elle (betiksiz)

```sh
npm install && npm run build                       # çıktı: dist/
ssh root@192.168.1.1 'mkdir -p /www/panel'
scp -r dist/* root@192.168.1.1:/www/panel/
scp files/usr/share/rpcd/acl.d/hx21-panel.json root@192.168.1.1:/usr/share/rpcd/acl.d/
ssh root@192.168.1.1 '/etc/init.d/rpcd restart; /etc/init.d/uhttpd restart'
# → http://192.168.1.1/panel/
```

### Betikler ne yapıyor?

`install.sh`:
1. Paket yöneticisini saptar (OpenWrt 25.12+ **apk**, öncesi **opkg**).
2. Gereksinimleri kurar (eksikse): `uhttpd-mod-ubus`, `rpcd-mod-luci`, `iwinfo`.
3. Web dosyalarını `/www/panel/` altına yazar (yerel `dist/` veya GitHub
   `dist.tar.gz`), ACL'i `/usr/share/rpcd/acl.d/` altına kurar.
4. Kök `/` → `/panel/` yönlendirmesi ekler (`/www/index.html`).
5. `/ubus` açık değilse açar (`uci set uhttpd.main.ubus_prefix=/ubus`).
6. `KEEP_LUCI=1` değilse **LuCI web paketlerini** (`luci*`) kaldırır — backend
   (`rpcd-mod-luci`/`uhttpd-mod-ubus`/`iwinfo`) korunur.
7. `rpcd` ve `uhttpd`'yi yeniden başlatır.

`uninstall.sh`:
1. `/www/panel/`, ACL ve kök yönlendirmeyi siler.
2. `SKIP_LUCI=1` değilse **LuCI'yi geri kurar** (`apk add luci` / `opkg install luci`).
3. `rpcd` ve `uhttpd`'yi yeniden başlatır.

> `dist.tar.gz` depoda bulunur (tek-satır kurulumun indirdiği hazır web paketi).
> Kaynakta değişiklik yaparsan `npm run build && tar -czf dist.tar.gz -C dist .`
> ile güncelle ve depoya ekle.

## Geliştirme

```sh
npm run dev
```
Yerel geliştirmede `/ubus` router'da olduğundan, test için router IP'sine proxy
kurmak ya da `window.__HX21_UBUS__ = "http://192.168.1.1/ubus"` tanımlamak
gerekir (CORS ayarına dikkat).

## Proje yapısı

```
src/
  lib/
    ubus.js        # /ubus JSON-RPC istemcisi
    auth.js        # oturum (login/logout/verify)
    system.js      # paylaşılan board/hostname/lanip
    dashboard.js   # Dashboard veri katmanı (ubus çağrıları + poll)
    format.js      # bayt/süre/yüzde biçimleyiciler
    icons.js       # Lucide ikon haritası
  data/menu.js     # FreshTomato düzeninde menü ağacı (→ OpenWrt fonksiyonları)
  components/      # Sidebar, TopHeader, Panel, Field
  pages/           # Login, Dashboard, Placeholder
files/             # router'a kurulacak ek dosyalar (rpcd ACL)
```

## Sonraki aşamalar (onayınla)

Menü ağacındaki her bölüm sırayla eklenecek: Durum (Cihaz Listesi, Günlükler) →
Temel (Arayüzler, Kablosuz, DHCP…) → Gelişmiş → Port Yönlendirme → QoS → Erişim →
USB/NAS → VPN → Yönetim. Paket-bağımlı öğeler "kur" ipucuyla gösterilir.
