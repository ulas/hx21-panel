<script setup>
import { t as $t } from '../lib/i18n';
import { ref } from 'vue';
import { useRouter } from 'vue-router';
import { Wifi, LogIn, TriangleAlert } from 'lucide-vue-next';
import { login } from '../lib/api';
import { app, loadCaps, loadName } from '../lib/store';
import { onMounted } from 'vue';
import PassInput from '../ui/PassInput.vue';

const router = useRouter();
onMounted(() => { loadName(); document.title = (app.name.hostname || 'OpenWrt') + ' ' + $t('· Giriş') + ''; });
const user = ref('root'), pass = ref(''), err = ref(''), busy = ref(false);

async function submit() {
  busy.value = true; err.value = '';
  try {
    await login(user.value, pass.value);
    app.caps = null;
    await loadCaps();
    let next = '/status/overview';
    try { next = sessionStorage.getItem('hx21.next') || next; sessionStorage.removeItem('hx21.next'); } catch { /* */ }
    router.replace(next);
  } catch (e) {
    err.value = e.message;
  } finally { busy.value = false; }
}
</script>

<template>
  <div class="login login-c">
    <div class="login-box">
      <form @submit.prevent="submit" class="stack">
        <div class="row" style="gap:12px;margin-bottom:10px">
          <span class="logo"><Wifi /></span>
          <div><h1 style="margin:0">{{ app.name.hostname || 'OpenWrt' }}</h1><p class="muted small">{{ $t('yönetim paneli') }}</p></div>
        </div>
        <div><label class="small muted">{{ $t('Kullanıcı adı') }}</label><input class="inp" v-model="user" autocomplete="username" :aria-label="$t('Kullanıcı adı')" style="margin-top:4px" /></div>
        <div><label class="small muted">{{ $t('Parola') }}</label><div style="margin-top:4px"><PassInput v-model="pass" autocomplete="current-password" /></div></div>
        <div v-if="err" class="note err"><TriangleAlert /><div>{{ err }}</div></div>
        <button class="btn btn-primary" style="width:100%" :disabled="busy">
          <span v-if="busy" class="spin" /><LogIn v-else />{{ $t('Giriş yap') }}
        </button>
        <p class="small muted center">{{ $t('Router’ın root parolasıyla girin.') }}</p>
      </form>
    </div>
  </div>
</template>
