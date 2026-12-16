<script setup>
import { t as $t } from '../lib/i18n';
import { computed, ref } from 'vue';
import { KeyRound } from 'lucide-vue-next';
import { hx } from '../lib/api';
import { toast, toastErr } from '../lib/store';
import Field from '../ui/Field.vue';
import PassInput from '../ui/PassInput.vue';

const p1 = ref(''), p2 = ref(''), busy = ref(false);
const strength = computed(() => {
  const p = p1.value; let s = 0;
  if (p.length >= 8) s++; if (p.length >= 12) s++; if (/[A-Z]/.test(p) && /[a-z]/.test(p)) s++; if (/\d/.test(p)) s++; if (/[^A-Za-z0-9]/.test(p)) s++;
  return s;
});
const err = computed(() => p2.value && p1.value !== p2.value ? $t('Parolalar aynı değil') : '');
async function save() {
  if (p1.value.length < 6) return toastErr(new Error($t('Parola en az 6 karakter olmalı')));
  if (err.value) return;
  busy.value = true;
  try { await hx('password_set', { password: p1.value }); toast($t('Parola değiştirildi. Bir sonraki girişte yeni parolayı kullanın.')); p1.value = p2.value = ''; }
  catch (e) { toastErr(e); } finally { busy.value = false; }
}
</script>

<template>
  <div class="page-head"><div><h1>{{ $t('Parola') }}</h1><p>{{ $t('root parolası: panel, LuCI ve SSH girişi için kullanılır.') }}</p></div></div>
  <form class="form" @submit.prevent="save">
    <Field :label="$t('Yeni parola')">
      <PassInput v-model="p1" />
      <div class="bar" style="margin-top:8px" :class="{ hot: strength < 3 }"><i :style="{ width: strength * 20 + '%' }" /></div>
      <div class="hint">{{ [$t('Çok zayıf'), $t('Zayıf'), $t('Zayıf'), $t('Orta'), $t('İyi'), $t('Güçlü')][strength] }}</div>
    </Field>
    <Field :label="$t('Tekrar')" :error="err"><PassInput v-model="p2" /></Field>
    <div class="actions"><button class="btn btn-primary" :disabled="busy || !p1 || p1 !== p2"><span v-if="busy" class="spin" /><KeyRound v-else />{{ $t('Parolayı değiştir') }}</button></div>
  </form>
</template>
