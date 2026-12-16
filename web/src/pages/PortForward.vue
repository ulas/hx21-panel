<script setup>
import { t as $t } from '../lib/i18n';
import { ref } from 'vue';
import { Plus, Pencil, Trash2 } from 'lucide-vue-next';
import { hx } from '../lib/api';
import { toast, toastErr, ask } from '../lib/store';
import { useLoad } from '../lib/util';
import Busy from '../ui/Busy.vue';
import Modal from '../ui/Modal.vue';
import Field from '../ui/Field.vue';
import Toggle from '../ui/Toggle.vue';

const { data, loading, error, reload } = useLoad(async () => {
  const [r, c] = await Promise.all([hx('portfw_list'), hx('clients').catch(() => ({ clients: [] }))]);
  return { rules: r.rules, clients: c.clients.filter((x) => x.ip) };
});
const edit = ref(null), busy = ref(false);
function add() { edit.value = { section: '', name: '', proto: 'tcp', src_dport: '', dest_ip: '', dest_port: '', enabled: true }; }
function change(r) { edit.value = { ...r }; }
async function save() {
  busy.value = true;
  try {
    const { section, name, proto, src_dport, dest_ip, dest_port, enabled } = edit.value;
    await hx('portfw_set', { ...(section ? { section } : {}), name, proto, src_dport: String(src_dport), dest_ip, dest_port: String(dest_port || ''), enabled });
    toast($t('Kural kaydedildi')); edit.value = null; reload();
  } catch (e) { toastErr(e); } finally { busy.value = false; }
}
async function toggle(r) {
  try { await hx('portfw_set', { ...r, enabled: !r.enabled }); r.enabled = !r.enabled; toast(r.enabled ? $t('Kural açıldı') : $t('Kural kapatıldı')); } catch (e) { toastErr(e); }
}
async function del(r) {
  if (!(await ask({ title: $t('Kuralı sil'), text: $t('"{0}" kuralı silinecek.', r.name), okText: $t('Sil'), danger: true }))) return;
  try { await hx('portfw_del', { section: r.section }); toast($t('Kural silindi')); reload(); } catch (e) { toastErr(e); }
}
const protoLabel = (p) => ({ tcp: 'TCP', udp: 'UDP', 'tcp udp': 'TCP+UDP' }[p] || p);
</script>

<template>
  <div class="page-head">
    <div><h1>{{ $t('Port Yönlendirme') }}</h1><p>{{ $t('İnternetten gelen bağlantıları yerel ağdaki bir cihaza yönlendirir.') }}</p></div>
    <button class="btn btn-primary right" @click="add"><Plus />{{ $t('Kural ekle') }}</button>
  </div>
  <Busy :loading="loading" :error="error">
    <div class="tbl-wrap">
      <table class="tbl">
        <thead><tr><th>{{ $t('Ad') }}</th><th>{{ $t('Protokol') }}</th><th>{{ $t('Dış port') }}</th><th>{{ $t('Hedef') }}</th><th>{{ $t('Açık') }}</th><th></th></tr></thead>
        <tbody>
          <tr v-for="r in data.rules" :key="r.section">
            <td><b>{{ r.name || '—' }}</b></td><td>{{ protoLabel(r.proto) }}</td><td>{{ r.src_dport }}</td>
            <td>{{ r.dest_ip }}<span class="muted">:{{ r.dest_port }}</span></td>
            <td><Toggle :model-value="r.enabled" @update:model-value="toggle(r)" :label="$t('Açık')" /></td>
            <td class="act"><button class="ibtn" :aria-label="$t('Düzenle')" :title="$t('Düzenle')" @click="change(r)"><Pencil /></button> <button class="ibtn danger" @click="del(r)" :aria-label="$t('Sil')" :title="$t('Sil')"><Trash2 /></button></td>
          </tr>
          <tr v-if="!data.rules.length"><td colspan="6" class="empty">{{ $t('Henüz kural yok') }}</td></tr>
        </tbody>
      </table>
    </div>
  </Busy>
  <Modal v-if="edit" :title="edit.section ? $t('Kuralı düzenle') : $t('Yeni kural')" @close="edit = null">
    <form class="form" @submit.prevent="save">
      <Field :label="$t('Ad')"><input class="inp" v-model="edit.name" :placeholder="$t('ör. Kamera')" /></Field>
      <Field :label="$t('Protokol')"><div class="seg"><button type="button" v-for="p in ['tcp','udp','tcp udp']" :key="p" :class="{ on: edit.proto === p }" @click="edit.proto = p">{{ protoLabel(p) }}</button></div></Field>
      <Field :label="$t('Dış port')" :hint="$t('Tek port ya da aralık (1000-2000)')"><input class="inp" v-model="edit.src_dport" /></Field>
      <Field :label="$t('Hedef cihaz')">
        <input class="inp" v-model="edit.dest_ip" list="hx-clients" placeholder="192.168.1.x" />
        <datalist id="hx-clients"><option v-for="c in data.clients" :key="c.mac" :value="c.ip">{{ c.name || c.mac }}</option></datalist>
      </Field>
      <Field :label="$t('İç port')" :hint="$t('Boş = dış portla aynı')"><input class="inp" v-model="edit.dest_port" /></Field>
      <Field :label="$t('Açık')"><Toggle v-model="edit.enabled" :label="$t('Açık')" /></Field>
    </form>
    <template #footer><button class="btn btn-ghost" @click="edit = null">{{ $t('Vazgeç') }}</button><button class="btn btn-primary" :disabled="busy" @click="save">{{ $t('Kaydet') }}</button></template>
  </Modal>
</template>
