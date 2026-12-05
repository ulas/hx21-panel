<script setup>
import { ref, computed, onMounted } from "vue";
import Panel from "../../components/Panel.vue";
import PkgHint from "../../components/PkgHint.vue";
import FormRow from "../../components/form/FormRow.vue";
import TextInput from "../../components/form/TextInput.vue";
import SaveBar from "../../components/form/SaveBar.vue";
import { checkInstalled } from "../../lib/pkg";
import { uciGetAll, uciSet, uciAdd, uciDelete, uciCommit, sectionsOfType } from "../../lib/uci";
import { exec } from "../../lib/exec";
import { RefreshCw, Plus, Trash2, KeyRound } from "lucide-vue-next";

const installed = ref(null);
const ifaces = ref([]); // wg arayüzleri
const status = ref("");
const orig = ref("");
const saving = ref(false);
const msg = ref("");
const err = ref(false);
const dirty = computed(() => JSON.stringify(ifaces.value) !== orig.value);

function lst(v) { return (Array.isArray(v) ? v : v ? [v] : []).join(", "); }
function toArr(s) { return s.split(/[,\s]+/).map((x) => x.trim()).filter(Boolean); }

async function detect() {
  installed.value = await checkInstalled({ bin: "wg" });
  if (installed.value) { load(); loadStatus(); }
}
async function load() {
  const v = await uciGetAll("network");
  const wgIfaces = sectionsOfType(v, "interface").filter((i) => i.proto === "wireguard");
  ifaces.value = wgIfaces.map((i) => {
    const name = i[".name"];
    const peers = sectionsOfType(v, "wireguard_" + name).map((p) => ({
      section: p[".name"],
      description: p.description || "",
      public_key: p.public_key || "",
      preshared_key: p.preshared_key || "",
      allowed_ips: lst(p.allowed_ips),
      endpoint_host: p.endpoint_host || "",
      endpoint_port: String(p.endpoint_port ?? ""),
      persistent_keepalive: String(p.persistent_keepalive ?? ""),
      route_allowed_ips: p.route_allowed_ips === "1",
      _del: false,
    }));
    return {
      name,
      private_key: i.private_key || "",
      listen_port: String(i.listen_port ?? ""),
      addresses: lst(i.addresses),
      peers,
    };
  });
  orig.value = JSON.stringify(ifaces.value);
}
async function loadStatus() {
  try { const r = await exec("sh", ["-c", "wg show 2>/dev/null"]); status.value = r.stdout || "Aktif WireGuard arayüzü yok."; }
  catch { status.value = ""; }
}
async function genKeys(iface) {
  try {
    const r = await exec("sh", ["-c", "wg genkey"]);
    const priv = (r.stdout || "").trim();
    if (priv) iface.private_key = priv;
    msg.value = "Özel anahtar üretildi. Genel anahtarı peer'a vermek için kaydedip 'wg show' bakın.";
  } catch (e) { err.value = true; msg.value = "Anahtar üretilemedi: " + e.message; }
}
async function genPSK(peer) {
  try { const r = await exec("sh", ["-c", "wg genpsk"]); peer.preshared_key = (r.stdout || "").trim(); }
  catch (e) { msg.value = "PSK üretilemedi: " + e.message; }
}
function addPeer(iface) {
  iface.peers.push({ section: null, description: "", public_key: "", preshared_key: "", allowed_ips: "", endpoint_host: "", endpoint_port: "", persistent_keepalive: "25", route_allowed_ips: true, _new: true, _del: false });
}

async function save() {
  saving.value = true; msg.value = "";
  try {
    for (const i of ifaces.value) {
      await uciSet("network", i.name, {
        private_key: i.private_key, listen_port: i.listen_port, addresses: toArr(i.addresses),
      });
      for (const p of i.peers) {
        if (p._del && p.section) { await uciDelete("network", p.section); continue; }
        if (p._del) continue;
        const vals = {
          description: p.description, public_key: p.public_key, preshared_key: p.preshared_key,
          allowed_ips: toArr(p.allowed_ips), endpoint_host: p.endpoint_host,
          endpoint_port: p.endpoint_port, persistent_keepalive: p.persistent_keepalive,
          route_allowed_ips: p.route_allowed_ips ? "1" : "0",
        };
        if (p.section) await uciSet("network", p.section, vals);
        else await uciAdd("network", "wireguard_" + i.name, vals);
      }
    }
    await uciCommit("network");
    await exec("sh", ["-c", "/etc/init.d/network reload"]).catch(() => {});
    await load(); await loadStatus();
    err.value = false; msg.value = "Kaydedildi.";
  } catch (e) { err.value = true; msg.value = "Hata: " + e.message; }
  saving.value = false;
}
onMounted(detect);
</script>

<template>
  <div class="mx-auto max-w-[1120px] p-5">
    <PkgHint v-if="installed === false" pkg="wireguard-tools" title="WireGuard" @installed="detect" />
    <template v-else-if="installed">
      <p v-if="!ifaces.length" class="mb-3 rounded-lg border border-dashed border-line bg-white p-5 text-center text-[13px] text-muted">
        Tanımlı WireGuard arayüzü yok. Önce Ağ › Arayüzler'den proto=WireGuard bir arayüz ekleyin, sonra burada peer tanımlayın.
      </p>

      <Panel v-for="i in ifaces" :key="i.name" :title="`WireGuard — ${i.name}`" icon-name="Lock">
        <FormRow label="Özel anahtar (private key)">
          <div class="flex gap-2">
            <TextInput v-model="i.private_key" mono />
            <button @click="genKeys(i)" class="flex flex-none items-center gap-1 rounded-lg border border-line px-2.5 text-[11.5px] hover:bg-off"><KeyRound class="h-3.5 w-3.5" /> Üret</button>
          </div>
        </FormRow>
        <FormRow label="Dinleme portu"><TextInput v-model="i.listen_port" /></FormRow>
        <FormRow label="Arayüz adresleri" hint="Virgülle, örn. 10.0.0.1/24"><TextInput v-model="i.addresses" /></FormRow>

        <div class="mt-4 mb-2 flex items-center justify-between">
          <h4 class="text-[13px] font-semibold">Peer'lar</h4>
          <button class="flex items-center gap-1.5 rounded-md border border-line px-2.5 py-1 text-[11.5px] text-ink/70 hover:bg-off" @click="addPeer(i)"><Plus class="h-3.5 w-3.5" /> Peer Ekle</button>
        </div>
        <div v-for="(p, pi) in i.peers" :key="pi" :class="p._del ? 'opacity-40' : ''" class="mb-3 rounded-lg border border-line p-3">
          <div class="mb-2 flex items-center justify-between">
            <TextInput v-model="p.description" />
            <button class="ml-2 rounded p-1.5 text-danger hover:bg-off" @click="p._del = !p._del"><Trash2 class="h-4 w-4" /></button>
          </div>
          <FormRow label="Genel anahtar (public key)"><TextInput v-model="p.public_key" mono /></FormRow>
          <FormRow label="Ön-paylaşımlı anahtar (PSK)">
            <div class="flex gap-2"><TextInput v-model="p.preshared_key" mono />
              <button @click="genPSK(p)" class="flex flex-none items-center gap-1 rounded-lg border border-line px-2.5 text-[11.5px] hover:bg-off"><KeyRound class="h-3.5 w-3.5" /> Üret</button></div>
          </FormRow>
          <FormRow label="İzinli IP'ler (allowed_ips)" hint="Virgülle, örn. 10.0.0.2/32"><TextInput v-model="p.allowed_ips" /></FormRow>
          <FormRow label="Uç nokta (endpoint) host"><TextInput v-model="p.endpoint_host" /></FormRow>
          <FormRow label="Uç nokta portu"><TextInput v-model="p.endpoint_port" /></FormRow>
          <FormRow label="Keepalive (sn)"><TextInput v-model="p.persistent_keepalive" /></FormRow>
        </div>
      </Panel>

      <Panel title="Durum (wg show)" icon-name="Activity">
        <template #actions>
          <button class="flex items-center gap-1.5 rounded-md border border-line px-2.5 py-1 text-[11.5px] text-ink/70 hover:bg-off" @click="loadStatus"><RefreshCw class="h-3.5 w-3.5" /> Yenile</button>
        </template>
        <pre class="max-h-[40vh] overflow-auto rounded-lg border border-line bg-beige p-3 font-mono text-[11.5px] leading-relaxed text-ink">{{ status }}</pre>
      </Panel>

      <div class="mx-auto max-w-[1120px]">
        <SaveBar :dirty="dirty" :saving="saving" :msg="msg" :err="err" @save="save" @reset="load" />
      </div>
    </template>
    <div v-else class="p-10 text-center text-[13px] text-muted">Kontrol ediliyor…</div>
  </div>
</template>
