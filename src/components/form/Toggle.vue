<script setup>
defineProps({ modelValue: Boolean });
const emit = defineEmits(["update:modelValue"]);
</script>
<template>
  <button
    type="button"
    @click="emit('update:modelValue', !modelValue)"
    class="relative h-6 w-11 rounded-full transition-colors"
    :class="modelValue ? 'bg-acc' : 'bg-track'"
  >
    <span
      class="absolute top-0.5 h-5 w-5 rounded-full bg-white shadow transition-all"
      :class="modelValue ? 'left-[22px]' : 'left-0.5'"
    />
  </button>
</template>
