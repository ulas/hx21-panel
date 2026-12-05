<script setup>
import { ref, computed, onMounted } from "vue";
import Panel from "../../components/Panel.vue";
import PkgHint from "../../components/PkgHint.vue";
import FormRow from "../../components/form/FormRow.vue";
import TextInput from "../../components/form/TextInput.vue";
import SelectInput from "../../components/form/SelectInput.vue";
import Toggle from "../../components/form/Toggle.vue";
import SaveBar from "../../components/form/SaveBar.vue";
import { checkInstalled } from "../../lib/pkg";
import { uciGetAll, uciSet, uciAdd, uciCommit, sectionsOfType } from "../../lib/uci";
import { exec } from "../../lib/exec";
import { Plus } from "lucide-vue-next";

// LuCI luci-app-sqm ile aynı seçenek kümesi.
const QDISC = ["cake", "fq_codel", "cake_old", "codel", "pie", "sfq", "hfsc"];
const SCRIPT = [
  { value: "piece_of_cake.qos", label: "piece_of_cake (cake, en basit)" },
  { value: "layer_cake.qos", label: "layer_cake (cake + DSCP katmanları)" },
  { value: "simple.qos", label: "simple (fq_codel, 3 katman)" },
  { value: "simplest.qos", label: "simplest (fq_codel, tek katman)" },
  { value: "simplest_tbf.qos", label: "simplest_tbf (tek CPU, tbf)" },
];
const LINKLAYER = [
  { value: "none", label: "Yok" },
  { value: "ethernet", label: "Ethernet (VDSL2, kablo, fiber)" },
  { value: "atm", label: "ATM (ADSL)" },
];
const ECN = [
  { value: "ECN", label: "ECN (açık)" },
  { value: "NOECN", label: "NOECN (kapalı)" },
];

const installed = ref(null);
const queues = ref([]);
const orig = ref("");
const saving = ref(false);
const msg = ref("");
const err = ref(false);
const dirty = computed(() => JSON.stringify(queues.value) !== orig.value);

function blank() {
  return {
    name: null, _new: true,
    enabled: true, interface: "", download: "0", upload: "0",
    qdisc: "cake", script: "piece_of_cake.qos",
    linklayer: "none", overhead: "", linklayer_advanced: false,
    tcMPU: "", tcTSIZE: "", tcMTU: "",
    qdisc_advanced: false,
    ingress_ecn: "ECN", egress_ecn: "NOECN",
    squash_dscp: true, squash_ingress: true,
    qdisc_really_really_advanced: false,
    iqdisc_opts: "", eqdisc_opts: "",
    debug_logging: false, verbosity: "5",
  };
}

async function detect() {
  installed.value = await checkInstalled({ config: "sqm", bin: "tc" });
  if (installed.value) load();
}
function b(v, d = false) { return v === "1" || v === 1 || (v === undefined && d); }
async function load() {
  try {
    const v = await uciGetAll("sqm");
    queues.value = sectionsOfType(v, "queue").map((q) => ({
      name: q[".name"],
      enabled: q.enabled !== "0",
      interface: q.interface || "",
      download: String(q.download ?? "0"),
      upload: String(q.upload ?? "0"),
      qdisc: q.qdisc || "cake",
      script: q.script || "piece_of_cake.qos",
      linklayer: q.linklayer || "none",
      overhead: String(q.overhead ?? ""),
      linklayer_advanced: b(q.linklayer_advanced),
      tcMPU: String(q.tcMPU ?? ""), tcTSIZE: String(q.tcTSIZE ?? ""), tcMTU: String(q.tcMTU ?? ""),
      qdisc_advanced: b(q.qdisc_advanced),
      ingress_ecn: q.ingress_ecn || "ECN",
      egress_ecn: q.egress_ecn || "NOECN",
      squash_dscp: b(q.squash_dscp, true),
      squash_ingress: b(q.squash_ingress, true),
      qdisc_really_really_advanced: b(q.qdisc_really_really_advanced),
      iqdisc_opts: q.iqdisc_opts || "", eqdisc_opts: q.eqdisc_opts || "",
      debug_logging: b(q.debug_logging),
      verbosity: String(q.verbosity ?? "5"),
    }));
    orig.value = JSON.stringify(queues.value);
  } catch { queues.value = []; }
}
function addQueue() { queues.value.push(blank()); }

async function save() {
  saving.value = true; msg.value = "";
  try {
    for (const q of queues.value) {
      const vals = {
        enabled: q.enabled ? "1" : "0",
        interface: q.interface,
        download: q.download || "0",
        upload: q.upload || "0",
        qdisc: q.qdisc,
        script: q.script,
        linklayer: q.linklayer,
        overhead: q.overhead,
        linklayer_advanced: q.linklayer_advanced ? "1" : "0",
        tcMPU: q.tcMPU, tcTSIZE: q.tcTSIZE, tcMTU: q.tcMTU,
        qdisc_advanced: q.qdisc_advanced ? "1" : "0",
        ingress_ecn: q.ingress_ecn, egress_ecn: q.egress_ecn,
        squash_dscp: q.squash_dscp ? "1" : "0",
        squash_ingress: q.squash_ingress ? "1" : "0",
        qdisc_really_really_advanced: q.qdisc_really_really_advanced ? "1" : "0",
        iqdisc_opts: q.iqdisc_opts, eqdisc_opts: q.eqdisc_opts,
        debug_logging: q.debug_logging ? "1" : "0",
        verbosity: q.verbosity,
      };
      if (q.name) await uciSet("sqm", q.name, vals);
      else await uciAdd("sqm", "queue", vals);
    }
    await uciCommit("sqm");
    await exec("sh", ["-c", "/etc/init.d/sqm enable; /etc/init.d/sqm restart"]).catch(() => {});
    await load();
    err.value = false; msg.value = "Kaydedildi, SQM yeniden başlatıldı.";
  } catch (e) { err.value = true; msg.value = "Hata: " + e.message; }
  saving.value = false;
}
onMounted(detect);
</script>

<template>
  <div class="mx-auto max-w-[1120px] p-5">
    <PkgHint v-if="installed === false" pkg="sqm-scripts" title="QoS / Akıllı Kuyruk (SQM)" @installed="detect" />
    <template v-else-if="installed">
      <div class="mb-3 flex items-center justify-between">
        <p class="text-[12.5px] text-muted">LuCI SQM ile aynı seçenekler. Hız 0 = o yön sınırsız (devre dışı).</p>
        <button class="flex items-center gap-1.5 rounded-md border border-line px-2.5 py-1 text-[11.5px] text-ink/70 hover:bg-off" @click="addQueue">
          <Plus class="h-3.5 w-3.5" /> Kuyruk Ekle
        </button>
      </div>

      <div v-for="(q, i) in queues" :key="i" class="mb-4 rounded-xl border border-line">
        <!-- Temel -->
        <Panel :title="`SQM Kuyruğu — ${q.interface || q.name || 'yeni'}`" icon-name="Gauge">
          <FormRow label="Etkin"><Toggle v-model="q.enabled" /></FormRow>
          <FormRow label="Arayüz" hint="WAN cihazı, örn. eth1 / wan / pppoe-wan"><TextInput v-model="q.interface" /></FormRow>
          <FormRow label="İndirme hızı (kbit/s)" hint="0 = sınırsız"><TextInput v-model="q.download" /></FormRow>
          <FormRow label="Yükleme hızı (kbit/s)" hint="0 = sınırsız"><TextInput v-model="q.upload" /></FormRow>
        </Panel>

        <!-- Kuyruk disiplini -->
        <Panel title="Kuyruk Disiplini" icon-name="SlidersHorizontal">
          <FormRow label="Qdisc"><SelectInput v-model="q.qdisc" :options="QDISC" /></FormRow>
          <FormRow label="Kurulum betiği"><SelectInput v-model="q.script" :options="SCRIPT" /></FormRow>
          <FormRow label="Gelişmiş qdisc ayarları"><Toggle v-model="q.qdisc_advanced" /></FormRow>
          <template v-if="q.qdisc_advanced">
            <FormRow label="Giriş (indirme) ECN"><SelectInput v-model="q.ingress_ecn" :options="ECN" /></FormRow>
            <FormRow label="Çıkış (yükleme) ECN"><SelectInput v-model="q.egress_ecn" :options="ECN" /></FormRow>
            <FormRow label="DSCP sıfırla (squash)"><Toggle v-model="q.squash_dscp" /></FormRow>
            <FormRow label="Giriş DSCP yok say"><Toggle v-model="q.squash_ingress" /></FormRow>
            <FormRow label="Uzman: ham qdisc seçenekleri"><Toggle v-model="q.qdisc_really_really_advanced" /></FormRow>
            <template v-if="q.qdisc_really_really_advanced">
              <FormRow label="Giriş qdisc seçenekleri" hint="örn. nat dual-dsthost"><TextInput v-model="q.iqdisc_opts" /></FormRow>
              <FormRow label="Çıkış qdisc seçenekleri" hint="örn. nat dual-srchost"><TextInput v-model="q.eqdisc_opts" /></FormRow>
            </template>
          </template>
        </Panel>

        <!-- Bağlantı katmanı -->
        <Panel title="Bağlantı Katmanı Uyarlaması" icon-name="Layers">
          <FormRow label="Bağlantı katmanı"><SelectInput v-model="q.linklayer" :options="LINKLAYER" /></FormRow>
          <template v-if="q.linklayer !== 'none'">
            <FormRow label="Paket başı ek yük (byte)" hint="VDSL2 PTM: 22, DOCSIS: 18, PPPoE: +8"><TextInput v-model="q.overhead" /></FormRow>
            <FormRow label="Gelişmiş bağlantı katmanı"><Toggle v-model="q.linklayer_advanced" /></FormRow>
            <template v-if="q.linklayer_advanced">
              <FormRow label="tcMPU (min paket)"><TextInput v-model="q.tcMPU" /></FormRow>
              <FormRow label="tcTSIZE"><TextInput v-model="q.tcTSIZE" /></FormRow>
              <FormRow label="tcMTU"><TextInput v-model="q.tcMTU" /></FormRow>
            </template>
          </template>
        </Panel>

        <!-- Hata ayıklama -->
        <Panel title="Hata Ayıklama" icon-name="ScrollText">
          <FormRow label="Günlük kaydı"><Toggle v-model="q.debug_logging" /></FormRow>
          <FormRow label="Ayrıntı düzeyi (0-8)"><TextInput v-model="q.verbosity" /></FormRow>
        </Panel>
      </div>

      <p v-if="!queues.length" class="text-[13px] text-muted">Tanımlı SQM kuyruğu yok. “Kuyruk Ekle” ile oluşturun.</p>
      <div class="mx-auto max-w-[1120px]">
        <SaveBar :dirty="dirty" :saving="saving" :msg="msg" :err="err" @save="save" @reset="load" />
      </div>
    </template>
    <div v-else class="p-10 text-center text-[13px] text-muted">Kontrol ediliyor…</div>
  </div>
</template>
