<script setup>
import { t as $t } from '../lib/i18n';
import { computed, ref } from 'vue';
import { Plus, Pencil, Trash2 } from 'lucide-vue-next';
import { hx } from '../lib/api';
import { toast, toastErr, ask } from '../lib/store';
import { useLoad } from '../lib/util';
import Busy from '../ui/Busy.vue';
import Modal from '../ui/Modal.vue';
import Field from '../ui/Field.vue';

const { data, loading, error, reload } = useLoad(async () => {
  const [h, c] = await Promise.all([hx('statics'), hx('clients').catch(() => ({ clients: [] }))]);
  return { hosts: h.hosts, clients: c.clients };
});
const edit = ref(null), busy = ref(false);
const candidates = computed(() => (data.value?.clients || []).filter((c) => !c.static && c.ip));
function add() { edit.value = { section: '', name: '', mac: '', ip: '' }; }
function pick(e) {
  const c = candidates.value.find((x) => x.mac === e.target.value);
  if (c) Object.assign(edit.value, { mac: c.mac, ip: c.ip, name: (c.name || '').replace(/[^A-Za-z0-9-]/g, '-').slice(0, 63) });
}
async function save() {
  busy.value = true;
  try {
    const { section, name, mac, ip } = edit.value;
    await hx('static_set', { ...(section ? { section } : {}), name, mac, ip });
    toast($t('Kaydedildi')); edit.value = null; reload();
  } catch (e) { toastErr(e); } finally { busy.value = false; }
}
async function del(h) {
  if (!(await ask({ title: $t('Sabit IP’yi kaldır'), text: $t('{0} için ayrılan {1} kaldırılacak.', h.name || h.mac, h.ip), okText: $t('Kaldır'), danger: true }))) return;
  try { await hx('static_del', { section: h.section }); toast($t('Kaldırıldı')); reload(); } catch (e) { toastErr(e); }
}
</script>

<template>
  <div class="page-head">
    <div><h1>{{ $t('Sabit IP') }}</h1><p>{{ $t('Seçilen cihazlar DHCP’den her zaman aynı adresi alır.') }}</p></div>
    <button class="btn btn-primary right" @click="add"><Plus />{{ $t('Ekle') }}</button>
  </div>
  <Busy :loading="loading" :error="error">
    <div class="tbl-wrap">
      <table class="tbl">
        <thead><tr><th>{{ $t('Ad') }}</th><th>MAC</th><th>IP</th><th></th></tr></thead>
        <tbody>
          <tr v-for="h in data.hosts" :key="h.section">
            <td><b>{{ h.name || '—' }}</b></td><td class="mono small">{{ h.mac }}</td><td>{{ h.ip }}</td>
            <td class="act"><button class="ibtn" :aria-label="$t('Düzenle')" :title="$t('Düzenle')" @click="edit = { ...h }"><Pencil /></button> <button class="ibtn danger" @click="del(h)" :aria-label="$t('Sil')" :title="$t('Sil')"><Trash2 /></button></td>
          </tr>
          <tr v-if="!data.hosts.length"><td colspan="4" class="empty">{{ $t('Kayıt yok. Cihazlar sayfasından da ekleyebilirsiniz.') }}</td></tr>
        </tbody>
      </table>
    </div>
  </Busy>
  <Modal v-if="edit" :title="edit.section ? $t('Sabit IP’yi düzenle') : $t('Sabit IP ekle')" @close="edit = null">
    <form class="form" @submit.prevent="save">
      <Field :label="$t('Bağlı cihazdan seç')" v-if="!edit.section && candidates.length">
        <select class="inp" @change="pick"><option value="">{{ $t('— seçin —') }}</option><option v-for="c in candidates" :key="c.mac" :value="c.mac">{{ c.name || $t('Adsız') }} · {{ c.ip }}</option></select>
      </Field>
      <Field :label="$t('Ad')" :hint="$t('Harf, rakam ve -')"><input class="inp" v-model="edit.name" /></Field>
      <Field label="MAC"><input class="inp mono" v-model="edit.mac" placeholder="aa:bb:cc:dd:ee:ff" /></Field>
      <Field :label="$t('IP adresi')"><input class="inp" v-model="edit.ip" /></Field>
    </form>
    <template #footer><button class="btn btn-ghost" @click="edit = null">{{ $t('Vazgeç') }}</button><button class="btn btn-primary" :disabled="busy" @click="save">{{ $t('Kaydet') }}</button></template>
  </Modal>
</template>
