<script setup>
import { useRoute } from "vue-router";
import { Package, Construction } from "lucide-vue-next";
const route = useRoute();
</script>

<template>
  <div class="p-6">
    <div class="mx-auto max-w-xl rounded-xl border border-line bg-white p-8 text-center">
      <Construction class="mx-auto mb-3 h-8 w-8 text-sage" />
      <h2 class="text-[16px] font-bold">{{ route.meta.title }}</h2>
      <p class="mt-2 text-[13px] text-muted">
        Bu bölüm sonraki aşamada eklenecek. (İlk aşama: Dashboard.)
      </p>
      <p
        v-if="route.meta.pkg"
        class="mt-4 inline-flex items-center gap-2 rounded-lg bg-off px-3 py-2 text-[12px] text-ink/70"
      >
        <Package class="h-4 w-4 opacity-60" />
        Bu özellik <b class="mx-1 font-semibold">{{ route.meta.pkg }}</b> paketini
        gerektirir — kuruluysa burada yönetilebilecek.
      </p>
    </div>
  </div>
</template>
