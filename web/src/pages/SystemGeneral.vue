<script setup>
import { t as $t } from '../lib/i18n';
import { computed, ref } from 'vue';
import { Save } from 'lucide-vue-next';
import { hx } from '../lib/api';
import { app, toast, toastErr, setName } from '../lib/store';
import { useLoad } from '../lib/util';
import Busy from '../ui/Busy.vue';
import Field from '../ui/Field.vue';
import Toggle from '../ui/Toggle.vue';

// OpenWrt zoneinfo'dan sık kullanılanlar (ad → POSIX TZ)
const ZONES = {
  'UTC': 'UTC', 'Europe/Istanbul': '<+03>-3', 'Europe/London': 'GMT0BST,M3.5.0/1,M10.5.0',
  'Europe/Berlin': 'CET-1CEST,M3.5.0,M10.5.0/3', 'Europe/Amsterdam': 'CET-1CEST,M3.5.0,M10.5.0/3',
  'Europe/Paris': 'CET-1CEST,M3.5.0,M10.5.0/3', 'Europe/Vienna': 'CET-1CEST,M3.5.0,M10.5.0/3',
  'Europe/Athens': 'EET-2EEST,M3.5.0/3,M10.5.0/4', 'Europe/Sofia': 'EET-2EEST,M3.5.0/3,M10.5.0/4',
  'Asia/Nicosia': 'EET-2EEST,M3.5.0/3,M10.5.0/4', 'Europe/Kyiv': 'EET-2EEST,M3.5.0/3,M10.5.0/4',
  'Europe/Moscow': 'MSK-3', 'Asia/Baku': '<+04>-4', 'Asia/Dubai': '<+04>-4', 'Asia/Tbilisi': '<+04>-4',
  'Asia/Tehran': '<+0330>-3:30', 'Asia/Baghdad': '<+03>-3', 'Asia/Riyadh': '<+03>-3', 'Asia/Karachi': 'PKT-5',
  'Asia/Kolkata': 'IST-5:30', 'Asia/Almaty': '<+05>-5', 'Asia/Tashkent': '<+05>-5', 'Asia/Shanghai': 'CST-8',
  'Asia/Tokyo': 'JST-9', 'Australia/Sydney': 'AEST-10AEDT,M10.1.0,M4.1.0/3',
  'America/New_York': 'EST5EDT,M3.2.0,M11.1.0', 'America/Chicago': 'CST6CDT,M3.2.0,M11.1.0',
  'America/Los_Angeles': 'PST8PDT,M3.2.0,M11.1.0',
};

const f = ref(null), busy = ref(false);
const { data, loading, error } = useLoad(async () => {
  const d = await hx('system_get');
  f.value = { hostname: d.hostname, zonename: d.zonename, ntp: d.ntp, servers: d.ntp_servers.join('\n') };
  return d;
});
const zones = computed(() => {
  const z = Object.keys(ZONES);
  return f.value && !z.includes(f.value.zonename) ? [f.value.zonename, ...z] : z;
});
const routerTime = computed(() => data.value ? new Date(data.value.time * 1000).toLocaleString('tr-TR') : '');

async function save() {
  busy.value = true;
  try {
    const tz = ZONES[f.value.zonename] || data.value.timezone;
    await hx('system_set', { hostname: f.value.hostname, zonename: f.value.zonename, timezone: tz, ntp: f.value.ntp,
      ntp_servers: f.value.servers.split(/\s+/).filter(Boolean) });
    setName(f.value.hostname);
    toast($t('Sistem ayarları kaydedildi'));
  } catch (e) { toastErr(e); } finally { busy.value = false; }
}
</script>

<template>
  <div class="page-head"><div><h1>{{ $t('Genel') }}</h1><p>{{ $t('Cihaz adı, saat dilimi ve zaman eşitleme.') }}</p></div></div>
  <Busy :loading="loading" :error="error">
    <form class="form" @submit.prevent="save">
      <Field :label="$t('Cihaz adı')" :hint="$t('Ağda görünen ad (harf, rakam, -)')"><input class="inp" v-model="f.hostname" /></Field>
      <Field :label="$t('Saat dilimi')" :hint="'' + $t('Router saati:') + ' ' + routerTime">
        <select class="inp" v-model="f.zonename"><option v-for="z in zones" :key="z" :value="z">{{ z }}</option></select>
      </Field>
      <Field :label="$t('NTP ile eşitle')"><Toggle v-model="f.ntp" label="NTP" /></Field>
      <Field :label="$t('NTP sunucuları')" v-if="f.ntp" :hint="$t('Her satıra bir sunucu')"><textarea class="inp" rows="3" v-model="f.servers" /></Field>
      <div class="panel" style="max-width:620px">
        <dl class="kv">
          <dt>{{ $t('Yazılım') }}</dt><dd>{{ data.board.release }}</dd>
          <dt>{{ $t('Çekirdek') }}</dt><dd>{{ data.board.kernel }}</dd><dt>Panel</dt><dd>hx21-panel {{ app.caps?.version }}</dd>
        </dl>
      </div>
      <div class="actions"><button class="btn btn-primary" :disabled="busy"><span v-if="busy" class="spin" /><Save v-else />{{ $t('Kaydet') }}</button></div>
    </form>
  </Busy>
</template>
