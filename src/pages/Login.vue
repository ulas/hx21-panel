<script setup>
import { ref } from "vue";
import { useRoute, useRouter } from "vue-router";
import { doLogin } from "../lib/auth";
import { Activity, Lock } from "lucide-vue-next";

const route = useRoute();
const router = useRouter();
const username = ref("root");
const password = ref("");
const busy = ref(false);
const error = ref("");

async function submit() {
  error.value = "";
  busy.value = true;
  try {
    await doLogin(username.value, password.value);
    router.push(route.query.r || "/");
  } catch (e) {
    error.value =
      e && e.code === 6
        ? "Kullanıcı adı veya şifre hatalı."
        : "Bağlantı kurulamadı. ubus erişimine ve ağa bakın.";
  } finally {
    busy.value = false;
  }
}
</script>

<template>
  <div class="flex h-full items-center justify-center bg-off p-4">
    <div class="w-full max-w-sm rounded-2xl border border-line bg-white p-7 shadow-sm">
      <div class="mb-6 flex items-center gap-3">
        <div class="flex h-10 w-10 items-center justify-center rounded-xl bg-acc">
          <Activity class="h-5 w-5 text-off" stroke-width="2.4" />
        </div>
        <div>
          <div class="text-[16px] font-bold leading-tight">hx21-panel</div>
          <div class="text-[12px] text-muted">OpenWrt yönetim arayüzü</div>
        </div>
      </div>

      <form @submit.prevent="submit" class="space-y-3">
        <div>
          <label class="mb-1 block text-[12px] text-muted">Kullanıcı adı</label>
          <input
            v-model="username"
            class="w-full rounded-lg border border-line bg-off px-3 py-2 text-[13px] outline-none focus:border-sage"
            autocomplete="username"
          />
        </div>
        <div>
          <label class="mb-1 block text-[12px] text-muted">Şifre</label>
          <input
            v-model="password"
            type="password"
            class="w-full rounded-lg border border-line bg-off px-3 py-2 text-[13px] outline-none focus:border-sage"
            autocomplete="current-password"
          />
        </div>
        <p v-if="error" class="text-[12px] text-danger">{{ error }}</p>
        <button
          type="submit"
          :disabled="busy"
          class="flex w-full items-center justify-center gap-2 rounded-lg bg-acc py-2.5 text-[13px] font-semibold text-off hover:opacity-95 disabled:opacity-60"
        >
          <Lock class="h-4 w-4" /> {{ busy ? "Giriş yapılıyor…" : "Giriş" }}
        </button>
      </form>
    </div>
  </div>
</template>
