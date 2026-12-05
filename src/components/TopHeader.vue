<script setup>
import { computed, onMounted } from "vue";
import { useRoute, useRouter } from "vue-router";
import { MENU, groupForPath } from "../data/menu";
import { doLogout } from "../lib/auth";
import { board, loadBoard } from "../lib/system";
import { icon } from "../lib/icons";
import { Activity, LogOut } from "lucide-vue-next";

onMounted(loadBoard);

const route = useRoute();
const router = useRouter();
const activeGroup = computed(() => groupForPath(route.path));

function goGroup(g) {
  if (g.items.length) router.push(g.items[0].path);
}
async function logout() {
  await doLogout();
  router.push("/login");
}
</script>

<template>
  <header class="flex h-14 flex-none items-center gap-3 border-b border-line bg-white pl-4 pr-3">
    <!-- logo / sistem adı -->
    <div class="flex flex-none items-center gap-2.5">
      <div class="flex h-8 w-8 items-center justify-center rounded-lg bg-acc">
        <Activity class="h-4.5 w-4.5 text-off" stroke-width="2.4" />
      </div>
      <b class="max-w-[150px] truncate text-[15px]">{{ board.hostname || "hx21-panel" }}</b>
    </div>

    <!-- üst menü: gruplar -->
    <nav class="flex min-w-0 flex-1 items-center gap-1 overflow-x-auto px-1">
      <button
        v-for="g in MENU"
        :key="g.id"
        @click="goGroup(g)"
        class="flex flex-none items-center gap-1.5 rounded-lg px-3 py-1.5 text-[13px] font-semibold whitespace-nowrap transition-colors"
        :class="activeGroup === g.id ? 'bg-beige text-ink' : 'text-ink/65 hover:bg-off'"
      >
        <component :is="icon(g.icon)" class="h-4 w-4" :stroke-width="activeGroup === g.id ? 2.4 : 2" />
        {{ g.label }}
      </button>
    </nav>

    <!-- çıkış: en sağda -->
    <button
      class="flex flex-none items-center gap-1.5 rounded-lg border border-line px-3 py-1.5 text-[12.5px] text-ink/70 hover:bg-off"
      @click="logout"
    >
      <LogOut class="h-4 w-4 opacity-70" /> Çıkış
    </button>
  </header>
</template>
