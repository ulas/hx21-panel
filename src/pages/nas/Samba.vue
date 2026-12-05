<script setup>
import { ref, computed, onMounted } from "vue";
import Panel from "../../components/Panel.vue";
import PkgHint from "../../components/PkgHint.vue";
import FormRow from "../../components/form/FormRow.vue";
import TextInput from "../../components/form/TextInput.vue";
import Toggle from "../../components/form/Toggle.vue";
import SaveBar from "../../components/form/SaveBar.vue";
import { checkInstalled } from "../../lib/pkg";
import { uciGetAll, uciSet, uciAdd, uciDelete, uciCommit, sectionsOfType } from "../../lib/uci";
import { exec } from "../../lib/exec";
import { Trash2, Plus, Play, Square } from "lucide-vue-next";

const installed = ref(null);
const gsec = ref("");
const g = ref({ workgroup: "WORKGROUP", description: "", charset: "UTF-8" });
const shares = ref([]);
const orig = ref("");
const saving = ref(false);
const msg = ref("");
const err = ref(false);
const dirty = computed(() => JSON.stringify({ g: g.value, s: shares.value }) !== orig.value);

function b(v) { return v === "1" || v === 1; }
async function detect() {
  installed.value = await checkInstalled({ config: "samba", bin: "smbd" });
  if (installed.value) load();
}
async function load() {
  const v = await uciGetAll("samba");
  const gg = sectionsOfType(v, "samba")[0] || {};
  gsec.value = gg[".name"] || "";
  g.value = { workgroup: gg.workgroup || "WORKGROUP", description: gg.description || "", charset: gg.charset || "UTF-8" };
  shares.value = sectionsOfType(v, "sambashare").map((s) => ({
    section: s[".name"], name: s.name || "", path: s.path || "",
    read_only: b(s.read_only), guest_ok: s.guest_ok === undefined ? true : b(s.guest_ok),
    browseable: s.browseable === undefined ? true : b(s.browseable),
    create_mask: s.create_mask || "0644", dir_mask: s.dir_mask || "0755",
    users: s.users || "", _del: false,
  }));
  orig.value = JSON.stringify({ g: g.value, s: shares.value });
}
function addShare() { shares.value.push({ section: null, name: "", path: "", read_only: false, guest_ok: true, browseable: true, create_mask: "0644", dir_mask: "0755", users: "", _new: true, _del: false }); }
async function svc(action) {
  try { await exec("sh", ["-c", `/etc/init.d/smbd ${action}; /etc/init.d/nmbd ${action} 2>/dev/null`]); msg.value = `smbd: ${action} tamam.`; }
  catch (e) { msg.value = "Hata: " + e.message; }
}
async function save() {
  saving.value = true; msg.value = "";
  try {
    await uciSet("samba", gsec.value, { workgroup: g.value.workgroup, description: g.value.description, charset: g.value.charset });
    for (const s of shares.value) {
      if (s._del && s.section) { await uciDelete("samba", s.section); continue; }
      if (s._del) continue;
      const vals = {
        name: s.name, path: s.path, read_only: s.read_only ? "1" : "0",
        guest_ok: s.guest_ok ? "1" : "0", browseable: s.browseable ? "1" : "0",
        create_mask: s.create_mask, dir_mask: s.dir_mask, users: s.users,
      };
      if (s.section) await uciSet("samba", s.section, vals);
      else await uciAdd("samba", "sambashare", vals);
    }
    await uciCommit("samba");
    await exec("sh", ["-c", "/etc/init.d/smbd restart; /etc/init.d/nmbd restart 2>/dev/null"]).catch(() => {});
    await load();
    err.value = false; msg.value = "Kaydedildi, Samba yeniden başlatıldı.";
  } catch (e) { err.value = true; msg.value = "Hata: " + e.message; }
  saving.value = false;
}
onMounted(detect);
</script>

<template>
  <div class="mx-auto max-w-[1120px] p-5">
    <PkgHint v-if="installed === false" pkg="samba4-server" title="Samba (Ağ Paylaşımı)" @installed="detect" />
    <template v-else-if="installed">
      <Panel title="Genel Ayarlar" icon-name="FolderShare">
        <template #actions>
          <div class="flex gap-1.5">
            <button @click="svc('restart')" class="rounded-md border border-line px-2.5 py-1 text-[11.5px] hover:bg-off"><Play class="inline h-3.5 w-3.5" /> Başlat</button>
            <button @click="svc('stop')" class="rounded-md border border-danger px-2.5 py-1 text-[11.5px] text-danger hover:bg-off"><Square class="inline h-3.5 w-3.5" /> Durdur</button>
          </div>
        </template>
        <FormRow label="Çalışma grubu"><TextInput v-model="g.workgroup" /></FormRow>
        <FormRow label="Açıklama"><TextInput v-model="g.description" /></FormRow>
        <FormRow label="Karakter kümesi"><TextInput v-model="g.charset" /></FormRow>
      </Panel>

      <Panel title="Paylaşımlar" icon-name="FolderShare">
        <template #actions>
          <button class="flex items-center gap-1.5 rounded-md border border-line px-2.5 py-1 text-[11.5px] text-ink/70 hover:bg-off" @click="addShare"><Plus class="h-3.5 w-3.5" /> Paylaşım</button>
        </template>
        <div v-for="(s, i) in shares" :key="i" :class="s._del ? 'opacity-40' : ''" class="mb-3 rounded-lg border border-line p-3">
          <div class="mb-2 flex items-center justify-between">
            <TextInput v-model="s.name" />
            <button class="ml-2 rounded p-1.5 text-danger hover:bg-off" @click="s._del = !s._del"><Trash2 class="h-4 w-4" /></button>
          </div>
          <FormRow label="Dizin yolu"><TextInput v-model="s.path" /></FormRow>
          <FormRow label="Salt okunur"><Toggle v-model="s.read_only" /></FormRow>
          <FormRow label="Misafir erişimi"><Toggle v-model="s.guest_ok" /></FormRow>
          <FormRow label="Görünür (browseable)"><Toggle v-model="s.browseable" /></FormRow>
          <FormRow label="İzinli kullanıcılar" hint="Boşlukla; boş = herkes"><TextInput v-model="s.users" /></FormRow>
          <FormRow label="Dosya maskesi"><TextInput v-model="s.create_mask" /></FormRow>
          <FormRow label="Dizin maskesi"><TextInput v-model="s.dir_mask" /></FormRow>
        </div>
        <p v-if="!shares.length" class="text-[13px] text-muted">Paylaşım yok. “Paylaşım” ile ekleyin.</p>
      </Panel>

      <div class="mx-auto max-w-[1120px]">
        <SaveBar :dirty="dirty" :saving="saving" :msg="msg" :err="err" @save="save" @reset="load" />
      </div>
    </template>
    <div v-else class="p-10 text-center text-[13px] text-muted">Kontrol ediliyor…</div>
  </div>
</template>
