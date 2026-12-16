<script setup>
import { computed, nextTick, onMounted, ref } from 'vue';
import { useRouter } from 'vue-router';
import { pathOf } from '../menu';
const props = defineProps({ sections: Array });
const emit = defineEmits(['close']);
const router = useRouter();
const q = ref(''), sel = ref(0), inp = ref(null);
const norm = (s) => s.toLocaleLowerCase('tr').normalize('NFD').replace(/[̀-ͯ]/g, '').replace(/ı/g, 'i');
const items = computed(() => props.sections.flatMap((s) => s.pages.map((p) => ({ s, p, text: `${s.label} › ${p.label}` })))
  .filter((x) => !q.value || norm(x.text).includes(norm(q.value))));
function go(x) {
  if (!x) return;
  if (x.p.href) window.open(x.p.href, '_blank'); else router.push(pathOf(x.s, x.p));
  emit('close');
}
function key(e) {
  if (e.key === 'ArrowDown') { sel.value = Math.min(sel.value + 1, items.value.length - 1); e.preventDefault(); }
  else if (e.key === 'ArrowUp') { sel.value = Math.max(sel.value - 1, 0); e.preventDefault(); }
  else if (e.key === 'Enter') go(items.value[sel.value]);
  else if (e.key === 'Escape') emit('close');
  else sel.value = 0;
}
onMounted(() => nextTick(() => inp.value?.focus()));
</script>
<template>
  <div class="overlay" @mousedown.self="emit('close')">
    <div class="modal cmdk">
      <input ref="inp" v-model="q" :placeholder="$t('Sayfa ara… (ör. wifi, port, parola)')" @keydown="key" />
      <ul>
        <li v-for="(x, i) in items" :key="x.text">
          <a href="#" :class="{ sel: i === sel }" @click.prevent="go(x)" @mousemove="sel = i"><component :is="x.p.icon" />{{ x.text }}</a>
        </li>
        <li v-if="!items.length" class="empty">{{ $t('Sonuç yok') }}</li>
      </ul>
    </div>
  </div>
</template>
