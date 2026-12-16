<script setup>
// İnternet (WAN): LuCI'deki WAN seçenekleri — bağlantı türü, DHCP/PPPoE gelişmiş seçenekleri,
// VLAN (802.1q) etiketi, MAC adresi değiştirme ve DSL modem / ATM köprüsü ayarları (yalnız DSL'li cihazda).
import { computed, ref } from 'vue';
import { Save, Plus, Trash2, RotateCcw } from 'lucide-vue-next';
import { t as $t } from '../lib/i18n';
import { hx } from '../lib/api';
import { afterApply, toastErr } from '../lib/store';
import { useLoad, duration } from '../lib/util';
import Busy from '../ui/Busy.vue';
import Field from '../ui/Field.vue';
import Toggle from '../ui/Toggle.vue';
import PassInput from '../ui/PassInput.vue';

const f = ref(null), busy = ref(false);
const { data, loading, error, reload } = useLoad(async () => {
  const d = await hx('wan_get');
  f.value = { proto: d.proto, ipaddr: d.ipaddr, netmask: d.netmask, gateway: d.gateway, username: d.username,
    password: d.password, dns: d.dns.join(' '), customDns: !d.peerdns || (d.proto === 'static'), mtu: d.mtu,
    auto: d.auto, defaultroute: d.defaultroute, metric: d.metric,
    hostname: d.hostname, broadcast: d.broadcast, clientid: d.clientid, vendorid: d.vendorid,
    ac: d.ac, ac_mac: d.ac_mac, service: d.service, host_uniq: d.host_uniq, ppp_ipv6: d.ppp_ipv6,
    reqprefix: d.reqprefix, norelease: d.norelease, ka_fail: d.ka_fail, ka_int: d.ka_int, demand: d.demand,
    vpi: d.vpi, vci: d.vci, atmdev: d.atmdev, encaps: d.encaps,
    vid: d.vid, qos: d.qos.join(' '), macaddr: d.macaddr,
    dsl: d.dsl ? { annex: d.dsl.annex, tone: d.dsl.tone, xfer_mode: d.dsl.xfer_mode, line_mode: d.dsl.line_mode,
      ds_snr_offset: String(d.dsl.ds_snr_offset || '0'), firmware: d.dsl.firmware, bridges: d.dsl.bridges.map((b) => ({ ...b })) } : null };
  if (!['dhcp', 'static', 'pppoe', 'pppoa'].includes(d.proto)) f.value.unsupported = d.proto;
  return d;
});

const PRESET = { cf: '1.1.1.1 1.0.0.1', google: '8.8.8.8 8.8.4.4', quad9: '9.9.9.9 149.112.112.112' };
const vdsl = computed(() => data.value?.dsl?.type === 'vdsl');
// LuCI interfaces.js ile aynı annex / ton listesi
const ANNEX = computed(() => { const ALL = $t('ADSL (tüm türler)'); return [
  ...(vdsl.value
    ? [['a', ALL + ' Annex A/L/M + VDSL2 Annex A/B/C'], ['b', ALL + ' Annex B + VDSL2 Annex A/B/C'], ['j', ALL + ' Annex B/J + VDSL2 Annex A/B/C']]
    : [['a', ALL + ' Annex A/L/M'], ['b', ALL + ' Annex B'], ['j', ALL + ' Annex B/J']]),
  ['m', ALL + ' Annex M'], ['at1', 'ANSI T1.413'], ['admt', 'ADSL (G.992.1) Annex A'], ['bdmt', 'ADSL (G.992.1) Annex B'],
  ['alite', $t('Ayırıcısız ADSL') + ' (G.992.2) Annex A'], ['a2', 'ADSL2 (G.992.3) Annex A'], ['b2', 'ADSL2 (G.992.3) Annex B'],
  ['l', 'ADSL2 (G.992.3) Annex L'], ['m2', 'ADSL2 (G.992.3) Annex M'], ['a2p', 'ADSL2+ (G.992.5) Annex A'],
  ['b2p', 'ADSL2+ (G.992.5) Annex B'], ['m2p', 'ADSL2+ (G.992.5) Annex M']]; });
const SNR = Array.from({ length: 41 }, (_, i) => -100 + i * 5);
const ppp = computed(() => f.value && (f.value.proto === 'pppoe' || f.value.proto === 'pppoa'));
const pickMac = (e) => { if (e.target.value) f.value.macaddr = e.target.value; e.target.value = ''; };
const addBridge = () => f.value.dsl.bridges.push({ vpi: '8', vci: '35', encaps: 'llc', payload: 'bridged', atmdev: '0', unit: String(f.value.dsl.bridges.length) });
// dsl metrics data_rate bit/s cinsinden (LuCI: '%1000.3mb/s')
const mbit = (b) => (b ? (b / 1e6).toFixed(b >= 1e8 ? 1 : 2) + ' Mbit/s' : '—');

async function save() {
  busy.value = true;
  const v = f.value;
  const dns = v.customDns || v.proto === 'static' ? v.dns.split(/[\s,]+/).filter(Boolean) : [];
  try {
    const r = await hx('wan_set', { proto: v.proto, ipaddr: v.ipaddr, netmask: v.netmask, gateway: v.gateway,
      username: v.username, password: v.password, dns, peerdns: !(v.customDns && dns.length), mtu: String(v.mtu || ''),
      auto: v.auto, defaultroute: v.defaultroute, metric: String(v.metric || ''),
      hostname: v.hostname, broadcast: v.broadcast, clientid: v.clientid.trim(), vendorid: v.vendorid,
      ac: v.ac, ac_mac: v.ac_mac.trim(), service: v.service, host_uniq: v.host_uniq.trim(), ppp_ipv6: v.ppp_ipv6,
      reqprefix: v.reqprefix.trim(), norelease: v.norelease, ka_fail: String(v.ka_fail || ''), ka_int: String(v.ka_int || ''), demand: String(v.demand || ''),
      vpi: String(v.vpi ?? ''), vci: String(v.vci ?? ''), atmdev: String(v.atmdev ?? ''), encaps: v.encaps,
      vid: String(v.vid || ''), qos: v.qos.split(/[\s,]+/).filter(Boolean), macaddr: v.macaddr.trim(),
      dsl: v.dsl ? { ...v.dsl, bridges: v.dsl.bridges.map((b) => ({ vpi: String(b.vpi), vci: String(b.vci), encaps: b.encaps, payload: b.payload, atmdev: String(b.atmdev ?? ''), unit: String(b.unit ?? '') })) } : {} });
    afterApply(r);
    setTimeout(reload, 4000);
  } catch (e) { toastErr(e); } finally { busy.value = false; }
}
</script>

<template>
  <div class="page-head"><div><h1>{{ $t('İnternet') }}</h1><p>{{ $t('WAN bağlantı türü ve DNS. Kaydettikten sonra onaylamazsanız eski ayar geri gelir.') }}</p></div></div>
  <Busy :loading="loading" :error="error">
    <div class="grid g2" style="align-items:start">
      <form class="form" @submit.prevent="save">
        <div v-if="f.unsupported" class="note">{{ $t('Mevcut bağlantı türü') }} <b>{{ f.unsupported }}</b>; bu panel yalnız DHCP, statik, PPPoE ve PPPoA’yı düzenler. Kaydederseniz tür değişir.</div>
          <Field :label="$t('Bağlantı türü')" help-key="network.interface.proto" uci="network.wan.proto">
            <div class="seg">
              <button type="button" :class="{ on: f.proto === 'dhcp' }" @click="f.proto = 'dhcp'">{{ $t('Otomatik (DHCP)') }}</button>
              <button type="button" :class="{ on: f.proto === 'pppoe' }" @click="f.proto = 'pppoe'">PPPoE</button>
              <button type="button" :class="{ on: f.proto === 'pppoa' }" @click="f.proto = 'pppoa'">PPPoA</button>
              <button type="button" :class="{ on: f.proto === 'static' }" @click="f.proto = 'static'">{{ $t('Statik IP') }}</button>
            </div>
          </Field>
          <div v-if="f.proto === 'pppoa' && !data.pppoa" class="note">{{ $t('PPPoA için ppp-mod-pppoa paketi gerekli. Sistem → Paketler sayfasından kurun; kurulmadan kaydedilemez.') }}</div>
          <!-- Hesap: PPPoE / PPPoA -->
          <template v-if="ppp">
          <h3 class="fsec">{{ f.proto === 'pppoe' ? $t('PPPoE hesabı') : $t('PPPoA hesabı') }}</h3>
            <Field :label="$t('Kullanıcı adı')" help-key="network.interface.username" uci="network.wan.username" :hint="$t('Servis sağlayıcınızın verdiği (ör. kullanici@ttnet)')"><input class="inp" v-model="f.username" autocomplete="off" /></Field>
            <Field :label="$t('Şifre')" help-key="network.interface.password" uci="network.wan.password"><PassInput v-model="f.password" /></Field>
            <Field label="MTU" help-key="network.interface.mtu" uci="network.wan.mtu" :hint="$t('Boş = otomatik. PPPoE için genelde 1492')"><input class="inp" v-model="f.mtu" :placeholder="$t('otomatik')" inputmode="numeric" style="max-width:140px" /></Field>
          </template>
          <template v-if="f.proto === 'pppoa'">
            <Field label="VPI" uci="network.wan.vpi" :help="$t('ATM sanal yol numarası. Türkiye’de ADSL hatlarında genellikle 8.')"><input class="inp" v-model="f.vpi" inputmode="numeric" placeholder="8" style="max-width:140px" /></Field>
            <Field label="VCI" uci="network.wan.vci" :help="$t('ATM sanal kanal numarası. Türkiye’de ADSL hatlarında genellikle 35.')"><input class="inp" v-model="f.vci" inputmode="numeric" placeholder="35" style="max-width:140px" /></Field>
            <Field :label="$t('PPPoA kapsülleme')" uci="network.wan.encaps" :help="$t('Servis sağlayıcınızın kullandığı ATM kapsülleme türü.')">
              <select class="inp" v-model="f.encaps" style="max-width:220px"><option value="vc">VC-Mux</option><option value="llc">LLC</option></select>
            </Field>
            <Field :label="$t('ATM cihaz numarası')" uci="network.wan.atmdev" :hint="$t('Genellikle 0')"><input class="inp" v-model="f.atmdev" inputmode="numeric" placeholder="0" style="max-width:140px" /></Field>
          </template>
          <template v-if="f.proto === 'static'">
            <Field :label="$t('IP adresi')" help-key="network.interface.ipaddr" uci="network.wan.ipaddr"><input class="inp" v-model="f.ipaddr" /></Field>
            <Field :label="$t('Alt ağ maskesi')" help-key="network.interface.netmask" uci="network.wan.netmask"><input class="inp" v-model="f.netmask" /></Field>
            <Field :label="$t('Ağ geçidi')" help-key="network.interface.gateway" uci="network.wan.gateway"><input class="inp" v-model="f.gateway" /></Field>
          </template>
          <!-- Fiber / VDSL2: VLAN ve MAC (PPPoA ATM üzerinden çalıştığı için yok) -->
          <template v-if="f.proto !== 'pppoa'">
          <h3 class="fsec">{{ f.proto === 'pppoe' ? $t('Fiber / VDSL2: VLAN ve MAC') : $t('VLAN ve MAC') }}</h3>
            <div v-if="f.proto === 'pppoe' && !f.dsl" class="note small">{{ $t('Bu cihazda dahili DSL modem yok. VDSL2 hattında DSL modemi köprü (bridge) kipine alın; PPPoE bağlantısı bu sayfadan kurulur. Fiber ve VDSL2 hatlarında VLAN kimliğini servis sağlayıcınız bildirir.') }}</div>
            <Field :label="$t('WAN portu')" :help="$t('WAN arabiriminin bağlı olduğu fiziksel cihaz. VLAN bu cihazın üzerine eklenir.')"><input class="inp mono" :value="data.base || '—'" readonly style="max-width:220px" /></Field>
            <Field :label="$t('VLAN kimliği')" uci="network.@device.vid" :help="$t('Fiber ve VDSL bağlantılarda bazı servis sağlayıcılar internet trafiğini belirli bir VLAN etiketiyle ister. Sağlayıcınız bir VLAN kimliği verdiyse girin; vermediyse boş bırakın.')"
              :hint="f.vid ? $t('WAN cihazı: {0}', data.base + '.' + f.vid) : $t('Boş = etiketsiz (VLAN yok)')">
              <input class="inp" v-model="f.vid" inputmode="numeric" placeholder="1–4094" style="max-width:140px" />
            </Field>
            <Field v-if="f.vid" :label="$t('Çıkış QoS eşlemesi')" uci="network.@device.egress_qos_mapping" :help="$t('Giden paketlerde Linux iç önceliğinin VLAN başlığındaki önceliğe (PCP) eşlenmesi. Sağlayıcınız VLAN önceliği istiyorsa kullanın.')" :hint="$t('öncelik:PCP, boşlukla ayırın (ör. 0:1)')">
              <input class="inp mono" v-model="f.qos" placeholder="0:1" style="max-width:220px" />
            </Field>
            <Field :label="$t('MAC adresi')" uci="network.@device.macaddr" :help="$t('WAN portunun MAC adresini değiştirir (MAC klonlama). Servis sağlayıcınız bağlantıyı eski modeminizin ya da bilgisayarınızın MAC adresine bağladıysa o adresi girin.')"
              :hint="$t('Boş = donanım adresi ({0})', data.hwmac || '—')">
              <div class="row" style="gap:8px;flex-wrap:wrap">
                <input class="inp mono" v-model="f.macaddr" placeholder="aa:bb:cc:dd:ee:ff" style="max-width:220px" />
                <button v-if="f.macaddr" type="button" class="btn btn-ghost btn-sm" @click="f.macaddr = ''"><RotateCcw />{{ $t('Varsayılana dön') }}</button>
              </div>
            </Field>
            <Field v-if="data.clients.length" :label="$t('Bir cihazdan kopyala')" :help="$t('Ağa bağlı bir cihazın MAC adresini WAN için kullanır.')">
              <select class="inp" @change="pickMac" style="max-width:320px"><option value="">{{ $t('— seçin —') }}</option><option v-for="c in data.clients" :key="c.mac" :value="c.mac">{{ c.name || $t('Adsız cihaz') }} · {{ c.mac }}</option></select>
            </Field>
            </template>
          <!-- Dahili DSL modem (VDSL2 / ADSL) -->
          <template v-if="f.dsl">
          <h3 class="fsec">{{ vdsl ? $t('VDSL2 / ADSL hattı (dahili modem)') : $t('ADSL hattı (dahili modem)') }}</h3>
            <Field label="Annex" uci="network.dsl.annex"><select class="inp" v-model="f.dsl.annex"><option value="">{{ $t('— seçin —') }}</option><option v-for="a in ANNEX" :key="a[0]" :value="a[0]">{{ a[1] }}</option></select></Field>
            <Field v-if="vdsl" :label="$t('Ton')" uci="network.dsl.tone">
              <select class="inp" v-model="f.dsl.tone" style="max-width:320px"><option value="">{{ $t('otomatik') }}</option><option value="a">A43C + J43 + A43</option><option value="av">A43C + J43 + A43 + V43</option><option value="b">B43 + B43C</option><option value="bv">B43 + B43C + V43</option></select>
            </Field>
            <Field :label="$t('Kodlama kipi')" uci="network.dsl.xfer_mode" :help="$t('ADSL genelde ATM, VDSL genelde PTM kullanır.')">
              <select class="inp" v-model="f.dsl.xfer_mode" style="max-width:320px"><option value="">{{ $t('otomatik') }}</option><option value="atm">ATM (Asynchronous Transfer Mode)</option><option value="ptm">PTM/EFM (Packet Transfer Mode)</option></select>
            </Field>
            <Field v-if="vdsl" :label="$t('DSL hat kipi')" uci="network.dsl.line_mode">
              <select class="inp" v-model="f.dsl.line_mode" style="max-width:220px"><option value="">{{ $t('otomatik') }}</option><option value="adsl">ADSL</option><option value="vdsl">VDSL</option></select>
            </Field>
            <Field :label="$t('Alış SNR ofseti')" uci="network.dsl.ds_snr_offset" :help="$t('Pozitif değer hattı daha kararlı ama daha yavaş, negatif değer daha hızlı ama daha kararsız yapar.')">
              <select class="inp" v-model="f.dsl.ds_snr_offset" style="max-width:160px"><option v-for="v in SNR" :key="v" :value="String(v)">{{ (v / 10).toFixed(1) }} dB</option></select>
            </Field>
            <Field :label="$t('Firmware dosyası')" uci="network.dsl.firmware" :hint="$t('Boş = varsayılan modem firmware’i')"><input class="inp mono" v-model="f.dsl.firmware" placeholder="/lib/firmware/…" /></Field>
            <Field :label="$t('ATM köprüleri')" uci="network.@atm-bridge" :help="$t('ADSL (ATM) hatlarında kapsüllenmiş Ethernet’i nas0 gibi sanal arabirimlere çevirir; PPPoE ya da DHCP bunun üzerinden çalışır. VPI/VCI ve kapsülleme değerlerini servis sağlayıcınızdan öğrenin.')">
              <div v-for="(b, i) in f.dsl.bridges" :key="i" class="atm-row">
                <label>VPI<input class="inp" v-model="b.vpi" inputmode="numeric" /></label>
                <label>VCI<input class="inp" v-model="b.vci" inputmode="numeric" /></label>
                <label>{{ $t('Kapsülleme') }}<select class="inp" v-model="b.encaps"><option value="llc">LLC</option><option value="vc">VC-Mux</option></select></label>
                <label>{{ $t('Yönlendirme kipi') }}<select class="inp" v-model="b.payload"><option value="bridged">{{ $t('köprülü') }}</option><option value="routed">{{ $t('yönlendirmeli') }}</option></select></label>
                <label>{{ $t('ATM cihazı') }}<input class="inp" v-model="b.atmdev" inputmode="numeric" /></label>
                <label>{{ $t('Köprü no') }}<input class="inp" v-model="b.unit" inputmode="numeric" /></label>
                <button type="button" class="ibtn" @click="f.dsl.bridges.splice(i, 1)" :aria-label="$t('Sil') + ': ' + b.vpi + '/' + b.vci"><Trash2 /></button>
              </div>
              <button type="button" class="btn btn-ghost btn-sm atm-add" @click="addBridge"><Plus />{{ $t('ATM köprüsü ekle') }}</button>
            </Field>
            </template>
          <!-- PPP gelişmiş -->
          <template v-if="ppp">
          <h3 class="fsec">{{ f.proto === 'pppoe' ? $t('PPPoE gelişmiş') : $t('PPPoA gelişmiş') }}</h3>
            <template v-if="f.proto === 'pppoe'">
              <Field :label="$t('Erişim yoğunlaştırıcı (AC)')" uci="network.wan.ac" :hint="$t('Boş = otomatik bul')"><input class="inp" v-model="f.ac" :placeholder="$t('otomatik')" /></Field>
              <Field :label="$t('AC MAC adresi')" uci="network.wan.ac_mac" :hint="$t('Boş = otomatik bul')"><input class="inp mono" v-model="f.ac_mac" :placeholder="$t('otomatik')" style="max-width:220px" /></Field>
              <Field :label="$t('Servis adı')" uci="network.wan.service" :hint="$t('Boş = otomatik bul')"><input class="inp" v-model="f.service" :placeholder="$t('otomatik')" /></Field>
              <Field :label="$t('Host-Uniq etiketi')" uci="network.wan.host_uniq" :hint="$t('Onaltılık (hex) bayt; sağlayıcınız istemiyorsa boş bırakın')"><input class="inp mono" v-model="f.host_uniq" :placeholder="$t('otomatik')" style="max-width:220px" /></Field>
            </template>
            <Field :label="$t('IPv6 adresi al')" uci="network.wan.ppp_ipv6" :help="$t('PPP bağlantısında IPv6 anlaşmasını açar.')">
              <select class="inp" v-model="f.ppp_ipv6" style="max-width:220px"><option value="auto">{{ $t('Otomatik') }}</option><option value="0">{{ $t('Kapalı') }}</option><option value="1">{{ $t('Elle') }}</option></select>
            </Field>
            <template v-if="f.ppp_ipv6 === 'auto'">
              <Field :label="$t('IPv6 önek isteği')" uci="network.wan.reqprefix" :hint="$t('auto, no ya da önek uzunluğu (ör. 56)')"><input class="inp" v-model="f.reqprefix" placeholder="auto" style="max-width:220px" /></Field>
              <Field :label="$t('Yeniden başlarken Release gönderme')" uci="network.wan.norelease" :help="$t('Yeniden başlatmadan sonra IPv6 önekinin değişme olasılığını azaltır.')"><Toggle v-model="f.norelease" :label="$t('Yeniden başlarken Release gönderme')" /></Field>
            </template>
            <Field :label="$t('LCP yankı hata eşiği')" uci="network.wan.keepalive" :help="$t('Bu kadar LCP yankısı yanıtsız kalınca karşı taraf kopmuş sayılır; 0 = hataları yok say.')" :hint="$t('Boş = 5')"><input class="inp" v-model="f.ka_fail" inputmode="numeric" placeholder="5" style="max-width:140px" /></Field>
            <Field :label="$t('LCP yankı aralığı (sn)')" uci="network.wan.keepalive" :help="$t('LCP yankı isteklerinin gönderilme aralığı; yalnız hata eşiğiyle birlikte geçerli.')" :hint="$t('Boş = 1')"><input class="inp" v-model="f.ka_int" inputmode="numeric" placeholder="1" style="max-width:140px" /></Field>
            <Field :label="$t('Boşta kalma süresi (sn)')" uci="network.wan.demand" :help="$t('Bu kadar süre trafik olmazsa bağlantı kapatılır; 0 = bağlantıyı sürekli açık tut.')"><input class="inp" v-model="f.demand" inputmode="numeric" placeholder="0" style="max-width:140px" /></Field>
          </template>
          <template v-if="f.proto === 'dhcp'">
          <h3 class="fsec">{{ $t('DHCP gelişmiş') }}</h3>
            <Field :label="$t('DHCP isteğinde gönderilecek ad')" uci="network.wan.hostname" :hint="$t('Boş = cihazın adı; * = ad gönderme')"><input class="inp" v-model="f.hostname" :placeholder="$t('cihazın adı')" style="max-width:260px" /></Field>
            <Field :label="$t('Yayın bayrağını kullan')" uci="network.wan.broadcast" :help="$t('Bazı servis sağlayıcılar için gerekir (ör. DOCSIS 3 kablo).')"><Toggle v-model="f.broadcast" :label="$t('Yayın bayrağını kullan')" /></Field>
            <Field :label="$t('İstemci kimliği (client ID)')" uci="network.wan.clientid" :hint="$t('Onaltılık (hex); boş = otomatik')"><input class="inp mono" v-model="f.clientid" style="max-width:260px" /></Field>
            <Field :label="$t('Üretici sınıfı (vendor ID)')" uci="network.wan.vendorid" :hint="$t('Sağlayıcınız istemiyorsa boş bırakın')"><input class="inp" v-model="f.vendorid" style="max-width:260px" /></Field>
          </template>
          <h3 class="fsec">{{ ppp ? $t('DNS ve yönlendirme') : $t('DNS, MTU ve yönlendirme') }}</h3>
          <Field :label="$t('Özel DNS')" help-key="network.interface.peerdns" uci="network.wan.peerdns" v-if="f.proto !== 'static'"><Toggle v-model="f.customDns" :label="$t('Özel DNS')" /></Field>
          <Field :label="$t('DNS sunucuları')" help-key="network.interface.dns" uci="network.wan.dns" v-if="f.customDns || f.proto === 'static'" :hint="$t('Boşluk ya da virgülle ayırın')">
            <input class="inp" v-model="f.dns" placeholder="1.1.1.1 8.8.8.8" />
            <div class="row wrap" style="margin-top:8px">
              <button type="button" class="btn btn-ghost btn-sm" @click="f.dns = PRESET.cf">Cloudflare</button>
              <button type="button" class="btn btn-ghost btn-sm" @click="f.dns = PRESET.google">Google</button>
              <button type="button" class="btn btn-ghost btn-sm" @click="f.dns = PRESET.quad9">Quad9</button>
            </div>
          </Field>
          <Field v-if="!ppp" label="MTU" help-key="network.interface.mtu" uci="network.wan.mtu" :hint="$t('Boş = otomatik. PPPoE için genelde 1492')"><input class="inp" v-model="f.mtu" :placeholder="$t('otomatik')" inputmode="numeric" style="max-width:140px" /></Field>
          <Field :label="$t('Açılışta başlat')" uci="network.wan.auto"><Toggle v-model="f.auto" :label="$t('Açılışta başlat')" /></Field>
          <Field :label="$t('Varsayılan ağ geçidini kullan')" uci="network.wan.defaultroute" :help="$t('Kapalıysa bu bağlantı için varsayılan rota eklenmez.')"><Toggle v-model="f.defaultroute" :label="$t('Varsayılan ağ geçidini kullan')" /></Field>
          <Field :label="$t('Ağ geçidi metriği')" uci="network.wan.metric" :hint="$t('Birden çok WAN varsa küçük olan önceliklidir')"><input class="inp" v-model="f.metric" inputmode="numeric" placeholder="0" style="max-width:140px" /></Field>
        <div class="actions"><button class="btn btn-primary" :disabled="busy"><span v-if="busy" class="spin" /><Save v-else />{{ $t('Kaydet ve uygula') }}</button></div>
      </form>
      <div style="display:flex;flex-direction:column;gap:16px;min-width:0">
        <div class="panel">
          <div class="panel-h"><span class="dot" :class="data.status?.up ? 'ok' : 'off'" /><h2>{{ $t('Durum') }}</h2></div>
          <dl class="kv">
            <dt>{{ $t('Bağlantı') }}</dt><dd>{{ data.status?.up ? $t('Bağlı') : $t('Bağlı değil') }}</dd>
            <dt>{{ $t('Arabirim') }}</dt><dd>{{ data.status?.device || data.device || '—' }}</dd>
            <dt>IPv4</dt><dd>{{ data.status?.ipv4 || '—' }}</dd>
            <dt>{{ $t('Ağ geçidi') }}</dt><dd>{{ data.status?.gateway || '—' }}</dd>
            <dt>DNS</dt><dd>{{ data.status?.dns?.join(', ') || '—' }}</dd>
            <dt>IPv6</dt><dd>{{ data.status6?.ipv6 || '—' }}</dd>
            <dt>VLAN</dt><dd>{{ data.vid || '—' }}</dd>
            <dt>{{ $t('MAC adresi') }}</dt><dd><span class="mono">{{ data.macaddr || data.hwmac || '—' }}</span><span v-if="data.macaddr" class="muted small"> · {{ $t('değiştirildi') }}</span></dd>
            <dt>{{ $t('Süre') }}</dt><dd>{{ data.status?.up ? duration(data.status.uptime) : '—' }}</dd>
          </dl>
        </div>
        <!-- LuCI genel bakıştaki DSL kutusuyla aynı alanlar (dsl metrics) -->
        <div class="panel" v-if="data.dsl">
          <div class="panel-h"><span class="dot" :class="data.dsl.status?.up ? 'ok' : 'off'" /><h2>DSL</h2></div>
          <dl class="kv" v-if="data.dsl.status">
            <dt>{{ $t('Hat durumu') }}</dt><dd>{{ data.dsl.status.state || '—' }}</dd>
            <dt>{{ $t('Hat kipi') }}</dt><dd>{{ data.dsl.status.mode || '—' }}</dd>
            <dt>{{ $t('Hız (alış / gönderme)') }}</dt><dd>{{ mbit(data.dsl.status.downstream?.data_rate) }} / {{ mbit(data.dsl.status.upstream?.data_rate) }}</dd>
            <dt>{{ $t('SNR payı (alış / gönderme)') }}</dt><dd>{{ data.dsl.status.downstream?.snr ?? '—' }} / {{ data.dsl.status.upstream?.snr ?? '—' }} dB</dd>
            <dt>{{ $t('Süre') }}</dt><dd>{{ data.dsl.status.uptime ? duration(data.dsl.status.uptime) : '—' }}</dd>
          </dl>
          <p v-else class="small muted" style="margin:0">{{ $t('Modem durumu okunamadı.') }}</p>
        </div>
      </div>
    </div>
  </Busy>
</template>

<style>
/* ATM köprüsü: her köprü bir satır, dar ekranda alt alta kayar */
.atm-row { display: flex; flex-wrap: wrap; align-items: flex-end; gap: 8px 10px; padding: 10px 0; border-bottom: 1px solid var(--divider); }
.atm-row label { display: flex; flex-direction: column; gap: 4px; font-size: 12px; color: var(--muted-fg); }
.atm-row label .inp { width: 84px; }
.atm-row label select.inp { width: auto; }
.atm-row .ibtn { margin-bottom: 4px; }
.atm-add { margin-top: 8px; max-width: 100%; white-space: normal; height: auto; min-height: 32px; text-align: left; }
</style>
