<script setup>
import { computed } from 'vue';
import { signalLevel } from '../lib/util';
const props = defineProps({ dbm: Number });
const lvl = computed(() => signalLevel(props.dbm));
</script>
<template><span class="sig" :class="'l' + lvl" :title="dbm + ' dBm'"><i /><i /><i /><i /></span></template>
