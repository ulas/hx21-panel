<script setup>
import FileEditor from '../ui/FileEditor.vue';
</script>
<template>
  <div class="page-head"><div><h1>{{ $t('Zamanlı Görevler') }}</h1><p>{{ $t('cron görevleri ve açılışta çalışacak komutlar.') }}</p></div></div>
  <div class="stack">
    <FileEditor name="crontab" :title="$t('Zamanlı görevler (crontab)')" :rows="10"
      :hint="$t('Her satır: dakika saat gün ay haftanın-günü komut. Örnek: 0 4 * * 1 reboot (her pazartesi 04:00). Kaydedince cron yeniden başlar.')"
      placeholder="0 4 * * 1 reboot" />
    <FileEditor name="rclocal" :title="$t('Açılış komutları (rc.local)')" :rows="10"
      :hint="$t('Açılışın sonunda çalışır. Son satır \'exit 0\' olmalıdır.')" />
  </div>
</template>
