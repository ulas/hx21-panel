<script setup>
import ConfigEditor from "../../components/ConfigEditor.vue";
</script>
<template>
  <ConfigEditor pkg="vsftpd" title="FTP Sunucusu (vsftpd)" icon-name="Server"
    bin="vsftpd" service="vsftpd"
    :files="[{label:'/etc/vsftpd.conf',path:'/etc/vsftpd.conf'}]"
    status-cmd="logread -e vsftpd 2>/dev/null | tail -20"
    note="anonymous_enable, local_enable, write_enable, local_root gibi seçenekler vsftpd.conf içinde." />
</template>
