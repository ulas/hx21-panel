<script setup>
import ServicePanel from "../../components/ServicePanel.vue";
</script>
<template>
  <ServicePanel pkg="openvpn-openssl" title="OpenVPN" icon-name="Lock"
    config="openvpn" bin="openvpn" service="openvpn"
    :status-cmd="'cat /etc/config/openvpn 2>/dev/null; echo; logread -e openvpn 2>/dev/null | tail -20'"
    note="İstemci/sunucu profilleri /etc/config/openvpn ve /etc/openvpn içindedir (Araçlar › Komut)." />
</template>
