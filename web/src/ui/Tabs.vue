<script setup>
defineProps({ tabs: Array, modelValue: String });
const emit = defineEmits(['update:modelValue']);
</script>
<template>
  <div class="seg" role="tablist" style="margin-bottom:16px">
    <button v-for="t in tabs" :key="t[0]" type="button" role="tab" :aria-selected="modelValue === t[0]" :class="{ on: modelValue === t[0] }" @click="emit('update:modelValue', t[0])">{{ t[1] }}</button>
  </div>
</template>
