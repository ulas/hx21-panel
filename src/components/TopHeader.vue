<script setup>
import { computed, onMounted } from "vue";
import { useRoute, useRouter } from "vue-router";
import { MENU } from "../data/menu";
import { auth, doLogout } from "../lib/auth";
import { board, loadBoard } from "../lib/system";
import { Server, LogOut } from "lucide-vue-next";

onMounted(loadBoard);

const route = useRoute();
const router = useRouter();

const groupLabel = computed(() => {
  const g = MENU.find((x) => x.id === route.meta.group);
  return g ? g.label : "";
});

async function logout() {
  await doLogout();
  router.push("/login");
}
</script>

<template>
  <header
    class="flex h-13.5 flex-none items-center justify-between border-b border-line bg-white px-5"
  >
    <div class="text-[13.5px] text-muted">
      <span v-if="groupLabel">{{ groupLabel }} › </span>
      <b class="text-ink">{{ route.meta.title || "" }}</b>
    </div>
    <div class="flex items-center gap-3.5">
      <div class="flex items-center gap-1.5 text-[12.5px] text-ink/70">
        <Server class="h-4 w-4 opacity-60" />
        {{ board.hostname || "OpenWrt" }} · {{ board.lanip || "192.168.1.1" }}
      </div>
      <button
        class="flex items-center gap-1.5 rounded-lg border border-line px-2.75 py-1.5 text-[12.5px] text-ink/70 hover:bg-off"
        @click="logout"
      >
        <LogOut class="h-4 w-4 opacity-70" /> Çıkış
      </button>
    </div>
  </header>
</template>
