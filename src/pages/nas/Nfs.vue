<script setup>
import ServicePanel from "../../components/ServicePanel.vue";
</script>
<template>
  <ServicePanel pkg="nfs-kernel-server" title="NFS Paylaşımı" icon-name="FolderShare"
    bin="exportfs" service="nfsd"
    :status-cmd="'echo === /etc/exports ===; cat /etc/exports 2>/dev/null; echo; exportfs -v 2>/dev/null'"
    note="Dışa aktarımlar /etc/exports dosyasında tanımlanır (Araçlar › Komut)." />
</template>
