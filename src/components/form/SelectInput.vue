<script setup>
defineProps({ modelValue: [String, Number], options: Array });
const emit = defineEmits(["update:modelValue"]);
const val = (o) => (o && o.value !== undefined ? o.value : o);
const lab = (o) => (o && o.label !== undefined ? o.label : o);
</script>
<template>
  <select
    :value="modelValue"
    @change="emit('update:modelValue', $event.target.value)"
    class="w-full max-w-sm rounded-lg border border-line bg-off px-3 py-2 text-[13px] outline-none focus:border-sage"
  >
    <option v-for="o in options" :key="val(o)" :value="val(o)">{{ lab(o) }}</option>
  </select>
</template>
