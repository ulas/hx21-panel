<script setup>
defineProps({
  modelValue: [String, Number],
  type: { type: String, default: "text" },
  placeholder: String,
  mono: Boolean,
});
const emit = defineEmits(["update:modelValue"]);
</script>
<template>
  <input
    :type="type"
    :value="modelValue"
    :placeholder="placeholder"
    @input="emit('update:modelValue', $event.target.value)"
    class="w-full max-w-sm rounded-lg border border-line bg-off px-3 py-2 text-[13px] outline-none focus:border-sage"
    :class="mono ? 'font-mono' : ''"
  />
</template>
