<script setup>
defineProps({ dirty: Boolean, saving: Boolean, msg: String, err: Boolean });
const emit = defineEmits(["save", "reset"]);
</script>
<template>
  <div class="mt-4 flex items-center gap-3">
    <button
      @click="emit('save')"
      :disabled="saving || !dirty"
      class="rounded-lg bg-acc px-4 py-2 text-[13px] font-semibold text-off hover:opacity-95 disabled:opacity-50"
    >
      {{ saving ? "Kaydediliyor…" : "Kaydet & Uygula" }}
    </button>
    <button
      @click="emit('reset')"
      :disabled="saving || !dirty"
      class="rounded-lg border border-line px-4 py-2 text-[13px] text-ink/70 hover:bg-off disabled:opacity-50"
    >
      Geri Al
    </button>
    <span v-if="msg" class="text-[12.5px] font-medium" :class="err ? 'text-danger' : 'text-sage'">
      {{ msg }}
    </span>
  </div>
</template>
