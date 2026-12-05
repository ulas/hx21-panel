<script setup>
import CmdRunner from "../../components/CmdRunner.vue";
</script>
<template>
  <CmdRunner
    title="Traceroute"
    icon-name="Route"
    label="Hedef (IP veya alan adı)"
    placeholder="openwrt.org"
    value="openwrt.org"
    command="traceroute"
    :build-params="(h) => ['-q', '1', '-w', '2', h]"
  />
</template>
