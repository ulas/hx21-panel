<script setup>
import { auth } from "./lib/auth";
import Sidebar from "./components/Sidebar.vue";
import TopHeader from "./components/TopHeader.vue";
</script>

<template>
  <div v-if="auth.in" class="flex h-full flex-col">
    <TopHeader />
    <div class="flex min-h-0 flex-1">
      <Sidebar />
      <main class="min-w-0 flex-1 overflow-auto">
        <router-view />
      </main>
    </div>
  </div>
  <router-view v-else />
</template>
