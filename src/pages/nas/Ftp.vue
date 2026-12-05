<script setup>
import ServicePanel from "../../components/ServicePanel.vue";
</script>
<template>
  <ServicePanel pkg="vsftpd" title="FTP Sunucusu (vsftpd)" icon-name="Server"
    bin="vsftpd" service="vsftpd"
    note="FTP yapılandırması /etc/vsftpd.conf dosyasındadır (Araçlar › Komut)." />
</template>
