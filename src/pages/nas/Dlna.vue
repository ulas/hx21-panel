<script setup>
import ServicePanel from "../../components/ServicePanel.vue";
</script>
<template>
  <ServicePanel pkg="minidlna" title="DLNA Medya Sunucusu" icon-name="MonitorPlay"
    config="minidlna" bin="minidlnad" service="minidlna"
    :status-cmd="'cat /etc/config/minidlna 2>/dev/null'"
    note="Medya klasörleri /etc/config/minidlna içinde tanımlanır (Araçlar › Komut)." />
</template>
