<script setup>
import { ref, watch } from "vue";
import { useRoute } from "vue-router";
import { MENU, groupForPath } from "../data/menu";
import { icon } from "../lib/icons";
import { board } from "../lib/system";
import { Activity, ChevronRight, Package } from "lucide-vue-next";

const route = useRoute();
const open = ref(groupForPath(route.path) || "status");

// Gezinince aktif grubu aç.
watch(
  () => route.path,
  (p) => {
    const g = groupForPath(p);
    if (g) open.value = g;
  },
);

function toggle(id) {
  open.value = open.value === id ? null : id;
}
</script>

<template>
  <aside class="flex w-61 flex-none flex-col border-r border-line bg-white">
    <div class="flex items-center gap-2.5 border-b border-line px-4.5 py-3.5">
      <div class="flex h-7.5 w-7.5 items-center justify-center rounded-lg bg-acc">
        <Activity class="h-4 w-4 text-off" stroke-width="2.4" />
      </div>
      <b class="truncate text-[15px]">{{ board.hostname || "hx21-panel" }}</b>
    </div>

    <nav class="flex-1 overflow-auto p-2">
      <div v-for="g in MENU" :key="g.id" class="mb-px">
        <button
          class="flex w-full items-center gap-2.5 rounded-lg px-2.5 py-2 text-[13px] font-semibold hover:bg-off"
          :class="open === g.id ? 'text-ink' : 'text-ink/75'"
          @click="toggle(g.id)"
        >
          <component :is="icon(g.icon)" class="h-4 w-4 opacity-60" stroke-width="2" />
          <span>{{ g.label }}</span>
          <ChevronRight
            class="ml-auto h-3.5 w-3.5 opacity-45 transition-transform"
            :class="open === g.id ? 'rotate-90' : ''"
          />
        </button>

        <div v-show="open === g.id" class="ml-3.5 border-l border-line py-1">
          <router-link
            v-for="it in g.items"
            :key="it.path"
            :to="it.path"
            class="group ml-2 flex items-center gap-1.5 rounded-md px-3 py-1.5 text-[12.5px] text-ink/65 hover:bg-off"
            active-class="!bg-beige !text-ink font-semibold shadow-[inset_3px_0_0_var(--color-acc)]"
            exact-active-class="!bg-beige !text-ink font-semibold shadow-[inset_3px_0_0_var(--color-acc)]"
          >
            <span class="truncate">{{ it.label }}</span>
            <!-- paket-bağımlı öğe: "kur" ipucu rozeti -->
            <Package
              v-if="it.pkg"
              class="ml-auto h-3 w-3 opacity-40 group-hover:opacity-70"
              :title="`Paket gerekli: ${it.pkg}`"
            />
          </router-link>
        </div>
      </div>
    </nav>
  </aside>
</template>
