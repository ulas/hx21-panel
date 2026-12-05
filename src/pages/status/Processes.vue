<script setup>
import { ref, onMounted, onBeforeUnmount } from "vue";
import Panel from "../../components/Panel.vue";
import { exec } from "../../lib/exec";
import { RefreshCw, Square } from "lucide-vue-next";

const rows = ref([]); const msg = ref(""); let timer=null;
async function load(){
  try{
    const r = await exec("sh",["-c"," top -bn1 2>/dev/null | sed -n '5,60p' || ps w"]);
    rows.value = (r.stdout||"").split("\n").filter(Boolean);
  }catch{/*yoksay*/}
}
async function kill(pid){
  if(!/^\d+$/.test(pid)) return;
  if(!confirm('PID '+pid+' sonlandırılsın mı?')) return;
  try{ await exec("sh",["-c","kill "+pid]); msg.value='PID '+pid+' sonlandırıldı.'; await load(); }
  catch(e){ msg.value='Hata: '+e.message; }
}
function pidOf(line){ const m=line.trim().match(/^(\d+)/); return m?m[1]:null; }
onMounted(()=>{ load(); timer=setInterval(load,5000); });
onBeforeUnmount(()=>clearInterval(timer));
</script>
<template>
  <div class="mx-auto max-w-[1120px] p-5">
    <Panel title="Süreçler" icon-name="Cpu">
      <template #actions>
        <button class="flex items-center gap-1.5 rounded-md border border-line px-2.5 py-1 text-[11.5px] text-ink/70 hover:bg-off" @click="load"><RefreshCw class="h-3.5 w-3.5" /> Yenile</button>
      </template>
      <p v-if="msg" class="mb-2 text-[12.5px] text-sage">{{ msg }}</p>
      <div class="max-h-[62vh] overflow-auto rounded-lg border border-line bg-beige">
        <div v-for="(l,i) in rows" :key="i" class="flex items-center gap-2 border-b border-[#e7ddcb] px-3 py-1 font-mono text-[11px] text-ink last:border-0">
          <span class="flex-1 whitespace-pre">{{ l }}</span>
          <button v-if="pidOf(l)" @click="kill(pidOf(l))" title="Sonlandır" class="rounded p-0.5 text-danger hover:bg-off/50"><Square class="h-3.5 w-3.5" /></button>
        </div>
      </div>
    </Panel>
  </div>
</template>
