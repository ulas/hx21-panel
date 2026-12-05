<script setup>
import ConfigEditor from "../../components/ConfigEditor.vue";
</script>
<template>
  <ConfigEditor pkg="strongswan-default" title="IPSec (strongSwan)" icon-name="Lock"
    bin="ipsec" service="ipsec"
    :files="[{label:'ipsec.conf (bağlantılar)',path:'/etc/ipsec.conf'},{label:'ipsec.secrets (anahtarlar)',path:'/etc/ipsec.secrets'}]"
    status-cmd="ipsec status 2>/dev/null; echo; ipsec statusall 2>/dev/null | head -40"
    note="strongSwan bağlantıları ipsec.conf, kimlik bilgileri ipsec.secrets içinde tanımlanır." />
</template>
