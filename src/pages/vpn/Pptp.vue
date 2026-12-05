<script setup>
import ServicePanel from "../../components/ServicePanel.vue";
</script>
<template>
  <ServicePanel pkg="pptpd" title="PPTP Sunucusu" icon-name="Lock"
    config="pptpd" bin="pptpd" service="pptpd"
    :status-cmd="'cat /etc/config/pptpd 2>/dev/null; echo; cat /etc/ppp/chap-secrets 2>/dev/null'"
    note="Kullanıcılar /etc/ppp/chap-secrets içinde tanımlanır (Araçlar › Komut)." />
</template>
