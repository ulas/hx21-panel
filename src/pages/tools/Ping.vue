<script setup>
import CmdRunner from "../../components/CmdRunner.vue";
</script>
<template>
  <CmdRunner
    title="Ping"
    icon-name="Activity"
    label="Hedef (IP veya alan adı)"
    placeholder="8.8.8.8"
    value="8.8.8.8"
    command="ping"
    :build-params="(h) => ['-c', '5', h]"
  />
</template>
