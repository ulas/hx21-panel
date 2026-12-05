<script setup>
import { ref, computed, onMounted } from "vue";
import Panel from "../../components/Panel.vue";
import FormRow from "../../components/form/FormRow.vue";
import TextInput from "../../components/form/TextInput.vue";
import Toggle from "../../components/form/Toggle.vue";
import SaveBar from "../../components/form/SaveBar.vue";
import { uciGetAll, uciSet, uciCommit, sectionsOfType } from "../../lib/uci";
import { exec } from "../../lib/exec";

const sec = ref("");
const f = ref({});
const orig = ref("");
const saving = ref(false);
const msg = ref("");
const err = ref(false);
const dirty = computed(() => JSON.stringify(f.value) !== orig.value);

function b(v, d = false) { return v === undefined ? d : v === "1" || v === 1; }
function lst(v) { return (Array.isArray(v) ? v : v ? [v] : []).join("\n"); }

async function load() {
  const v = await uciGetAll("dhcp");
  const d = sectionsOfType(v, "dnsmasq")[0] || {};
  sec.value = d[".name"] || "";
  f.value = {
    // Genel
    domain: d.domain || "", local: d.local || "",
    logqueries: b(d.logqueries),
    rebind_protection: b(d.rebind_protection, true),
    rebind_localhost: b(d.rebind_localhost),
    rebind_domain: lst(d.rebind_domain),
    localservice: b(d.localservice, true),
    nonwildcard: b(d.nonwildcard, true),
    port: String(d.port ?? "53"),
    server: lst(d.server),
    noresolv: b(d.noresolv),
    // Çözümleme & Hosts
    readethers: b(d.readethers),
    leasefile: d.leasefile || "/tmp/dhcp.leases",
    resolvfile: d.resolvfile || "/tmp/resolv.conf.d/resolv.conf.auto",
    nohosts: b(d.nohosts),
    addnhosts: lst(d.addnhosts),
    // Filtre & önbellek
    boguspriv: b(d.boguspriv, true),
    filterwin2k: b(d.filterwin2k),
    localise_queries: b(d.localise_queries, true),
    expandhosts: b(d.expandhosts, true),
    nonegcache: b(d.nonegcache),
    strictorder: b(d.strictorder),
    allservers: b(d.allservers),
    cachesize: String(d.cachesize ?? "150"),
    dnsforwardmax: String(d.dnsforwardmax ?? "150"),
    dnssec: b(d.dnssec),
    dnsseccheckunsigned: b(d.dnsseccheckunsigned, true),
    // TFTP
    enable_tftp: b(d.enable_tftp),
    tftp_root: d.tftp_root || "",
    dhcp_boot: d.dhcp_boot || "",
  };
  orig.value = JSON.stringify(f.value);
}

function toList(s) { return s.split("\n").map((x) => x.trim()).filter(Boolean); }

async function save() {
  saving.value = true; msg.value = "";
  try {
    await uciSet("dhcp", sec.value, {
      domain: f.value.domain, local: f.value.local,
      logqueries: f.value.logqueries ? "1" : "0",
      rebind_protection: f.value.rebind_protection ? "1" : "0",
      rebind_localhost: f.value.rebind_localhost ? "1" : "0",
      rebind_domain: toList(f.value.rebind_domain),
      localservice: f.value.localservice ? "1" : "0",
      nonwildcard: f.value.nonwildcard ? "1" : "0",
      port: f.value.port,
      server: toList(f.value.server),
      noresolv: f.value.noresolv ? "1" : "0",
      readethers: f.value.readethers ? "1" : "0",
      leasefile: f.value.leasefile,
      resolvfile: f.value.resolvfile,
      nohosts: f.value.nohosts ? "1" : "0",
      addnhosts: toList(f.value.addnhosts),
      boguspriv: f.value.boguspriv ? "1" : "0",
      filterwin2k: f.value.filterwin2k ? "1" : "0",
      localise_queries: f.value.localise_queries ? "1" : "0",
      expandhosts: f.value.expandhosts ? "1" : "0",
      nonegcache: f.value.nonegcache ? "1" : "0",
      strictorder: f.value.strictorder ? "1" : "0",
      allservers: f.value.allservers ? "1" : "0",
      cachesize: f.value.cachesize,
      dnsforwardmax: f.value.dnsforwardmax,
      dnssec: f.value.dnssec ? "1" : "0",
      dnsseccheckunsigned: f.value.dnsseccheckunsigned ? "1" : "0",
      enable_tftp: f.value.enable_tftp ? "1" : "0",
      tftp_root: f.value.tftp_root,
      dhcp_boot: f.value.dhcp_boot,
    });
    await uciCommit("dhcp");
    await exec("sh", ["-c", "/etc/init.d/dnsmasq restart"]).catch(() => {});
    orig.value = JSON.stringify(f.value);
    err.value = false; msg.value = "Kaydedildi, dnsmasq yeniden başlatıldı.";
  } catch (e) { err.value = true; msg.value = "Hata: " + e.message; }
  saving.value = false;
}
onMounted(load);
</script>

<template>
  <div class="mx-auto max-w-[1120px] p-5">
    <!-- Genel -->
    <Panel title="Genel" icon-name="Server">
      <FormRow label="Yerel alan adı (domain)"><TextInput v-model="f.domain" /></FormRow>
      <FormRow label="Yerel sunucu (local)" hint="örn. /lan/"><TextInput v-model="f.local" /></FormRow>
      <FormRow label="DNS dinleme portu"><TextInput v-model="f.port" /></FormRow>
      <FormRow label="Üst (upstream) DNS sunucuları" hint="Her satıra bir adres">
        <textarea v-model="f.server" rows="3" class="w-full max-w-sm rounded-lg border border-line bg-off px-3 py-2 font-mono text-[12.5px] outline-none focus:border-sage"></textarea>
      </FormRow>
      <FormRow label="Yalnızca tanımlı upstream (noresolv)"><Toggle v-model="f.noresolv" /></FormRow>
      <FormRow label="Yalnızca yerel servis (localservice)"><Toggle v-model="f.localservice" /></FormRow>
      <FormRow label="Joker olmayan bağlama (nonwildcard)"><Toggle v-model="f.nonwildcard" /></FormRow>
      <FormRow label="Sorguları günlüğe yaz"><Toggle v-model="f.logqueries" /></FormRow>
      <FormRow label="DNS rebind koruması"><Toggle v-model="f.rebind_protection" /></FormRow>
      <FormRow label="localhost rebind'e izin ver"><Toggle v-model="f.rebind_localhost" /></FormRow>
      <FormRow label="Rebind beyaz listesi (domain)" hint="Her satıra bir alan">
        <textarea v-model="f.rebind_domain" rows="2" class="w-full max-w-sm rounded-lg border border-line bg-off px-3 py-2 font-mono text-[12.5px] outline-none focus:border-sage"></textarea>
      </FormRow>
    </Panel>

    <!-- Çözümleme & Hosts -->
    <Panel title="Çözümleme & Hosts Dosyaları" icon-name="BookMarked">
      <FormRow label="/etc/ethers kullan"><Toggle v-model="f.readethers" /></FormRow>
      <FormRow label="Kiralama dosyası (leasefile)"><TextInput v-model="f.leasefile" /></FormRow>
      <FormRow label="Resolv dosyası"><TextInput v-model="f.resolvfile" /></FormRow>
      <FormRow label="/etc/hosts'u yok say"><Toggle v-model="f.nohosts" /></FormRow>
      <FormRow label="Ek hosts dosyaları" hint="Her satıra bir yol">
        <textarea v-model="f.addnhosts" rows="2" class="w-full max-w-sm rounded-lg border border-line bg-off px-3 py-2 font-mono text-[12.5px] outline-none focus:border-sage"></textarea>
      </FormRow>
    </Panel>

    <!-- Filtre & önbellek -->
    <Panel title="DNS Filtre & Önbellek" icon-name="Globe">
      <FormRow label="Özel ters DNS'i filtrele (boguspriv)"><Toggle v-model="f.boguspriv" /></FormRow>
      <FormRow label="Windows DNS sorgularını filtrele"><Toggle v-model="f.filterwin2k" /></FormRow>
      <FormRow label="Sorguları yerelleştir (localise)"><Toggle v-model="f.localise_queries" /></FormRow>
      <FormRow label="Hosts'u genişlet (expandhosts)"><Toggle v-model="f.expandhosts" /></FormRow>
      <FormRow label="Negatif önbellek yok"><Toggle v-model="f.nonegcache" /></FormRow>
      <FormRow label="Katı sıra (strictorder)"><Toggle v-model="f.strictorder" /></FormRow>
      <FormRow label="Tüm upstream'lere sor (allservers)"><Toggle v-model="f.allservers" /></FormRow>
      <FormRow label="DNS önbellek boyutu"><TextInput v-model="f.cachesize" /></FormRow>
      <FormRow label="Eşzamanlı sorgu üst sınırı"><TextInput v-model="f.dnsforwardmax" /></FormRow>
      <FormRow label="DNSSEC"><Toggle v-model="f.dnssec" /></FormRow>
      <FormRow v-if="f.dnssec" label="İmzasızları doğrula (checkunsigned)"><Toggle v-model="f.dnsseccheckunsigned" /></FormRow>
    </Panel>

    <!-- TFTP -->
    <Panel title="TFTP (PXE önyükleme)" icon-name="HardDriveDownload">
      <FormRow label="TFTP sunucusunu etkinleştir"><Toggle v-model="f.enable_tftp" /></FormRow>
      <template v-if="f.enable_tftp">
        <FormRow label="TFTP kök dizini"><TextInput v-model="f.tftp_root" /></FormRow>
        <FormRow label="Önyükleme dosyası (dhcp_boot)" hint="örn. pxelinux.0"><TextInput v-model="f.dhcp_boot" /></FormRow>
      </template>
    </Panel>

    <div class="mx-auto max-w-[1120px]">
      <SaveBar :dirty="dirty" :saving="saving" :msg="msg" :err="err" @save="save" @reset="load" />
    </div>
  </div>
</template>
