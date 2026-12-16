<script setup>
// UPnP / NAT-PMP (miniupnpd): aç/kapat, ayarlar, cihazların açtığı port eşlemeleri ve izin kuralları.
import { t as $t } from '../lib/i18n';
import { ref, watch } from 'vue';
import { hx } from '../lib/api';
import { getCfg, byType, toForm, fromForm, saveSection } from '../lib/cfg';
import { toastErr } from '../lib/store';
import { useLoad, usePoll, duration } from '../lib/util';
import { BOOLDEF, o } from '../lib/opts';
import Busy from '../ui/Busy.vue';
import Tabs from '../ui/Tabs.vue';
import SchemaForm from '../ui/SchemaForm.vue';
import CrudList from '../ui/CrudList.vue';

const tab = ref('maps');
const { data, loading, error, reload } = useLoad(async () => (await getCfg('upnpd')).sections);
const st = ref(null);
usePoll(async () => { st.value = await hx('upnp_status'); }, 5000);

const fields = [
  BOOLDEF('enabled', $t('UPnP hizmeti açık')),
  BOOLDEF('enable_upnp', $t('UPnP IGD protokolü'), true),
  BOOLDEF('enable_natpmp', $t('NAT-PMP / PCP protokolü'), true),
  BOOLDEF('secure_mode', $t('Güvenli mod'), true, { hint: $t('Cihazlar yalnız kendi IP adreslerine port açabilir') }),
  BOOLDEF('igdv1', $t('IGDv1 uyumluluğu'), false, { hint: $t('Eski oyun konsolları ve uygulamalar için') }),
  { key: 'download', label: $t('Bildirilen indirme hızı (kbit/sn)'), type: 'number', min: 0 },
  { key: 'upload', label: $t('Bildirilen yükleme hızı (kbit/sn)'), type: 'number', min: 0 },
  { key: 'internal_iface', label: $t('İç ağ arayüzü'), placeholder: 'lan' },
  { key: 'port', label: $t('Hizmet portu'), type: 'number', min: 0, max: 65535, placeholder: '5000' },
  BOOLDEF('log_output', $t('Ayrıntılı günlük')),
];
const model = ref(null), sec = ref('config'), saving = ref(false);
watch(data, (d) => { const s = byType(d, 'upnpd')[0]; sec.value = s?.['.name'] || 'config'; model.value = toForm(fields, s || {}); });
async function save() {
  saving.value = true;
  try { await saveSection('upnpd', { section: sec.value, type: 'upnpd', values: fromForm(fields, model.value) }); reload(); }
  catch (e) { toastErr(e); } finally { saving.value = false; }
}
const ruleFields = [
  { key: 'action', label: $t('İşlem'), type: 'select', options: o(['allow', $t('İzin ver')], ['deny', $t('Engelle')]) },
  { key: 'ext_ports', label: $t('Dış portlar'), placeholder: '1024-65535' },
  { key: 'int_addr', label: $t('İç IP / ağ'), placeholder: '192.168.1.0/24' },
  { key: 'int_ports', label: $t('İç portlar'), placeholder: '1024-65535' },
  { key: 'comment', label: $t('Açıklama') },
];
const left = (t) => (!t ? $t('süresiz') : duration(Math.max(0, t - (st.value?.now || 0))));
</script>

<template>
  <div class="page-head"><div><h1>UPnP</h1><p>{{ $t('Oyun konsolu ve uygulamaların gerektiğinde kendi portlarını otomatik açması.') }}</p></div>
    <span v-if="st" class="badge right" :class="st.running ? 'ok' : ''">{{ st.running ? $t('Çalışıyor') : $t('Durdu') }}</span></div>
  <Tabs v-model="tab" :tabs="[['maps', $t('Açık port eşlemeleri')], ['settings', $t('Ayarlar')], ['rules', $t('İzin kuralları')]]" />
  <Busy :loading="loading && !data" :error="error">
    <template v-if="data">
      <div v-if="tab === 'maps'" class="card">
        <div class="tbl-wrap">
          <table class="tbl">
            <thead><tr><th>{{ $t('Açıklama') }}</th><th>{{ $t('Protokol') }}</th><th>{{ $t('Dış port') }}</th><th>{{ $t('Cihaz') }}</th><th>{{ $t('İç port') }}</th><th>{{ $t('Kalan süre') }}</th></tr></thead>
            <tbody>
              <tr v-for="r in st?.rules || []" :key="r.proto + r.ext_port"><td><b>{{ r.desc || '—' }}</b></td><td>{{ r.proto }}</td><td class="mono">{{ r.ext_port }}</td>
                <td class="mono">{{ r.int_addr }}</td><td class="mono">{{ r.int_port }}</td><td>{{ left(r.expires) }}</td></tr>
              <tr v-if="!(st?.rules || []).length"><td colspan="6" class="empty">{{ $t('Şu an açılmış port yok') }}</td></tr>
            </tbody>
          </table>
        </div>
      </div>
      <div v-if="tab === 'settings' && model" class="panel"><div class="panel-h"><h2>{{ $t('Ayarlar') }}</h2></div>
        <SchemaForm :fields="fields" :model="model" :uci="['upnpd', 'upnpd', sec]" />
        <div class="row" style="margin-top:16px"><button class="btn btn-primary right" :disabled="saving" @click="save"><span v-if="saving" class="spin" />{{ $t('Kaydet ve uygula') }}</button></div>
      </div>
      <CrudList v-if="tab === 'rules'" config="upnpd" type="perm_rule" :noun="$t('kural')" :title="$t('İzin kuralları (sırayla uygulanır)')" :sections="data" :fields="ruleFields" movable
        :defaults="{ action: 'allow', ext_ports: '1024-65535', int_addr: '0.0.0.0/0', int_ports: '1024-65535' }"
        :columns="[{ label: $t('Açıklama'), value: (s) => s.comment }, { label: $t('İşlem'), value: (s) => (s.action === 'deny' ? $t('Engelle') : $t('İzin ver')) },
                   { label: $t('Dış portlar'), value: (s) => s.ext_ports, mono: true }, { label: $t('İç IP / ağ'), value: (s) => s.int_addr, mono: true }, { label: $t('İç portlar'), value: (s) => s.int_ports, mono: true }]"
        @changed="reload" />
    </template>
  </Busy>
</template>
