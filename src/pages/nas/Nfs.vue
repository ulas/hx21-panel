<script setup>
import ConfigEditor from "../../components/ConfigEditor.vue";
</script>
<template>
  <ConfigEditor pkg="nfs-kernel-server" title="NFS Paylaşımı" icon-name="FolderShare"
    bin="exportfs" service="nfsd"
    :files="[{label:'/etc/exports (dışa aktarımlar)',path:'/etc/exports'}]"
    reload-cmd="exportfs -ra 2>/dev/null; /etc/init.d/nfsd restart 2>/dev/null"
    status-cmd="exportfs -v 2>/dev/null; echo; cat /proc/fs/nfs/exports 2>/dev/null"
    note="Biçim: /mnt/paylasim 192.168.1.0/24(rw,sync,no_subtree_check,no_root_squash)" />
</template>
