<script setup>
import ServicePanel from "../../components/ServicePanel.vue";
</script>
<template>
  <ServicePanel pkg="samba4-server" title="Samba (Ağ Paylaşımı)" icon-name="FolderShare"
    config="samba" bin="smbd" service="smbd"
    :status-cmd="'cat /etc/config/samba 2>/dev/null; echo; smbstatus -b 2>/dev/null | head -20'"
    note="Paylaşım eklemek için /etc/config/samba düzenlenir (Araçlar › Komut)." />
</template>
