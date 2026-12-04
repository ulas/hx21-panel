<script setup>
import { auth } from "./lib/auth";
import Sidebar from "./components/Sidebar.vue";
import TopHeader from "./components/TopHeader.vue";
</script>

<template>
  <div v-if="auth.in" class="flex h-full">
    <Sidebar />
    <div class="flex min-w-0 flex-1 flex-col">
      <TopHeader />
      <main class="flex-1 overflow-auto">
        <router-view />
      </main>
    </div>
  </div>
  <router-view v-else />
</template>
