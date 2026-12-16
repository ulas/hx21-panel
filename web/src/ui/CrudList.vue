<script setup>
import { t as $t } from '../lib/i18n';
// Bir UCI bölüm türünü tablo olarak listeler; ekle/düzenle/sil/sırala/aç-kapat.
import { computed, ref, watch } from 'vue';
import { Plus, Pencil, Trash2, ArrowUp, ArrowDown } from 'lucide-vue-next';
import { byType, toForm, fromForm, saveSection, deleteSection, moveSection, yes } from '../lib/cfg';
import { toastErr, ask } from '../lib/store';
import Modal from './Modal.vue';
import SchemaForm from './SchemaForm.vue';
import Toggle from './Toggle.vue';

const props = defineProps({
  config: String, type: String, sections: Array,
  title: String, noun: { type: String, default: $t('kayıt') },
  columns: Array,          // [{ label, value: (s) => string }]
  fields: Array,          // SchemaForm alanları
  named: Boolean,         // yeni kayıtta ad sorulsun (ör. arabirim)
  defaults: Object,       // yeni kayıt için başlangıç değerleri
  filter: Function,       // gösterilecek bölümler
  movable: Boolean,       // sıralanabilir (güvenlik duvarı kuralları)
  toggle: String,         // aç/kapat alanı (ör. 'enabled')
  toggleInvert: Boolean,  // alan 'disabled' ise
  canAdd: { type: Boolean, default: true },
  canDelete: { type: Boolean, default: true },
  wide: Boolean,
  saveValues: Function,   // kaydetmeden önce değerleri düzenle (ör. anahtar türet)
});
const emit = defineEmits(['changed']);

const rows = computed(() => byType(props.sections, props.type).filter((s) => !props.filter || props.filter(s)));
const edit = ref(null), busy = ref(false);

function open(s) {
  edit.value = { section: s?.['.name'] || '', name: '', model: toForm(props.fields, s || props.defaults || {}) };
}
async function save() {
  busy.value = true;
  try {
    const values = fromForm(props.fields, edit.value.model);
    if (props.saveValues) await props.saveValues(values, edit.value);
    await saveSection(props.config, { section: edit.value.section, type: props.type, name: edit.value.name, values });
    edit.value = null;
    emit('changed');
  } catch (e) { toastErr(e); } finally { busy.value = false; }
}
async function del(s) {
  const label = props.columns[0].value(s) || s['.name'];
  if (!(await ask({ title: `${props.noun} sil`, text: $t('"{0}" silinecek.', label), okText: $t('Sil'), danger: true }))) return;
  try { await deleteSection(props.config, s['.name']); emit('changed'); } catch (e) { toastErr(e); }
}
async function move(s, dir) {
  try { await moveSection(props.config, s['.name'], dir); emit('changed'); } catch (e) { toastErr(e); }
}
const isOn = (s) => (props.toggleInvert ? !yes(s[props.toggle]) : (s[props.toggle] == null ? true : yes(s[props.toggle])));
async function flip(s) {
  const on = !isOn(s);
  try {
    await saveSection(props.config, { section: s['.name'], values: { [props.toggle]: props.toggleInvert ? !on : on } });
    emit('changed');
  } catch (e) { toastErr(e); }
}
watch(() => props.sections, () => {});
</script>

<template>
  <div class="card">
    <div class="card-h" v-if="title || canAdd">
      <h2>{{ title }}</h2>
      <button v-if="canAdd" class="btn btn-primary btn-sm right" @click="open(null)"><Plus />{{ $t('Ekle') }}</button>
    </div>
    <div class="tbl-wrap">
      <table class="tbl">
        <thead><tr><th v-for="c in columns" :key="c.label">{{ c.label }}</th><th v-if="toggle">{{ $t('Açık') }}</th><th></th></tr></thead>
        <tbody>
          <tr v-for="(s, i) in rows" :key="s['.name']" :class="{ off: toggle && !isOn(s) }">
            <td v-for="(c, ci) in columns" :key="c.label" :class="{ mono: c.mono, small: c.small }"><b v-if="ci === 0">{{ c.value(s) || '—' }}</b><template v-else>{{ c.value(s) || '—' }}</template></td>
            <td v-if="toggle"><Toggle :model-value="isOn(s)" @update:model-value="flip(s)" :label="$t('Açık')" /></td>
            <td class="act">
              <template v-if="movable">
                <button class="ibtn" :disabled="i === 0" @click="move(s, -1)" :aria-label="$t('Yukarı')" :title="$t('Yukarı')"><ArrowUp /></button>
                <button class="ibtn" :disabled="i === rows.length - 1" @click="move(s, 1)" :aria-label="$t('Aşağı')" :title="$t('Aşağı')"><ArrowDown /></button>
              </template>
              <slot name="actions" :s="s" />
              <button class="ibtn" :aria-label="$t('Düzenle')" :title="$t('Düzenle')" @click="open(s)"><Pencil /></button>
              <button v-if="canDelete" class="ibtn danger" @click="del(s)" :aria-label="$t('Sil')" :title="$t('Sil')"><Trash2 /></button>
            </td>
          </tr>
          <tr v-if="!rows.length"><td :colspan="columns.length + 2" class="empty">{{ $t('Kayıt yok') }}</td></tr>
        </tbody>
      </table>
    </div>
    <Modal v-if="edit" :title="edit.section ? $t('{0} düzenle', noun) : $t('Yeni {0}', noun)" :wide="wide" @close="edit = null">
      <form @submit.prevent="save">
        <div class="form" v-if="named && !edit.section" style="margin-bottom:14px">
          <div class="field"><label>{{ $t('Ad') }}</label><div><input class="inp" v-model="edit.name" :aria-label="$t('Ad')" :placeholder="$t('ör. iot')" /><div class="hint">{{ $t('Harf, rakam ve _ (sonradan değiştirilemez)') }}</div></div></div>
        </div>
        <SchemaForm :fields="fields" :model="edit.model" :uci="[config, type, edit.section]" />
      </form>
      <template #footer>
        <button class="btn btn-ghost" @click="edit = null">{{ $t('Vazgeç') }}</button>
        <button class="btn btn-primary" :disabled="busy" @click="save"><span v-if="busy" class="spin" />{{ $t('Kaydet') }}</button>
      </template>
    </Modal>
  </div>
</template>
