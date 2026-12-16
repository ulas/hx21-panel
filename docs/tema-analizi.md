# GL.iNet firmware tema analizi ve panel eşlemesi

Kaynak: `be14000-4_11_0_beta7` (GL-BE14000, firmware 4.11.0 beta7) sysupgrade imajı → squashfs →
`/www/theme/base.css`, `/www/theme/{default,classic,dark}/index.css.gz`, `/www/js/app.*.js` ve
`/www/views/gl-sdk4-ui-*.common.js.gz` içindeki gömülü CSS. Belirteç bloğu `tools/gl-tokens.py` ile üretilir.

## 1. Tema sistemi nasıl çalışıyor

- **Üç tema, bu sırayla:** `default`, `classic`, `dark` — arayüzdeki adları *Default / Classic / Dark* (`gl-sdk4-ui-home` çevirileri: Default/Classic/Dark, 默认/经典/暗色). Liste `theme_list` ile router'dan da gelebilir ama bu firmware'in arka ucu (oui-httpd rpc) bunu vermiyor, `/www/theme` altında da yalnız bu üç klasör var → seçenek sayısı 3. ExpressVPN markalı cihazlardaki görünüm ayrı bir seçenek değil, classic'in üstüne kendiliğinden giydirilir. "Sistemle aynı" seçeneği **yok**; bu panele özgü bir ektir.
- Seçim tarayıcıda `localStorage.theme` olarak tutulur (router'da değil). `$setTheme()` ilgili `/theme/<ad>/index.css`'i `<link>` olarak yükler.
- `base.css` = ham palet (`--gl-gray-*`, `--gl-purple-*`, `--gl-blue-*`, `--gl-teal-*`, `--gl-green-*`, `--gl-yellow-*`, `--gl-red-*`).
  Her tema dosyası **aynı 74 anlamsal belirteci** bu palete bağlar; bileşenler yalnız anlamsal belirteçleri kullanır.
- Grafikler (ECharts) renkleri çalışma anında `$getThemeRealVal('--…')` ile okur: eksen yazısı `--text-weak`, eksen çizgisi `--border`, seriler `--graph-line1/2`.
- Yazı tipi: `Helvetica Neue, Helvetica, Arial, PingFang SC, …` (sistem yazı tipi), gövde 14 px.
- ExpressVPN markalı cihazlarda `classic` temanın üzerine ayrıca `#app.is-expressvpn-classic` ile koyu yeşil degrade giydirilir.

## 2. Anlamsal belirteçler (çözümlenmiş değerler)

Gradyanlar: `--background-status-panel` ve `--background-login` → default mor radyal (`#05022F → #372998`),
classic gri-yeşil (`#2D3441 → #286B64`, girişte çok katmanlı turkuaz), dark lacivert (`#0F1941 → #080827`).

| Belirteç | default | classic | dark |
|---|---|---|---|
| `--primary` | `#5272f7` | `#02b6d2` | `#4665de` |
| `--primary-hover` | `#425bc6` | `#0292a8` | `#425bc6` |
| `--primary-disabled` | `#869cf9` | `#99e2ed` | `#2d3d85` |
| `--primary-background` | `#eef1fe` | `#e6f8fb` | `#212e63` |
| `--secondary` | `#02b6d2` | `#00a091` | `#02a4bd` |
| `--secondary-hover` | `#0292a8` | `#007a6f` | `#0292a8` |
| `--secondary-disabled` | `#99e2ed` | `#99e2ed` | `#017582` |
| `--secondary-background` | `#e6f8fb` | `#e6f8fb` | `#015b69` |
| `--error` | `#e04c7e` | `#e04c7e` | `#c94471` |
| `--error-hover` | `#b33d65` | `#b33d65` | `#b33d65` |
| `--error-disabled` | `#f3b7cb` | `#f3b7cb` | `#802b48` |
| `--error-background` | `#fcedf2` | `#fcedf2` | `#5a1e32` |
| `--info` | `#212e63` | `#015b69` | `#b9b9bd` |
| `--info-hover` | `#425bc6` | `#0292a8` | `#555557` |
| `--info-disabled` | `#b9c6fc` | `#99e2ed` | `#ebebf0` |
| `--info-background` | `#eef1fe` | `#e6f8fb` | `#333366` |
| `--success` | `#00c8b5` | `#00c8b5` | `#00c8b5` |
| `--success-hover` | `#00a091` | `#00a091` | `#00a091` |
| `--success-disabled` | `#99e8e0` | `#99e8e0` | `#99e8e0` |
| `--success-background` | `#e7f9f8` | `#e7f9f8` | `#00645b` |
| `--warning` | `#f5a623` | `#f5a623` | `#db951f` |
| `--warning-hover` | `#c4851c` | `#c4851c` | `#c4851c` |
| `--warning-disabled` | `#fbdba7` | `#fbdba7` | `#855a13` |
| `--warning-background` | `#fef6e9` | `#fef6e9` | `#62420e` |
| `--text-header` | `#3c3c3d` | `#3c3c3d` | `#ebebf0` |
| `--text-nav` | `#333366` | `#222223` | `#cdcee0` |
| `--text-title` | `#1f1f3d` | `#3c3c3d` | `#d2d2d6` |
| `--text-subtitle` | `#555557` | `#555557` | `#d2d2d6` |
| `--text-strong` | `#000` | `#000` | `#fff` |
| `--text-regular` | `#141427` | `#3c3c3d` | `#b9b9bd` |
| `--text-weak` | `#333366` | `#555557` | `#9195aa` |
| `--text-hint` | `#b9b9bd` | `#b9b9bd` | `#555557` |
| `--text-disabled` | `#a0a0a3` | `#a0a0a3` | `#87878a` |
| `--text-badge` | `#87878a` | `#87878a` | `#d2d2d6` |
| `--background-main` | `#ebebf0` | `#d2d2d6` | `#000` |
| `--background-header` | `#fff` | `#fff` | `#1f1f3d` |
| `--background-content` | `#ebebf0` | `#ebebf0` | `#222223` |
| `--background-card` | `#fff` | `#fff` | `#141427` |
| `--background-title` | `#f2f2f7` | `#f2f2f7` | `#0a0a14` |
| `--background-subtitle` | `#f2f2f7` | `#f2f2f7` | `#1f1f3d` |
| `--background-collapse` | `#ebebf0` | `#ebebf0` | `#ebebf0` |
| `--background-controller` | `#fff` | `#fff` | `#fff` |
| `--background-disabled` | `#ebebf0` | `#ebebf0` | `#555557` |
| `--background-badge` | `#d2d2d6` | `#d2d2d6` | `#87878a` |
| `--border` | `#d2d2d6` | `#d2d2d6` | `#87878a` |
| `--divider` | `#ebebf0` | `#ebebf0` | `#3c3c3d` |
| `--shadow` | `#d2d2d6` | `#d2d2d6` | `#0a0a14` |
| `--mask` | `rgba(16, 18, 35, 0.24)` | `rgba(16, 18, 35, 0.24)` | `rgba(16, 18, 35, 0.24)` |
| `--ssid-background` | `rgba(120, 122, 147, 0.24)` | `rgba(120, 122, 147, 0.24)` | `rgba(120, 122, 147, 0.24)` |
| `--logo` | `#3c3c3d` | `#3c3c3d` | `#d2d2d6` |
| `--text-menu` | `#cdcee0` | `#ebebf0` | `#d2d2d6` |
| `--text-menu-hover` | `#fff` | `#fff` | `#fff` |
| `--text-menu-active` | `#4bd9cc` | `#4ecce0` | `#00ad9d` |
| `--background-menu` | `#141427` | `#3c3c3d` | `#141427` |
| `--background-submenu` | `#0a0a14` | `#222223` | `#0a0a14` |
| `--icon` | `#87878a` | `#87878a` | `#b9b9bd` |
| `--icon-hover` | `#6f6f71` | `#6f6f71` | `#3c3c3d` |
| `--icon-active` | `#d2d2d6` | `#d2d2d6` | `#d2d2d6` |
| `--icon-disabled` | `#d2d2d6` | `#d2d2d6` | `#d2d2d6` |
| `--text-status-panel` | `#9195aa` | `#87878a` | `#9195aa` |
| `--text-status-panel-active` | `#4bd9cc` | `#4bd9cc` | `#00c8b5` |
| `--text-status-panel-hover` | `#fff` | `#fff` | `#fff` |
| `--text-status-panel-active-hover` | `#425bc6` | `#00a091` | `#425bc6` |
| `--menu-scrollbar` | `rgba(145, 149, 170, 0.4)` | `rgba(145, 149, 170, 0.4)` | `rgba(145, 149, 170, 0.4)` |
| `--menu-scrollbar-hover` | `rgba(145, 149, 170, 0.4)` | `rgba(145, 149, 170, 0.4)` | `rgba(145, 149, 170, 0.4)` |
| `--scrollbar` | `rgba(145, 149, 170, 0.4)` | `rgba(145, 149, 170, 0.4)` | `rgba(145, 149, 170, 0.4)` |
| `--scrollbar-hover` | `rgba(145, 149, 170, 0.4)` | `rgba(145, 149, 170, 0.4)` | `rgba(145, 149, 170, 0.4)` |
| `--text-button` | `#5272f7` | `#02b6d2` | `#4665de` |
| `--text-button-hover` | `#425bc6` | `#0292a8` | `#425bc6` |
| `--text-button-disabled` | `#869cf9` | `#99e2ed` | `#2d3d85` |
| `--graph-line1` | `#5272f7` | `#02b6d2` | `#4665de` |
| `--graph-line2` | `#02b6d2` | `#00a091` | `#02a4bd` |

Dikkat çeken GL tuhaflıkları (aynen aktarıldı, panelde kullanılmıyor): koyu temada `--background-collapse` ve `--icon-active` açık gri (`#EBEBF0` / `#D2D2D6`) kalmış; koyu `--text-subtitle` (`#D2D2D6`) gövde metninden (`#B9B9BD`) parlak.

## 3. Bileşenler hangi belirteci kullanıyor (ölçülen)

| Bileşen | GL kuralı |
|---|---|
| Sol menü | zemin `--background-menu`, alt öğeler `--background-submenu`, yazı **ve simge** `--text-menu`, üzerine gelince yalnız yazı `--text-menu-hover` (zemin değişmez), etkin `--text-menu-active` |
| Üst çubuk | 50 px, zemin `--background-header`, başlık `--text-header`, simgeler `--icon` |
| Sayfa başlığı | 22 px kalın, `--text-nav` |
| Kart (`gl-card-wrapper`) | köşe 5 px, gölge `2px 6px 16px 6px var(--shadow)`; başlık 60 px `--background-title` + alt çizgi `--divider`, başlık yazısı 18 px `--text-title`; gövde `--background-card`, 20 px iç boşluk; alt şerit 50 px `--background-title` |
| Düğme (`gl-btn`) | oval (20 px köşe), `10px 22px`, yazı kalınlığı 400. `primary`: `--primary` / `--primary-hover` / pasif `--primary-disabled`; `default`: saydam, çerçeve+yazı `--text-weak`; `error/abort`: `--error`; `connect/success`: **`--secondary`** |
| Metin düğmesi / bağlantı | `--text-button` (= primary), hover `--text-button-hover` |
| Simge düğmesi | `--icon`, hover zemini `--icon-active`, 5 px köşe |
| Giriş kutusu | 35 px, zemin `--background-card`, çerçeve `--border`, odakta `--primary`, yer tutucu `--text-hint`, pasif `--background-disabled`/`--text-disabled`, hata `--error` |
| Açma/kapama anahtarı | kapalı `--text-disabled`, açık **`--success`** (bazı formlarda `--secondary`), topuz `#fff` |
| Bölümlü seçici (`gl-toggle`) | kap `--background-content` + `--border`, etkin öğe **`--secondary`** zemin + beyaz yazı |
| Sekmeler | yazı `--text-weak`, etkin yazı ve çizgi **`--secondary`** |
| Açılır liste | hover `--secondary-background`, seçili **`--secondary`** zemin + beyaz |
| Onay kutusu / radyo | **`--secondary`** |
| Tablo | zemin `--background-card`, metin `--text-weak`, başlık metni `--text-subtitle`, çizgiler `--divider` |
| İletişim kutusu | arka perde `--mask` (`rgba(16,18,35,.24)`); başlık ve alt şerit 60 px `--background-title` + `--divider`; gövde `--text-regular` |
| Bilgi kutusu (`gl-tips`) / bildirim | zemin `--{tip}-background`, yazı `--{tip}` (çerçevesiz) |
| Kart başlığı durum noktası | yok `--background-badge`, var `--success`, uyarı `--warning` |
| Kaydırma çubuğu | `rgba(145,149,170,.4)` |
| Cihaz görseli (durum paneli) | `--background-status-panel`, yazı `--text-status-panel`, etkin `--text-status-panel-active` |

## 4. Panelde yapılan düzeltmeler

- GL belirteçleri `style.css`'e birebir eklendi (`--gl-*` palet, `--g-*` anlamsal); panel değişkenleri bunlara bağlandı. Classic ve dark artık elle kopyalanmış değerler değil, firmware belirteçlerinden otomatik geliyor.
- GL paletinde olmayan renkler kaldırıldı: `#F7F8FC`, `#3C3C5A`, `#26264A`, `#E4E4EA`, `#2A2A4A`, ipucu balonu griler (`#E3E3E3`, `#ECEFF1`, `#DDE1E4`, `#4A4A4A`).
- Yanlış temaya ait değerler: classic ipucu metni default'un moru (`#141427`) idi; classic grafik 2. seri sarı (`#C4851C`) idi → GL `--graph-line2`; giriş zemini değişkeni dark'ta default'un mor degradesi, classic'te GL'de olmayan bir doğrusal degradeydi (giriş ekranı şu an düz zeminli; değişken GL değerine çekildi).
- Eksik roller eklendi: `--divider` (tablo/kart/pencere ayraçları), sayfa başlığı `--text-nav`, kart başlığı `--text-title`, grafik ekseni `--text-weak`, menü simgesi `--text-menu`, kaydırma çubuğu, cihaz görseli `--background-status-panel`.
- Koyu tema: vurgu `#4665DE`, düğme hover `#425BC6`, tehlike `#C94471`/`#B33D65`, menü etkin `#00AD9D`, grafik serileri `#4665DE`/`#02A4BD` → GL değerleri (hepsi AA'yı geçiyor).
- Sabit kodlu renkler temaya bağlandı: logo kutusu (her temada `#5272F7` idi), menü yazısı `#FFFFFF`, Portlar sayfasındaki cihaz arka paneli.
- Hata: "Sistemle aynı" seçiliyken işletim sistemi açık/koyu değiştirince grafikler eski renklerde kalıyordu (`ui.theme` yerine `ui.applied` izleniyor).

Kontrast için bilerek korunan sapmalar `style.css`'te `AA:` yorumuyla, GL'deki asıl değerle birlikte yazılıdır
(ör. default ana düğme `#4665DE` — GL `#5272F7` beyaz yazıyla 4.0:1).

## 5. TailAdmin temaları (varsayılan: TailAdmin Açık)

Kaynak: TailAdmin Vue (`vue-tailwind-admin-dashboard`, `src/assets/main.css`) + canlı demo (vue-demo.tailadmin.com, preview.themewagon.com/tailadmin-vuejs).

| Rol | TailAdmin | TailAdmin Koyu |
|---|---|---|
| Sayfa zemini | gray-50 `#F9FAFB` | gray-900 `#101828` |
| Kart | beyaz, 1 px gray-200, 16 px köşe, gölgesiz | white/3 → `#171F2E`, 1 px gray-800 |
| Kenar menü | beyaz, gray-200 sağ çizgi; yazı gray-700, simge gray-500, hover gray-100 | gray-900; yazı gray-300, hover white/5 |
| Etkin menü | brand-50 zemin, brand-500 yazı (AA için brand-600) | brand-500/12, brand-400 |
| Vurgu / ana düğme | brand-500 `#465FFF`, hover brand-600 | aynı |
| Grafik | `#465FFF`, `#9CB9FF`; eksen `#6B7280`, ızgara `#E0E0E0` | aynı seriler; eksen gray-400 (AA) |
| Durum | success/warning/error-50 zemin + 700 tonu yazı | renk/15 karışımı zemin + 400 tonu yazı |
| Yazı tipi | Outfit (yerel, OFL) | Outfit |

Koyu temadaki yarı saydam katmanlar (white/3, brand/12, renk/15) gray-900 üzerine karıştırılıp opak renk olarak yazıldı.
