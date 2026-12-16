<script setup>
// OpenVPN: .ovpn içe aktarma, aç/kapat, dosyayı düzenleme. Satır içi (LuCI örneği) kayıtlar yalnız açılıp kapatılır.
import { t as $t } from '../lib/i18n';
import { ref } from 'vue';
import { Upload, FileText, Trash2 } from 'lucide-vue-next';
import { hx } from '../lib/api';
import { saveSection } from '../lib/cfg';
import { toast, toastErr, ask } from '../lib/store';
import { useLoad, usePoll } from '../lib/util';
import Busy from '../ui/Busy.vue';
import Modal from '../ui/Modal.vue';
import Field from '../ui/Field.vue';
import FileDrop from '../ui/FileDrop.vue';
import Toggle from '../ui/Toggle.vue';
import PassInput from '../ui/PassInput.vue';

const { data, loading, error, reload } = useLoad(() => hx('ovpn_list'));
usePoll(async () => { if (data.value) data.value = await hx('ovpn_list'); }, 5000);

async function flip(i) {
  try { await saveSection('openvpn', { section: i.name, values: { enabled: !i.enabled } }); reload(); } catch (e) { toastErr(e); }
}

// ── içe aktar
const imp = ref(null), impBusy = ref(false);
function openImport() { imp.value = { name: '', file: null, needsAuth: false, username: '', password: '' }; }
async function doImport() {
  const m = imp.value;
  if (!m.file) { toastErr(new Error($t('Bir .ovpn dosyası seçin'))); return; }
  if (!m.name) m.name = m.file.name.replace(/\.(ovpn|conf)$/i, '').replace(/[^A-Za-z0-9_]/g, '_').slice(0, 32);
  impBusy.value = true;
  try {
    const text = await m.file.text();
    const r = await hx('ovpn_import', { name: m.name, text, ...(m.needsAuth ? { username: m.username, password: m.password } : {}) });
    if (r.needs_auth) { m.needsAuth = true; return; }
    toast($t('İçe aktarıldı, OpenVPN yeniden başlatılıyor'));
    imp.value = null; reload();
  } catch (e) { toastErr(e); } finally { impBusy.value = false; }
}

// ── dosya düzenle
const ed = ref(null), edBusy = ref(false);
async function openFile(i) {
  try { const r = await hx('ovpn_file', { name: i.name }); ed.value = { ...r, orig: r.text }; } catch (e) { toastErr(e); }
}
async function saveFile() {
  edBusy.value = true;
  try { await hx('ovpn_file', { name: ed.value.name, text: ed.value.text }); toast($t('Kaydedildi, OpenVPN yeniden başlatılıyor')); ed.value = null; }
  catch (e) { toastErr(e); } finally { edBusy.value = false; }
}
async function del(i) {
  if (!(await ask({ title: $t('OpenVPN bağlantısını sil'), text: $t('"{0}" ve yapılandırma dosyası silinecek.', i.name), okText: $t('Sil'), danger: true }))) return;
  try { await hx('ovpn_delete', { name: i.name }); toast($t('Silindi')); reload(); } catch (e) { toastErr(e); }
}
</script>

<template>
  <div class="page-head"><div><h1>OpenVPN</h1><p>{{ $t('VPN sağlayıcınızın ya da iş yerinizin .ovpn dosyasıyla bağlantı.') }}</p></div>
    <button class="btn btn-primary right" @click="openImport"><Upload />{{ $t('.ovpn içe aktar') }}</button></div>
  <Busy :loading="loading && !data" :error="error">
    <div v-if="data" class="card">
      <div class="card-h"><h2>{{ $t('Bağlantılar') }}</h2></div>
      <div class="tbl-wrap">
        <table class="tbl">
          <thead><tr><th>{{ $t('Ad') }}</th><th>{{ $t('Yapılandırma') }}</th><th>{{ $t('Durum') }}</th><th>{{ $t('Açık') }}</th><th></th></tr></thead>
          <tbody>
            <tr v-for="i in data.instances" :key="i.name" :class="{ off: !i.enabled }">
              <td><b>{{ i.name }}</b></td>
              <td class="small"><span v-if="i.inline" class="muted">{{ $t('Satır içi ayarlar (LuCI örneği)') }}</span><span v-else class="mono">{{ i.config }}</span>
                <span v-if="i.file_ok === false" class="badge off" style="margin-left:6px">{{ $t('dosya yok') }}</span></td>
              <td><span class="badge" :class="i.running ? 'ok' : ''">{{ i.running ? $t('Bağlı') : $t('Durdu') }}</span></td>
              <td><Toggle :model-value="i.enabled" @update:model-value="flip(i)" :label="$t('Açık') + ' ' + i.name" /></td>
              <td class="act">
                <button v-if="i.editable" class="ibtn" :aria-label="$t('Dosyayı düzenle') + ' ' + i.name" :title="$t('Dosyayı düzenle')" @click="openFile(i)"><FileText /></button>
                <button class="ibtn danger" :aria-label="$t('Sil') + ' ' + i.name" :title="$t('Sil')" @click="del(i)"><Trash2 /></button>
              </td>
            </tr>
            <tr v-if="!data.instances.length"><td colspan="5" class="empty">{{ $t('Kayıt yok') }}</td></tr>
          </tbody>
        </table>
      </div>
    </div>
  </Busy>

  <Modal v-if="imp" :title="$t('.ovpn içe aktar')" wide @close="imp = null">
    <form class="form" @submit.prevent="doImport">
      <FileDrop v-model="imp.file" accept=".ovpn,.conf" :label="$t('OpenVPN yapılandırması')" :hint="$t('Sağlayıcınızdan indirdiğiniz .ovpn dosyası')" :disabled="impBusy" />
      <Field :label="$t('Ad')" :hint="$t('Harf, rakam ve _; boş bırakılırsa dosya adından alınır')"><input class="inp" v-model="imp.name" :aria-label="$t('Ad')" /></Field>
      <template v-if="imp.needsAuth">
        <div class="note">{{ $t('Bu bağlantı kullanıcı adı ve parola istiyor. Bilgiler router\'da yalnız root\'un okuyabileceği bir dosyaya yazılır.') }}</div>
        <Field :label="$t('Kullanıcı adı')"><input class="inp" v-model="imp.username" autocomplete="off" :aria-label="$t('Kullanıcı adı')" /></Field>
        <Field :label="$t('Parola')"><PassInput v-model="imp.password" /></Field>
      </template>
    </form>
    <template #footer>
      <button class="btn btn-ghost" @click="imp = null">{{ $t('Vazgeç') }}</button>
      <button class="btn btn-primary" :disabled="impBusy" @click="doImport"><span v-if="impBusy" class="spin" />{{ $t('İçe aktar') }}</button>
    </template>
  </Modal>

  <Modal v-if="ed" :title="ed.name" wide @close="ed = null">
    <div class="mono small muted" style="margin-bottom:8px">{{ ed.path }}</div>
    <textarea class="inp mono" rows="18" v-model="ed.text" spellcheck="false" :aria-label="$t('Yapılandırma')" style="width:100%;resize:vertical" />
    <template #footer>
      <button class="btn btn-ghost" @click="ed = null">{{ $t('Vazgeç') }}</button>
      <button class="btn btn-primary" :disabled="edBusy || ed.text === ed.orig" @click="saveFile"><span v-if="edBusy" class="spin" />{{ $t('Kaydet') }}</button>
    </template>
  </Modal>
</template>
