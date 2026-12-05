<script setup>
defineProps({ label: String, hint: String });
</script>
<template>
  <div
    class="grid grid-cols-1 gap-1 border-b border-[#f4f2ec] py-2.5 last:border-0 sm:grid-cols-[230px_1fr] sm:items-center sm:gap-4"
  >
    <label class="text-[12.5px] font-medium text-ink/80">
      {{ label }}
      <span v-if="hint" class="block text-[11px] font-normal text-muted">{{ hint }}</span>
    </label>
    <div><slot /></div>
  </div>
</template>
