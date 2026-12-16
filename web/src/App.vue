<script setup>
import { computed, onMounted, onUnmounted, reactive, ref, watch } from 'vue';
import { useRoute, useRouter } from 'vue-router';
import { Wifi, Search, LogOut, ChevronRight, ChevronDown, Check, TriangleAlert, Menu, ExternalLink } from 'lucide-vue-next';
import { session, logout } from './lib/api';
import { app, loadCaps, toastErr } from './lib/store';
import { visibleSections, pathOf } from './menu';
import { resetSampler } from './lib/samples';
import CommandPalette from './ui/CommandPalette.vue';
import RollbackDialog from './ui/RollbackDialog.vue';
import ConfirmDialog from './ui/ConfirmDialog.vue';
import TopPrefs from './ui/TopPrefs.vue';
import { ui, savePref } from './lib/ui';
import NavRail from './ui/NavRail.vue';

const route = useRoute();
const router = useRouter();
const cmdk = ref(false);
const capsErr = ref('');
const drawer = ref(false);

// Yerleşim: 'gl' (GL.iNet Flint 4: sol menü) | 'top' (Brovi: üst menü + sol alt menü)
const layout = computed({ get: () => ui.layout, set: (v) => savePref('layout', v) });

const secs = computed(() => visibleSections(app.caps));
const curSec = computed(() => secs.value.find((s) => s.id === route.meta.section) || secs.value[0]);
const curPage = computed(() => curSec.value?.pages.find((p) => p.id === route.meta.page));
const shell = computed(() => !route.meta.public);

// mobilde sayfa değişince çekmeceyi kapat
watch(() => route.path, () => { drawer.value = false; });

async function ensureCaps() {
  if (!session.active || app.caps) return;
  try { capsErr.value = ''; await loadCaps(); }
  catch (e) { if (e.kind !== 'auth') capsErr.value = e.message; }
}
watch(() => session.active, ensureCaps);
onMounted(ensureCaps);
watch(curPage, (p) => { document.title = p ? `${p.label} · ${app.name.hostname || 'OpenWrt'}` : app.name.hostname || 'OpenWrt'; });

function onKey(e) {
  if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === 'k' && shell.value) { e.preventDefault(); cmdk.value = true; }
}
onMounted(() => window.addEventListener('keydown', onKey));
onUnmounted(() => window.removeEventListener('keydown', onKey));

async function doLogout() {
  try { await logout(); } catch (e) { toastErr(e); }
  app.caps = null;
  resetSampler();
  router.push('/login');
}
const firstPath = (s) => (s.pages[0].href ? s.pages[0].href : pathOf(s, s.pages[0]));
</script>

<template>
  <!-- ═══ GL.iNet tarzı: sol menü ═══ -->
  <div v-if="shell && layout === 'gl'" class="gl">
    <div class="gl-scrim" v-if="drawer" @click="drawer = false" />
    <NavRail :secs="secs" :cur="curSec" :cur-page="curPage" />
    <aside class="gl-side" :class="{ open: drawer }">
      <router-link to="/status/overview" class="gl-brand">
        <span class="logo"><Wifi /></span>
        <span><b>{{ app.name.hostname || 'OpenWrt' }}</b></span>
      </router-link>
      <nav class="gl-nav" :aria-label="$t('Ana menü')">
        <div class="gl-tops">
          <router-link v-for="s in secs.filter((x) => x.single && !x.hidden)" :key="s.id" :to="pathOf(s, s.pages[0])" class="gl-link lvl1" :class="{ on: curSec?.id === s.id }">
            <component :is="s.icon" /><span>{{ s.label }}</span>
          </router-link>
        </div>
        <div v-for="s in secs.filter((x) => !x.single)" :key="s.id" class="gl-sec">
          <div class="gl-sec-h">{{ s.label }}</div>
          <ul>
            <li v-for="p in s.pages" :key="p.id">
              <a v-if="p.href" :href="p.href" target="_blank" rel="noopener" class="gl-link"><component :is="p.icon" /><span>{{ p.label }}</span><ExternalLink class="ext" /></a>
              <router-link v-else :to="pathOf(s, p)" class="gl-link" :class="{ on: curSec?.id === s.id && curPage?.id === p.id }"><component :is="p.icon" /><span>{{ p.label }}</span></router-link>
            </li>
          </ul>
        </div>
      </nav>
    </aside>
    <div class="gl-main">
      <header class="gl-top">
        <button class="icon-btn gl-burger" @click="drawer = true" :aria-label="$t('Menü')"><Menu /></button>
        <div class="gl-title"><template v-if="!curSec?.single"><span class="muted">{{ curSec?.label }}</span><ChevronRight /></template><b>{{ curPage?.label }}</b></div>
        <div class="row right">
          <button class="search-btn" @click="cmdk = true" :title="$t('Sayfa ara (Ctrl+K)')"><Search /><span>{{ $t('Ara…') }}</span><kbd>Ctrl K</kbd></button>
          <TopPrefs />
          <button class="icon-btn" :title="$t('Oturumu kapat')" :aria-label="$t('Oturumu kapat')" @click="doLogout"><LogOut /></button>
        </div>
      </header>
      <div class="gl-content">
        <div v-if="capsErr" class="note err" style="margin-bottom:16px"><TriangleAlert /><div>{{ capsErr }}</div></div>
        <div class="gl-card">
          <router-view v-slot="{ Component }"><component :is="Component" :key="route.path" /></router-view>
        </div>
      </div>
    </div>
  </div>

  <!-- ═══ ASUS (ASUSWRT demoui) tarzı: üst şerit + durum satırı, sol menü ("Genel" / "Gelişmiş ayarlar"),
       bölümün sayfaları içerik üstünde sekme; 998 px ortalanmış gövde. Renkler etkin temadan. ═══ -->
  <div v-else-if="shell && layout === 'asus'" class="as">
    <header class="as-banner">
      <div class="as-top as-in">
        <button class="icon-btn as-burger" @click="drawer = true" :aria-label="$t('Menü')"><Menu /></button>
        <router-link to="/status/overview" class="as-brand"><span class="logo"><Wifi /></span><b>{{ app.name.hostname || 'OpenWrt' }}</b></router-link>
        <button class="as-tbtn" @click="doLogout">{{ $t('Oturumu kapat') }}</button>
        <router-link class="as-tbtn" to="/system/reboot">{{ $t('Yeniden Başlat') }}</router-link>
        <TopPrefs class="as-lang" :only="['lang']" full />
      </div>
      <div class="as-status as-in">
        <div class="as-info">
          <span v-if="app.caps?.model">{{ $t('Model') }}: <b>{{ app.caps.model }}</b></span>
          <span v-if="app.caps?.release">{{ $t('Firmware sürümü') }}: <b>{{ typeof app.caps.release === 'string' ? app.caps.release : (app.caps.release.description || app.caps.release.version) }}</b></span>
          <span v-if="app.caps?.ssids?.length">SSID: <b>{{ app.caps.ssids.join('  ') }}</b></span>
        </div>
        <div class="as-sicons">
          <button class="icon-btn" @click="cmdk = true" :aria-label="$t('Sayfa ara (Ctrl+K)')" :title="$t('Sayfa ara (Ctrl+K)')"><Search /></button>
          <TopPrefs :only="['theme', 'layout']" />
        </div>
      </div>
    </header>
    <div class="as-scrim" v-if="drawer" @click="drawer = false" />
    <div class="as-body as-in">
      <aside class="as-menu" :class="{ open: drawer }">
        <nav :aria-label="$t('Ana menü')">
          <div class="as-grp"><div class="as-split">{{ $t('Genel') }}</div>
          <router-link v-for="s in secs.filter((x) => x.single)" :key="s.id" :to="pathOf(s, s.pages[0])" class="as-item" :class="{ on: curSec?.id === s.id }" @click="drawer = false">
            <span class="as-ico"><component :is="s.icon" /></span><span>{{ s.label }}</span>
          </router-link>
          </div>
          <div class="as-grp"><div class="as-split">{{ $t('Gelişmiş ayarlar') }}</div>
          <router-link v-for="s in secs.filter((x) => !x.single)" :key="s.id" :to="firstPath(s)" class="as-item" :class="{ on: curSec?.id === s.id }" @click="drawer = false">
            <span class="as-ico"><component :is="s.icon" /></span><span>{{ s.label }}</span>
          </router-link>
          </div>
        </nav>
      </aside>
      <main class="as-main">
        <nav v-if="curSec && !curSec.single" class="as-tabs" :aria-label="curSec.label">
          <template v-for="p in curSec.pages" :key="p.id">
            <a v-if="p.href" :href="p.href" target="_blank" rel="noopener" class="as-tab">{{ p.label }}<ExternalLink class="ext" /></a>
            <router-link v-else :to="pathOf(curSec, p)" class="as-tab" :class="{ on: curPage?.id === p.id }">{{ p.label }}</router-link>
          </template>
        </nav>
        <div class="as-box" :class="{ tabbed: curSec && !curSec.single }">
          <div v-if="capsErr" class="note err" style="margin-bottom:16px"><TriangleAlert /><div>{{ capsErr }}</div></div>
          <router-view v-slot="{ Component }"><component :is="Component" :key="route.path" /></router-view>
        </div>
      </main>
    </div>
  </div>

  <!-- ═══ Brovi / luci-theme-hx21 tarzı: üst menü ═══ -->
  <template v-else-if="shell">
    <header class="top">
      <router-link to="/status/overview" class="brand" :aria-label="(app.name.hostname || 'OpenWrt') + ' — ' + $t('Genel Bakış')">
        <span class="logo"><Wifi /></span><span>{{ app.name.hostname || 'OpenWrt' }}</span>
      </router-link>
      <nav class="topnav">
        <router-link v-for="s in secs.filter((x) => !x.hidden)" :key="s.id" :to="firstPath(s)" :class="{ on: curSec?.id === s.id }">
          <component :is="s.icon" />{{ s.label }}
        </router-link>
      </nav>
      <button class="search-btn" @click="cmdk = true" :title="$t('Sayfa ara (Ctrl+K)')">
        <Search /><span>{{ $t('Ara…') }}</span><kbd>Ctrl K</kbd>
      </button>
      <TopPrefs />
      <button class="icon-btn" :title="$t('Oturumu kapat')" :aria-label="$t('Oturumu kapat')" @click="doLogout"><LogOut /></button>
    </header>
    <div class="body">
      <aside class="side" v-if="curSec && !curSec.single">
        <div class="side-title">{{ curSec.label }}</div>
        <ul>
          <li v-for="p in curSec.pages" :key="p.id">
            <a v-if="p.href" :href="p.href" target="_blank" rel="noopener"><component :is="p.icon" />{{ p.label }}</a>
            <router-link v-else :to="pathOf(curSec, p)" :class="{ on: curPage?.id === p.id }">
              <component :is="p.icon" />{{ p.label }}
            </router-link>
          </li>
        </ul>
      </aside>
      <main class="main">
        <div class="card-main">
          <div class="crumb"><template v-if="!curSec?.single">{{ curSec?.label }}<ChevronRight /></template><b>{{ curPage?.label }}</b></div>
          <div class="content">
            <div v-if="capsErr" class="note err" style="margin-bottom:16px"><TriangleAlert /><div>{{ capsErr }}</div></div>
            <router-view v-slot="{ Component }"><component :is="Component" :key="route.path" /></router-view>
          </div>
        </div>
      </main>
    </div>
  </template>
  <router-view v-else />

  <CommandPalette v-if="cmdk && shell" :sections="secs" @close="cmdk = false" />
  <RollbackDialog v-if="shell" />
  <ConfirmDialog />
  <div class="toasts">
    <div v-for="t in app.toasts" :key="t.id" class="toast" :class="t.kind">
      <Check v-if="t.kind === 'ok'" /><TriangleAlert v-else /><div>{{ t.text }}</div>
    </div>
  </div>
</template>
