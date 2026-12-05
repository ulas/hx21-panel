<script setup>
import { ref, computed, onMounted } from "vue";
import Panel from "../../components/Panel.vue";
import FormRow from "../../components/form/FormRow.vue";
import TextInput from "../../components/form/TextInput.vue";
import Toggle from "../../components/form/Toggle.vue";
import SaveBar from "../../components/form/SaveBar.vue";
import { exec } from "../../lib/exec";
import { uciGetAll, uciSet, uciCommit, sectionsOfType } from "../../lib/uci";

const pw1 = ref("");
const pw2 = ref("");
const pwMsg = ref("");
const pwErr = ref(false);
const pwBusy = ref(false);

async function changePw() {
  pwMsg.value = "";
  if (pw1.value.length < 5) { pwErr.value = true; pwMsg.value = "Parola en az 5 karakter olmalı."; return; }
  if (pw1.value !== pw2.value) { pwErr.value = true; pwMsg.value = "Parolalar eşleşmiyor."; return; }
  pwBusy.value = true;
  try {
    // passwd stdin'den iki kez okur
    const r = await exec("sh", ["-c", `printf '%s\\n%s\\n' "${pw1.value}" "${pw1.value}" | passwd root`]);
    if (r.code === 0) { pwErr.value = false; pwMsg.value = "Parola değiştirildi."; pw1.value = ""; pw2.value = ""; }
    else { pwErr.value = true; pwMsg.value = "Hata: " + (r.stderr || "parola değiştirilemedi"); }
  } catch (e) { pwErr.value = true; pwMsg.value = "Hata: " + e.message; }
  pwBusy.value = false;
}

// Dropbear (SSH) ayarları
const ssh = ref({ name: "", enable: true, port: "22", pwauth: true, rootpw: true });
const sshOrig = ref("");
const sshSaving = ref(false);
const sshMsg = ref("");
const sshErr = ref(false);
const sshDirty = computed(() => JSON.stringify(ssh.value) !== sshOrig.value);

async function loadSsh() {
  try {
    const v = await uciGetAll("dropbear");
    const s = sectionsOfType(v, "dropbear")[0] || {};
    ssh.value = {
      name: s[".name"] || "",
      enable: s.enable !== "0",
      port: String(s.Port || "22"),
      pwauth: s.PasswordAuth !== "off" && s.PasswordAuth !== "0",
      rootpw: s.RootPasswordAuth !== "off" && s.RootPasswordAuth !== "0",
    };
    sshOrig.value = JSON.stringify(ssh.value);
  } catch { /* dropbear yoksa */ }
}

async function saveSsh() {
  sshSaving.value = true; sshMsg.value = "";
  try {
    await uciSet("dropbear", ssh.value.name, {
      enable: ssh.value.enable ? "1" : "0",
      Port: ssh.value.port,
      PasswordAuth: ssh.value.pwauth ? "on" : "off",
      RootPasswordAuth: ssh.value.rootpw ? "on" : "off",
    });
    await uciCommit("dropbear");
    await exec("sh", ["-c", "/etc/init.d/dropbear restart"]).catch(() => {});
    sshOrig.value = JSON.stringify(ssh.value);
    sshErr.value = false; sshMsg.value = "Kaydedildi.";
  } catch (e) { sshErr.value = true; sshMsg.value = "Hata: " + e.message; }
  sshSaving.value = false;
}

onMounted(loadSsh);
</script>

<template>
  <div class="mx-auto max-w-[1120px] p-5">
    <Panel title="Router Parolası" icon-name="KeyRound">
      <FormRow label="Yeni parola"><TextInput v-model="pw1" type="password" /></FormRow>
      <FormRow label="Yeni parola (tekrar)"><TextInput v-model="pw2" type="password" /></FormRow>
      <div class="mt-3 flex items-center gap-3">
        <button
          @click="changePw" :disabled="pwBusy"
          class="rounded-lg bg-acc px-4 py-2 text-[13px] font-semibold text-off hover:opacity-95 disabled:opacity-60"
        >Parolayı Değiştir</button>
        <span v-if="pwMsg" class="text-[12.5px]" :class="pwErr ? 'text-danger' : 'text-sage'">{{ pwMsg }}</span>
      </div>
    </Panel>

    <Panel title="SSH Erişimi (Dropbear)" icon-name="Terminal">
      <FormRow label="SSH etkin"><Toggle v-model="ssh.enable" /></FormRow>
      <FormRow label="Port"><TextInput v-model="ssh.port" /></FormRow>
      <FormRow label="Parola ile girişe izin ver"><Toggle v-model="ssh.pwauth" /></FormRow>
      <FormRow label="Root parola girişi"><Toggle v-model="ssh.rootpw" /></FormRow>
      <SaveBar :dirty="sshDirty" :saving="sshSaving" :msg="sshMsg" :err="sshErr" @save="saveSsh" @reset="loadSsh" />
    </Panel>
  </div>
</template>
