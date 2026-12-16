<script setup>
// Üst çubukta hızlı seçim: dil (TR/EN), tema ve düzen. Router'a kaydedilir.
import { onMounted, onUnmounted, ref } from 'vue';
import { Languages, Palette, Check, LayoutTemplate, PanelLeft, PanelTop, PanelsTopLeft, ChevronDown } from 'lucide-vue-next';
import { hx } from '../lib/api';
import { toastErr } from '../lib/store';
import { ui, setUi, THEMES, LANGS, LAYOUTS } from '../lib/ui';
// only: gösterilecek seçimler (ASUS düzeni dili başlıkta, tema/düzeni durum satırında ayrı gösterir); full: dil düğmesinde dilin adı + ok
const props = defineProps({ only: { type: Array, default: () => ['lang', 'theme', 'layout'] }, full: Boolean });
const LICON = { gl: PanelLeft, top: PanelTop, asus: PanelsTopLeft };
import { t } from '../lib/i18n';

const open = ref(''), root = ref(null);
// örnek renkler: menü, zemin, vurgu (GL firmware belirteçleri / TailAdmin paleti)
const SW = { default: ['#141427', '#EBEBF0', '#5272F7'], dark: ['#141427', '#000000', '#4665DE'], classic: ['#3C3C3D', '#D2D2D6', '#02B6D2'],
  tailadmin: ['#FFFFFF', '#F9FAFB', '#465FFF'], 'tailadmin-dark': ['#101828', '#171F2E', '#465FFF'], auto: ['#141427', '#000000', '#5272F7'] };
async function set(k, v) {
  open.value = '';
  const prev = { theme: ui.theme, lang: ui.lang, layout: ui.layout };
  if (k === 'theme' || k === 'layout') setUi({ [k]: v }, { reloadOnLang: false });
  try { setUi(await hx('ui_set', { [k]: v })); }
  catch (e) { setUi(prev, { reloadOnLang: false }); toastErr(e); }
}
const close = (e) => { if (root.value && !root.value.contains(e.target)) open.value = ''; };
const esc = (e) => { if (e.key === 'Escape') open.value = ''; };
onMounted(() => { document.addEventListener('mousedown', close); document.addEventListener('keydown', esc); });
onUnmounted(() => { document.removeEventListener('mousedown', close); document.removeEventListener('keydown', esc); });
</script>

<template>
  <div class="prefs" ref="root">
    <div class="pref" v-if="only.includes('lang')">
      <button v-if="full" class="pref-full" :aria-expanded="open === 'lang'" :aria-label="t('Dil')" @click="open = open === 'lang' ? '' : 'lang'">
        <span class="grow">{{ LANGS.find((l) => l[0] === ui.lang)?.[1] }}</span><ChevronDown />
      </button>
      <button v-else class="icon-btn pref-btn" :aria-expanded="open === 'lang'" :aria-label="t('Dil')" :title="t('Dil')" @click="open = open === 'lang' ? '' : 'lang'">
        <Languages /><span>{{ ui.lang.toUpperCase() }}</span>
      </button>
      <div v-if="open === 'lang'" class="pref-menu" role="menu">
        <button v-for="l in LANGS" :key="l[0]" role="menuitemradio" :aria-checked="ui.lang === l[0]" @click="set('lang', l[0])">
          <span class="grow">{{ l[1] }}</span><Check v-if="ui.lang === l[0]" />
        </button>
      </div>
    </div>
    <div class="pref" v-if="only.includes('theme')">
      <button class="icon-btn" :aria-expanded="open === 'theme'" :aria-label="t('Tema')" :title="t('Tema')" @click="open = open === 'theme' ? '' : 'theme'"><Palette /></button>
      <div v-if="open === 'theme'" class="pref-menu" role="menu">
        <button v-for="th in THEMES" :key="th[0]" role="menuitemradio" :aria-checked="ui.theme === th[0]" @click="set('theme', th[0])">
          <span class="sw"><i v-for="c in SW[th[0]]" :key="c" :style="{ background: c }" /></span>
          <span class="grow">{{ t(th[1]) }}</span><Check v-if="ui.theme === th[0]" />
        </button>
      </div>
    </div>
    <div class="pref" v-if="only.includes('layout')">
      <button class="icon-btn" :aria-expanded="open === 'layout'" :aria-label="t('Düzen')" :title="t('Düzen')" @click="open = open === 'layout' ? '' : 'layout'"><LayoutTemplate /></button>
      <div v-if="open === 'layout'" class="pref-menu pref-icons" role="menu">
        <!-- düzen seçimi yalnız ikonla; ad, ipucu (title) ve ekran okuyucu etiketi olarak kalır -->
        <button v-for="l in LAYOUTS" :key="l[0]" role="menuitemradio" :aria-checked="ui.layout === l[0]" :aria-label="t(l[1])" :title="t(l[1])" @click="set('layout', l[0])">
          <component :is="LICON[l[0]]" class="lico" />
        </button>
      </div>
    </div>
  </div>
</template>

<style>
.prefs { display: flex; gap: 2px; }
.pref { position: relative; }
.icon-btn.pref-btn { width: auto; padding: 0 8px; gap: 4px; display: flex; align-items: center; font-weight: 600; font-size: 12.5px; }
.pref-menu { position: absolute; right: 0; top: calc(100% + 6px); z-index: 60; min-width: 190px; white-space: nowrap; padding: 6px; background: var(--surface); border: 1px solid var(--border);
  border-radius: 10px; box-shadow: 0 10px 30px rgb(0 0 0 / .18); }
.pref-menu button { width: 100%; display: flex; align-items: center; gap: 10px; padding: 8px 10px; border: 0; background: transparent; border-radius: 7px;
  color: var(--ink); cursor: pointer; text-align: left; font-weight: 500; }
.pref-menu button:hover, .pref-menu button:focus-visible { background: var(--accent); outline: none; }
.pref-menu button[aria-checked="true"] { font-weight: 650; color: var(--sage-strong); }
.pref-menu .sw { display: inline-flex; border-radius: 5px; overflow: hidden; border: 1px solid var(--border); flex: none; }
.pref-menu .sw i { width: 10px; height: 16px; display: block; }
.pref-menu .lico { width: 18px; height: 18px; flex: none; color: var(--muted-fg); }
.pref-menu.pref-icons { display: flex; gap: 4px; min-width: 0; }
.pref-icons button { width: 42px; height: 42px; padding: 0; justify-content: center; }
.pref-icons .lico { width: 22px; height: 22px; }
.pref-icons button[aria-checked="true"] { background: var(--accent); box-shadow: inset 0 0 0 2px var(--sage); }
.pref-icons button[aria-checked="true"] .lico { color: var(--sage-strong); }
</style>
