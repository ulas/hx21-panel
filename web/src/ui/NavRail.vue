<script setup>
// GL.iNet daraltılmış menüsü gibi: dar ikon çubuğu; grubun üzerine gelince (ya da tıklayınca)
// sayfaları yanda açılır panelde listelenir. Her ekranda sığar.
import { onMounted, onUnmounted, ref } from 'vue';
import { useRoute } from 'vue-router';
import { Wifi, ExternalLink } from 'lucide-vue-next';
import { pathOf } from '../menu';
import { app } from '../lib/store';

const props = defineProps({ secs: Array, cur: Object, curPage: Object });
const route = useRoute();
const open = ref(null), top = ref(0), root = ref(null);
let timer = null, openedAt = 0;

function show(s, el) {
  clearTimeout(timer);
  if (s.single) { open.value = null; return; }
  const r = el.getBoundingClientRect();
  if (open.value !== s.id) openedAt = Date.now();
  open.value = s.id;
  // paneli ekrandan taşırmadan grup simgesinin hizasına koy
  requestAnimationFrame(() => {
    const fly = root.value?.querySelector('.rail-fly');
    const h = fly ? fly.offsetHeight : 0;
    top.value = Math.max(8, Math.min(r.top - 6, window.innerHeight - h - 8));
  });
}
const hideSoon = () => { clearTimeout(timer); timer = setTimeout(() => { open.value = null; }, 180); };
const keep = () => clearTimeout(timer);
// fareyle zaten açıldıysa tıklama kapatmasın (dokunmatikte tıklama aç/kapa yapar)
function toggle(s, e) { if (open.value === s.id && Date.now() - openedAt > 600) open.value = null; else show(s, e.currentTarget); }
const outside = (e) => { if (root.value && !root.value.contains(e.target)) open.value = null; };
const esc = (e) => { if (e.key === 'Escape') open.value = null; };
onMounted(() => { document.addEventListener('mousedown', outside); document.addEventListener('keydown', esc); });
onUnmounted(() => { document.removeEventListener('mousedown', outside); document.removeEventListener('keydown', esc); clearTimeout(timer); });
// sayfa değişince paneli kapat
import { watch } from 'vue';
watch(() => route.path, () => { open.value = null; });
</script>

<template>
  <nav class="rail" ref="root" :aria-label="$t('Ana menü')">
    <router-link to="/status/overview" class="rail-brand" :class="{ on: cur?.id === 'home' }" :title="$t('Genel Bakış')" :aria-label="$t('Genel Bakış')">
      <span class="logo"><Wifi /></span><span class="rail-host">{{ app.name.hostname || 'OpenWrt' }}</span>
    </router-link>
    <div class="rail-items">
      <template v-for="s in secs.filter((x) => !x.hidden)" :key="s.id">
        <router-link v-if="s.single" :to="pathOf(s, s.pages[0])" class="rail-item" :class="{ on: cur?.id === s.id }"
          @mouseenter="open = null">
          <component :is="s.icon" /><span>{{ s.label }}</span>
        </router-link>
        <button v-else type="button" class="rail-item" :class="{ on: cur?.id === s.id, hot: open === s.id }"
          :aria-expanded="open === s.id" aria-haspopup="menu"
          @mouseenter="show(s, $event.currentTarget)" @mouseleave="hideSoon" @click="toggle(s, $event)">
          <component :is="s.icon" /><span>{{ s.label }}</span>
        </button>
      </template>
    </div>
    <div v-for="s in secs.filter((x) => !x.single && open === x.id)" :key="'f' + s.id" class="rail-fly" role="menu"
      :style="{ top: top + 'px' }" @mouseenter="keep" @mouseleave="hideSoon">
      <div class="rail-fly-h">{{ s.label }}</div>
      <template v-for="p in s.pages" :key="p.id">
        <a v-if="p.href" :href="p.href" target="_blank" rel="noopener" class="rail-link" role="menuitem"><component :is="p.icon" /><span>{{ p.label }}</span><ExternalLink class="ext" /></a>
        <router-link v-else :to="pathOf(s, p)" class="rail-link" role="menuitem" :class="{ on: cur?.id === s.id && curPage?.id === p.id }">
          <component :is="p.icon" /><span>{{ p.label }}</span>
        </router-link>
      </template>
    </div>
  </nav>
</template>

<style>
.rail { width: 88px; flex-shrink: 0; background: var(--menu-bg); border-right: 1px solid var(--menu-border); display: flex; flex-direction: column; align-items: stretch; position: relative; z-index: 40; }
.rail-brand { display: flex; flex-direction: column; align-items: center; gap: 4px; padding: 12px 6px 10px; border-bottom: 1px solid var(--menu-border); color: var(--menu-strong); }
.rail-brand:hover { text-decoration: none; background: var(--menu-hover); }
.rail-brand.on { background: var(--menu-active-bg); }
.rail-brand.on .rail-host { color: var(--menu-active); }
.rail-brand .logo { background: var(--logo-bg); }
.rail-host { max-width: 76px; font-size: 11.5px; font-weight: 650; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; color: var(--menu-strong); }
.rail-items { flex: 1; display: flex; flex-direction: column; gap: 2px; padding: 8px 6px; overflow-y: auto; scrollbar-width: none; }
.rail-item { display: flex; flex-direction: column; align-items: center; gap: 4px; padding: 9px 2px 8px; border: 0; border-radius: 10px; background: transparent;
  color: var(--menu-fg); font: 600 11.5px/1.15 var(--font); text-align: center; cursor: pointer; }
.rail-item svg.lucide { width: 21px; height: 21px; color: var(--menu-icon); }
.rail-item:hover, .rail-item.hot, .rail-item:focus-visible { background: var(--menu-hover); color: var(--menu-hover-fg); text-decoration: none; outline: none; }
.rail-item:hover svg.lucide, .rail-item.hot svg.lucide { color: var(--menu-hover-fg); }
.rail-item.on { background: var(--menu-active-bg); color: var(--menu-active); }
.rail-item.on svg.lucide { color: var(--menu-active); }
.rail-fly { position: fixed; left: 88px; min-width: 230px; max-height: calc(100vh - 16px); overflow-y: auto; padding: 8px; margin-left: 6px;
  background: var(--menu-bg); border: 1px solid var(--menu-border); border-radius: 12px; box-shadow: 0 14px 40px rgb(0 0 0 / .35); scrollbar-color: var(--scroll) transparent; }
.rail-fly::before { content: ''; position: absolute; left: -12px; top: 0; width: 12px; height: 100%; } /* fare geçişi için köprü */
.rail-fly-h { padding: 6px 10px 8px; font-size: 11.5px; font-weight: 700; letter-spacing: .06em; text-transform: uppercase; color: var(--menu-sec); }
.rail-link { display: flex; align-items: center; gap: 10px; padding: 8px 10px; border-radius: 8px; color: var(--menu-fg); font-weight: 500; }
.rail-link svg.lucide { width: 17px; height: 17px; color: var(--menu-icon); }
.rail-link:hover, .rail-link:focus-visible { background: var(--menu-hover); color: var(--menu-hover-fg); text-decoration: none; outline: none; }
.rail-link.on { background: var(--menu-active-bg); color: var(--menu-active); font-weight: 650; }
.rail-link.on svg.lucide { color: var(--menu-active); }
.rail-link .ext { width: 13px !important; height: 13px !important; margin-left: auto; }
</style>
