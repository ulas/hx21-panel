<script setup>
import { icon } from "../lib/icons";
defineProps({ title: String, iconName: String });
</script>

<template>
  <section class="mb-4 overflow-hidden rounded-xl border border-line bg-white">
    <div
      class="flex items-center gap-2.5 border-b border-line bg-panelhead px-4 py-2.5 text-[13px] font-bold"
    >
      <component
        :is="icon(iconName)"
        v-if="iconName"
        class="h-3.75 w-3.75 opacity-70"
        stroke-width="2"
      />
      <span>{{ title }}</span>
      <div class="ml-auto"><slot name="actions" /></div>
    </div>
    <div class="p-4"><slot /></div>
  </section>
</template>
