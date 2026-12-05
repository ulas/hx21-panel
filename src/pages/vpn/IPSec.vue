<script setup>
import ServicePanel from "../../components/ServicePanel.vue";
</script>
<template>
  <ServicePanel pkg="strongswan-default" title="IPSec (strongSwan)" icon-name="Lock"
    bin="ipsec" service="ipsec"
    :status-cmd="'ipsec status 2>/dev/null'"
    note="Bağlantılar /etc/ipsec.conf ve /etc/ipsec.secrets içinde tanımlanır (Araçlar › Komut)." />
</template>
