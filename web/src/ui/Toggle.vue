<script setup>
const props = defineProps({ modelValue: Boolean, disabled: Boolean, label: String });
const emit = defineEmits(['update:modelValue']);
</script>
<template>
  <button type="button" class="tg" :class="{ on: props.modelValue }" :disabled="disabled" role="switch"
    :aria-checked="props.modelValue" :aria-label="label" @click="emit('update:modelValue', !props.modelValue)"></button>
</template>
