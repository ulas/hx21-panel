<script setup>
import { t as $t } from '../lib/i18n';
import { onMounted, ref } from 'vue';
import { hx } from '../lib/api';
import { toast, toastErr } from '../lib/store';

const props = defineProps({ name: String, title: String, hint: String, rows: { type: Number, default: 12 }, placeholder: String });
const text = ref(''), orig = ref(''), path = ref(''), loading = ref(true), saving = ref(false), error = ref('');
async function load() {
  loading.value = true; error.value = '';
  try { const r = await hx('file_get', { name: props.name }); text.value = orig.value = r.text; path.value = r.path; }
  catch (e) { error.value = e.message; } finally { loading.value = false; }
}
async function save() {
  saving.value = true;
  try { await hx('file_set', { name: props.name, text: text.value.endsWith('\n') || !text.value ? text.value : text.value + '\n' }); orig.value = text.value; toast($t('Kaydedildi')); }
  catch (e) { toastErr(e); } finally { saving.value = false; }
}
onMounted(load);
</script>
<template>
  <div class="panel">
    <div class="panel-h"><h2>{{ title }}</h2><span class="mono small muted right">{{ path }}</span></div>
    <p v-if="hint" class="small muted" style="margin-top:0">{{ hint }}</p>
    <div v-if="error" class="note">{{ error }}</div>
    <textarea v-else class="inp mono" :rows="rows" v-model="text" :aria-label="title" :placeholder="placeholder" :disabled="loading" spellcheck="false" style="width:100%;resize:vertical" />
    <div class="row" style="margin-top:12px">
      <button class="btn btn-ghost" :disabled="text === orig" @click="text = orig">{{ $t('Geri al') }}</button>
      <button class="btn btn-primary right" :disabled="saving || text === orig" @click="save"><span v-if="saving" class="spin" />{{ $t('Kaydet') }}</button>
    </div>
  </div>
</template>
