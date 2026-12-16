<script setup>
import { t as $t } from '../lib/i18n';
import { computed, ref } from 'vue';
import { Save, Info } from 'lucide-vue-next';
import { hx } from '../lib/api';
import { afterApply, toastErr, ask } from '../lib/store';
import { useLoad } from '../lib/util';
import Busy from '../ui/Busy.vue';
import Field from '../ui/Field.vue';
import Toggle from '../ui/Toggle.vue';

const f = ref(null), busy = ref(false);
const { data, loading, error } = useLoad(async () => {
  const d = await hx('lan_get');
  f.value = { ipaddr: d.ipaddr, netmask: d.netmask, dhcp: d.dhcp, start: d.start, limit: d.limit, leasetime: d.leasetime };
  return d;
});

const n2ip = (n) => [24, 16, 8, 0].map((s) => (n >>> s) & 255).join('.');
const ip2n = (ip) => ip.split('.').reduce((a, o) => (a * 256 + Number(o)) >>> 0, 0);
const range = computed(() => {
  const v = f.value;
  if (!v || !/^\d+\.\d+\.\d+\.\d+$/.test(v.ipaddr) || !/^\d+\.\d+\.\d+\.\d+$/.test(v.netmask)) return '';
  const net = (ip2n(v.ipaddr) & ip2n(v.netmask)) >>> 0;
  const a = net + Number(v.start), b = a + Number(v.limit) - 1;
  return `${n2ip(a)} – ${n2ip(b)}`;
});

async function save() {
  const v = f.value;
  if (v.ipaddr !== data.value.ipaddr && !(await ask({ title: $t('Router adresi değişecek'),
    text: `Router’ın adresi ${data.value.ipaddr} → ${v.ipaddr} olacak.\nCihazlarınız yeni adres alana kadar bağlantı kısa süre kopabilir. 90 saniye içinde yeni adresten onaylamazsanız eski ayar geri gelir.`,
    okText: $t('Devam et') }))) return;
  busy.value = true;
  try {
    const r = await hx('lan_set', { ...v, start: Number(v.start), limit: Number(v.limit) });
    afterApply(r);
  } catch (e) { toastErr(e); } finally { busy.value = false; }
}
</script>

<template>
  <div class="page-head"><div><h1>{{ $t('Yerel Ağ') }}</h1><p>{{ $t('Router adresi ve DHCP sunucusu.') }}</p></div></div>
  <Busy :loading="loading" :error="error">
    <form class="form" @submit.prevent="save">
      <Field :label="$t('Router IP adresi')" help="Yönlendiricinin yerel ağdaki adresi. Değiştirirseniz panele yeni adresle girmeniz gerekir; 90 sn içinde onaylanmazsa eski adrese dönülür." uci="network.lan.ipaddr"><input class="inp" v-model="f.ipaddr" /></Field>
      <Field :label="$t('Alt ağ maskesi')" help-key="network.interface.netmask" uci="network.lan.netmask">
        <select class="inp" v-model="f.netmask">
          <option>255.255.255.0</option><option>255.255.254.0</option><option>255.255.252.0</option><option>255.255.0.0</option>
          <option v-if="!['255.255.255.0','255.255.254.0','255.255.252.0','255.255.0.0'].includes(f.netmask)">{{ f.netmask }}</option>
        </select>
      </Field>
      <Field :label="$t('DHCP sunucusu')" help-key="dhcp.dhcp.ignore" uci="dhcp.lan.ignore" :hint="$t('Kapalıysa cihazlara otomatik IP verilmez')"><Toggle v-model="f.dhcp" label="DHCP" /></Field>
      <template v-if="f.dhcp">
        <Field :label="$t('Başlangıç')" help-key="dhcp.dhcp.start" uci="dhcp.lan.start"><input class="inp" type="number" v-model="f.start" min="1" max="254" style="max-width:140px" /></Field>
        <Field :label="$t('Adres sayısı')" help-key="dhcp.dhcp.limit" uci="dhcp.lan.limit"><input class="inp" type="number" v-model="f.limit" min="1" style="max-width:140px" /></Field>
        <Field :label="$t('Kira süresi')" help-key="dhcp.dhcp.leasetime" uci="dhcp.lan.leasetime" :hint="$t('ör. 12h, 30m, 1d')"><input class="inp" v-model="f.leasetime" style="max-width:140px" /></Field>
        <div class="note ok"><Info /><div>{{ $t('Dağıtılacak aralık:') }} <b>{{ range || '—' }}</b></div></div>
      </template>
      <div class="actions"><button class="btn btn-primary" :disabled="busy"><span v-if="busy" class="spin" /><Save v-else />{{ $t('Kaydet ve uygula') }}</button></div>
    </form>
  </Busy>
</template>
