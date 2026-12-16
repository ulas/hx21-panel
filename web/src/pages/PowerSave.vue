<script setup>
import { t as $t } from '../lib/i18n';
import { ref } from 'vue';
import { Save, Cpu, Lightbulb, CalendarClock, Wifi, Thermometer } from 'lucide-vue-next';
import { hx } from '../lib/api';
import { toast, toastErr } from '../lib/store';
import { useLoad, bandLabel } from '../lib/util';
import Busy from '../ui/Busy.vue';
import Field from '../ui/Field.vue';
import Toggle from '../ui/Toggle.vue';

const GOV = {
  schedutil: $t('Dengeli — yüke göre hızlı tepki (önerilen)'), ondemand: $t('İsteğe bağlı — yük artınca hızlanır'),
  conservative: $t('Tutumlu — frekansı yavaş yükseltir'), powersave: $t('En düşük frekans — en az tüketim, en yavaş'),
  performance: $t('Hep en yüksek frekans — en çok tüketim'), userspace: $t('Elle (önerilmez)'),
};
const DAYS = [['1', $t('Pzt')], ['2', $t('Sal')], ['3', $t('Çar')], ['4', $t('Per')], ['5', $t('Cum')], ['6', $t('Cmt')], ['0', $t('Paz')]];

const f = ref(null), busy = ref(false), txBusy = ref('');
const { data, loading, error, reload } = useLoad(async () => {
  const d = await hx('power_get');
  const days = d.schedule.days === '*' ? DAYS.map((x) => x[0]) : d.schedule.days.split(',');
  f.value = { governor: d.cpufreq?.governor || '', leds_off: d.leds_off, sch: { ...d.schedule, days },
    tx: Object.fromEntries(d.radios.map((r) => [r.name, String(r.txpower || '')])) };
  return d;
});

async function save() {
  busy.value = true;
  const s = f.value.sch;
  try {
    await hx('power_set', { ...(data.value.cpufreq ? { governor: f.value.governor } : {}), leds_off: f.value.leds_off,
      schedule: { enabled: s.enabled, off: s.off, on: s.on, days: s.days.length === 7 ? '*' : s.days.slice().sort().join(',') } });
    toast($t('Enerji ayarları kaydedildi')); reload();
  } catch (e) { toastErr(e); } finally { busy.value = false; }
}
async function setTx(r) {
  txBusy.value = r.name;
  try { await hx('wifi_set', { radio: r.name, txpower: f.value.tx[r.name] }); toast($t('{0} verici gücü kaydedildi', bandLabel(r.band))); }
  catch (e) { toastErr(e); } finally { txBusy.value = ''; }
}
const mhz = (k) => (k ? `${Math.round(k / 1000)} MHz` : '—');
</script>

<template>
  <div class="page-head"><div><h1>{{ $t('Enerji') }}</h1><p>{{ $t('İşlemci frekansı, LED’ler, Wi-Fi zamanlayıcı ve verici gücü. Ayarlar açılışta da uygulanır.') }}</p></div></div>
  <Busy :loading="loading" :error="error">
    <div class="grid g2" style="align-items:start">
      <div class="panel">
        <div class="panel-h"><span class="ico"><Cpu /></span><h2>{{ $t('İşlemci frekansı') }}</h2></div>
        <template v-if="data.cpufreq">
          <Field :label="$t('Davranış (governor)')" help="İşlemci frekansının nasıl ayarlanacağı. schedutil/ondemand yüke göre hızlanır (önerilir); powersave en düşük frekansta tutar; performance hep en yüksekte.">
            <select class="inp" v-model="f.governor"><option v-for="g in data.cpufreq.governors" :key="g" :value="g">{{ GOV[g] || g }}</option></select>
          </Field>
          <p class="small muted" style="margin-top:10px">{{ $t('Şu an') }} {{ mhz(data.cpufreq.cur) }} {{ $t('· aralık') }} {{ mhz(data.cpufreq.min) }}–{{ mhz(data.cpufreq.max) }}</p>
        </template>
        <p v-else class="muted">{{ $t('Bu cihazın çekirdeği frekans ölçeklemeyi (cpufreq) desteklemiyor.') }}</p>
        <div class="panel-h" style="margin-top:18px"><span class="ico"><Lightbulb /></span><h2>{{ $t('LED’ler') }}</h2></div>
        <Field :label="$t('Tüm LED’leri söndür')" :hint="$t('Gece rahatsız etmez, çok az enerji kazandırır')">
          <Toggle v-model="f.leds_off" :disabled="!data.leds.length" :label="$t('LED\'ler')" />
        </Field>
        <p v-if="!data.leds.length" class="small muted">{{ $t('Kontrol edilebilir LED bulunamadı.') }}</p>
      </div>

      <div class="panel">
        <div class="panel-h"><span class="ico"><CalendarClock /></span><h2>{{ $t('Wi-Fi zamanlayıcı') }}</h2></div>
        <div class="form">
          <Field :label="$t('Gece Wi-Fi’yi kapat')" :help="$t('Belirlenen saatlerde kablosuz radyoları kapatır (cron ile). Kablolu bağlantılar etkilenmez.')"><Toggle v-model="f.sch.enabled" :label="$t('Zamanlayıcı')" /></Field>
          <template v-if="f.sch.enabled">
            <Field :label="$t('Kapanış')"><input class="inp" type="time" v-model="f.sch.off" style="max-width:140px" /></Field>
            <Field :label="$t('Açılış')"><input class="inp" type="time" v-model="f.sch.on" style="max-width:140px" /></Field>
            <Field :label="$t('Günler')"><div class="row wrap"><label v-for="d in DAYS" :key="d[0]" class="chk"><input type="checkbox" :value="d[0]" v-model="f.sch.days" />{{ d[1] }}</label></div></Field>
          </template>
        </div>
      </div>

      <div class="panel" v-if="data.radios.length">
        <div class="panel-h"><span class="ico"><Wifi /></span><h2>{{ $t('Verici gücü') }}</h2></div>
        <div class="stack">
          <div v-for="r in data.radios" :key="r.name" class="row">
            <b class="nowrap" style="width:72px">{{ bandLabel(r.band) }}</b>
            <select class="inp" v-model="f.tx[r.name]" style="max-width:200px" :aria-label="bandLabel(r.band) + ' ' + $t('verici gücü') + ''">
              <option value="">{{ $t('Otomatik (en yüksek)') }}</option><option v-for="t in [5,10,13,15,17,18,20,21,22,23]" :key="t" :value="String(t)">{{ t }} dBm</option>
            </select>
            <button class="btn btn-soft btn-sm" :disabled="txBusy === r.name" @click="setTx(r)">{{ $t('Uygula') }}</button>
          </div>
          <p class="small muted">{{ $t('Her 3 dB düşüş verici gücünü yarıya indirir. Küçük evde 15–17 dBm genelde yeterlidir.') }}</p>
        </div>
      </div>

      <div class="panel">
        <div class="panel-h"><span class="ico"><Thermometer /></span><h2>{{ $t('Sıcaklık') }}</h2></div>
        <dl class="kv" v-if="data.temps.length"><template v-for="t in data.temps" :key="t.name"><dt>{{ t.name }}</dt><dd>{{ t.celsius.toFixed(1) }} °C</dd></template></dl>
        <p v-else class="muted">{{ $t('Sıcaklık sensörü bulunamadı.') }}</p>
      </div>
    </div>
    <div class="actions"><button class="btn btn-primary" :disabled="busy" @click="save"><span v-if="busy" class="spin" /><Save v-else />{{ $t('Kaydet') }}</button></div>
  </Busy>
</template>
