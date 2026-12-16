<script setup>
import { t as $t } from '../lib/i18n';
// Sürükle-bırak dosya alanı (tarayıcının yerel "Dosya Seç" düğmesi yerine)
import { ref } from 'vue';
import { UploadCloud, FileArchive, X } from 'lucide-vue-next';
import { bytes } from '../lib/util';

const props = defineProps({
  modelValue: Object,            // File | null
  accept: String,                // ".bin,.itb"
  label: { type: String, default: $t('Dosya') },
  hint: String,
  disabled: Boolean,
});
const emit = defineEmits(['update:modelValue']);
const input = ref(null), over = ref(false), err = ref('');

function okType(f) {
  if (!props.accept) return true;
  const n = f.name.toLowerCase();
  return props.accept.split(',').map((x) => x.trim().toLowerCase()).some((a) => (a.startsWith('.') ? n.endsWith(a) : true));
}
function take(f) {
  err.value = '';
  if (!f) return;
  if (!okType(f)) { err.value = $t('Bu dosya türü desteklenmiyor ({0})', props.accept); return; }
  emit('update:modelValue', f);
}
function onDrop(e) { over.value = false; if (!props.disabled) take(e.dataTransfer.files[0]); }
function pick() { if (!props.disabled) input.value.click(); }
function clear() { emit('update:modelValue', null); if (input.value) input.value.value = ''; }
</script>

<template>
  <div>
    <div v-if="!modelValue" class="fdrop" :class="{ over, disabled }" role="button" tabindex="0" :aria-label="label + ' ' + $t('seç') + ''"
      @click="pick" @keydown.enter.prevent="pick" @keydown.space.prevent="pick"
      @dragover.prevent="over = true" @dragleave.prevent="over = false" @drop.prevent="onDrop">
      <UploadCloud class="fdrop-ico" />
      <div class="fdrop-t"><b>{{ $t('Dosyayı buraya sürükleyin') }}</b> {{ $t('ya da') }} <span class="fdrop-link">{{ $t('bilgisayardan seçin') }}</span>
        <div class="small muted" v-if="hint">{{ hint }}</div></div>
    </div>
    <div v-else class="ffile">
      <span class="ffile-ico"><FileArchive /></span>
      <div class="grow" style="min-width:0"><b class="ffile-name">{{ modelValue.name }}</b><div class="small muted">{{ bytes(modelValue.size) }}</div></div>
      <button type="button" class="btn btn-ghost btn-sm" :disabled="disabled" @click="pick">{{ $t('Değiştir') }}</button>
      <button type="button" class="icon-btn" :disabled="disabled" @click="clear" :aria-label="$t('Dosyayı kaldır')" :title="$t('Kaldır')"><X /></button>
    </div>
    <div v-if="err" class="ferr" style="margin-top:6px">{{ err }}</div>
    <input ref="input" type="file" :accept="accept" hidden @change="take($event.target.files[0])" />
  </div>
</template>

<style scoped>
.fdrop { display: flex; align-items: center; gap: 12px; max-width: 560px; padding: 12px 16px; border: 1.5px dashed var(--control); border-radius: 10px;
  background: var(--surface-2); cursor: pointer; transition: border-color .15s, background .15s; color: var(--ink); }
.fdrop-t { line-height: 1.4; }
.fdrop:hover, .fdrop:focus-visible { border-color: var(--sage-strong); background: var(--beige); outline: none; }
.fdrop.over { border-color: var(--sage-strong); background: var(--beige); }
.fdrop.disabled { opacity: .6; cursor: not-allowed; }
.fdrop-ico { width: 26px; height: 26px; color: var(--sage-strong); flex: none; }
.fdrop-link { color: var(--sage-strong); font-weight: 600; text-decoration: underline; text-underline-offset: 3px; }
.ffile { display: flex; align-items: center; gap: 12px; max-width: 560px; padding: 10px 12px; border: 1px solid var(--control); border-radius: 12px; background: var(--surface); }
.ffile-ico { display: grid; place-items: center; width: 36px; height: 36px; border-radius: 10px; background: var(--beige); color: var(--sage-strong); flex: none; }
.ffile-ico svg { width: 20px; height: 20px; }
.ffile-name { display: block; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
</style>
