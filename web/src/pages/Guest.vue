<script setup>
import { t as $t } from '../lib/i18n';
import { ref } from 'vue';
import { Save, ShieldCheck } from 'lucide-vue-next';
import { hx } from '../lib/api';
import { toast, toastErr } from '../lib/store';
import { useLoad, bandLabel } from '../lib/util';
import { ENC } from '../lib/wifi';
import Busy from '../ui/Busy.vue';
import Field from '../ui/Field.vue';
import Toggle from '../ui/Toggle.vue';
import PassInput from '../ui/PassInput.vue';

const f = ref(null), busy = ref(false);
const { data, loading, error, reload } = useLoad(async () => {
  const [g, w] = await Promise.all([hx('guest_get'), hx('wifi_get')]);
  f.value = { enabled: g.enabled, ssid: g.ssid, encryption: g.encryption, key: g.key, isolate: g.isolate,
    radios: g.radios.length ? g.radios : w.radios.map((r) => r.name) };
  return { g, radios: w.radios };
});

async function save() {
  busy.value = true;
  try {
    await hx('guest_set', { enabled: f.value.enabled, ssid: f.value.ssid, encryption: f.value.encryption,
      key: f.value.encryption === 'none' ? '' : f.value.key, radios: f.value.radios, isolate: f.value.isolate });
    toast(f.value.enabled ? $t('Misafir ağı açılıyor…') : $t('Misafir ağı kapatıldı'));
    setTimeout(reload, 4000);
  } catch (e) { toastErr(e); } finally { busy.value = false; }
}
</script>

<template>
  <div class="page-head"><div><h1>{{ $t('Misafir Ağı') }}</h1><p>{{ $t('Misafirler internete çıkar ama ev ağınızdaki cihazları ve router arayüzünü göremez.') }}</p></div></div>
  <Busy :loading="loading" :error="error">
    <form class="form" @submit.prevent="save">
      <Field :label="$t('Misafir ağı')" :help="$t('Ayrı bir alt ağ (ayrı güvenlik duvarı bölgesi) açar. Misafirler internete çıkar, yerel ağınızdaki cihazlara erişemez.')"><Toggle v-model="f.enabled" :label="$t('Misafir ağı')" /></Field>
      <template v-if="f.enabled">
        <Field :label="$t('Ağ adı (SSID)')" help-key="wireless.wifi-iface.ssid"><input class="inp" v-model="f.ssid" maxlength="32" /></Field>
        <Field :label="$t('Güvenlik')" help-key="wireless.wifi-iface.encryption"><select class="inp" v-model="f.encryption"><option v-for="e in ENC" :key="e[0]" :value="e[0]">{{ e[1] }}</option></select></Field>
        <Field :label="$t('Şifre')" help-key="wireless.wifi-iface.key" v-if="f.encryption !== 'none'" :hint="$t('8–63 karakter')"><PassInput v-model="f.key" /></Field>
        <Field :label="$t('Bantlar')">
          <div class="row wrap"><label v-for="r in data.radios" :key="r.name" class="chk"><input type="checkbox" :value="r.name" v-model="f.radios" />{{ bandLabel(r.band) }}</label></div>
        </Field>
        <Field :label="$t('İstemci yalıtımı')" help-key="wireless.wifi-iface.isolate" :hint="$t('Misafirler birbirini de göremez')"><Toggle v-model="f.isolate" :label="$t('Yalıtım')" /></Field>
      </template>
      <div class="note ok" v-if="data.g.exists"><ShieldCheck /><div>{{ $t('Misafir alt ağı:') }} <b>{{ data.g.ipaddr }}/24</b> {{ $t('· ayrı güvenlik duvarı bölgesi (guest → wan)') }}</div></div>
      <div class="actions"><button class="btn btn-primary" :disabled="busy"><span v-if="busy" class="spin" /><Save v-else />{{ $t('Kaydet') }}</button></div>
    </form>
  </Busy>
</template>
