<script setup>
import { computed } from "vue";
import { useRoute } from "vue-router";
import { MENU, groupForPath } from "../data/menu";
import { icon } from "../lib/icons";
import { Package } from "lucide-vue-next";

const route = useRoute();
const group = computed(
  () => MENU.find((g) => g.id === groupForPath(route.path)) || MENU[0],
);
</script>

<template>
  <aside class="flex w-60 flex-none flex-col border-r border-line bg-white">
    <div class="flex items-center gap-2 border-b border-line px-4 py-3">
      <component :is="icon(group.icon)" class="h-4 w-4 text-sage" />
      <span class="text-[12px] font-semibold uppercase tracking-wide text-muted">{{ group.label }}</span>
    </div>
    <nav class="flex-1 overflow-auto p-2">
      <router-link
        v-for="it in group.items"
        :key="it.path"
        :to="it.path"
        class="mb-px flex items-center justify-between rounded-lg px-2.5 py-2 text-[13px]"
        :class="
          route.path === it.path
            ? '!bg-beige !text-ink font-semibold shadow-[inset_3px_0_0_var(--color-acc)]'
            : 'text-ink/75 hover:bg-off'
        "
      >
        <span class="flex items-center gap-2.5">
          <component :is="icon(it.icon)" class="h-4 w-4" :class="route.path === it.path ? 'text-acc' : 'text-ink/55'" />
          {{ it.label }}
        </span>
        <Package v-if="it.pkg" class="h-3.5 w-3.5 flex-none text-muted" />
      </router-link>
    </nav>
  </aside>
</template>
