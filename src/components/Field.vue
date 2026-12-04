<script setup>
defineProps({ k: String });
</script>

<template>
  <div class="flex justify-between gap-3 border-b border-[#f4f2ec] py-1.5 text-[12.5px]">
    <span class="text-muted">{{ k }}</span>
    <span class="text-right font-semibold"><slot /></span>
  </div>
</template>
