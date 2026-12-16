<script setup>
// Alan tanımından form üretir.
// alan: { key, label, type: text|number|select|bool|list|multi|password|textarea, options:[[değer,etiket]],
//         placeholder, hint, show:(v)=>bool, readonly, min, max }
import { ref } from 'vue';
import { Plus, X } from 'lucide-vue-next';
import Field from './Field.vue';
import Toggle from './Toggle.vue';
import PassInput from './PassInput.vue';

const props = defineProps({ fields: Array, model: Object, uci: Array }); // uci: [config, tür, bölüm?]
const hk = (f) => (props.uci ? `${props.uci[0]}.${props.uci[1]}.${f.key}` : null);
const up = (f) => (props.uci ? `${props.uci[0]}.${props.uci[2] || '@' + props.uci[1] + '[…]'}.${f.key}` : null);
const add = ref({});
const act = ref({});
async function runAction(f) {
  act.value[f.key] = true;
  try { await f.action.run(props.model); } catch (e) { (await import('../lib/store')).toastErr(e); } finally { act.value[f.key] = false; }
}
const opts = (f) => (typeof f.options === 'function' ? f.options(props.model) : f.options) || [];
function pushItem(f) {
  const t = (add.value[f.key] || '').trim();
  if (!t) return;
  props.model[f.key] = [...(props.model[f.key] || []), ...t.split(/[\s,]+/).filter(Boolean)];
  add.value[f.key] = '';
}
function toggleMulti(f, val) {
  const cur = props.model[f.key] || [];
  props.model[f.key] = cur.includes(val) ? cur.filter((x) => x !== val) : [...cur, val];
}
</script>

<template>
  <div class="form">
    <template v-for="f in fields" :key="f.key">
      <Field v-if="!f.show || f.show(model)" :label="f.label" :hint="f.hint" :help="f.help" :help-key="hk(f)" :uci="up(f)">
        <Toggle v-if="f.type === 'bool'" v-model="model[f.key]" :label="f.label" :disabled="f.readonly" />
        <select v-else-if="f.type === 'select'" class="inp" v-model="model[f.key]" :disabled="f.readonly">
          <option v-if="!model[f.key] && !opts(f).some((o) => o[0] === '')" value="">{{ $t('Varsayılan') }}</option>
          <option v-for="o in opts(f)" :key="o[0]" :value="o[0]">{{ o[1] }}</option>
          <option v-if="model[f.key] && !opts(f).some((o) => o[0] === model[f.key])" :value="model[f.key]">{{ model[f.key] }}</option>
        </select>
        <PassInput v-else-if="f.type === 'password'" v-model="model[f.key]" :placeholder="f.placeholder" />
        <textarea v-else-if="f.type === 'textarea'" class="inp mono" rows="4" v-model="model[f.key]" :placeholder="f.placeholder" />
        <div v-else-if="f.type === 'multi'" class="row wrap">
          <label v-for="o in opts(f)" :key="o[0]" class="chk"><input type="checkbox" :checked="(model[f.key] || []).includes(o[0])" @change="toggleMulti(f, o[0])" />{{ o[1] }}</label>
        </div>
        <div v-else-if="f.type === 'list'">
          <div class="row wrap" style="gap:6px;margin-bottom:6px" v-if="(model[f.key] || []).length">
            <span v-for="(x, i) in model[f.key]" :key="i" class="badge" style="font-weight:500">{{ x }}
              <button type="button" class="icon-btn" style="width:18px;height:18px" :aria-label="x + ' ' + $t('kaldır') + ''" @click="model[f.key] = model[f.key].filter((_, j) => j !== i)"><X style="width:12px;height:12px" /></button>
            </span>
          </div>
          <div class="inp-group">
            <input class="inp" v-model="add[f.key]" :list="f.datalist ? 'dl-' + f.key : null" :placeholder="f.placeholder || $t('Ekle')" @keydown.enter.prevent="pushItem(f)" :aria-label="f.label + ' ekle'" />
            <button type="button" class="icon-btn" @click="pushItem(f)" :aria-label="$t('Ekle')"><Plus /></button>
          </div>
          <datalist v-if="f.datalist" :id="'dl-' + f.key"><option v-for="d in f.datalist(model)" :key="d" :value="d" /></datalist>
        </div>
        <template v-else>
          <div v-if="f.action" class="inp-group">
            <input class="inp" :class="{ mono: f.mono }" type="text" v-model="model[f.key]" :placeholder="f.placeholder" :disabled="f.readonly" :aria-label="f.label" spellcheck="false" />
            <button type="button" class="btn btn-soft btn-sm" :disabled="act[f.key]" @click="runAction(f)"><span v-if="act[f.key]" class="spin" />{{ f.action.label }}</button>
          </div>
          <input v-else class="inp" :class="{ mono: f.mono }" :type="f.type === 'number' ? 'number' : 'text'" v-model="model[f.key]" :placeholder="f.placeholder" :min="f.min" :max="f.max"
            :disabled="f.readonly" :list="f.datalist ? 'dl-' + f.key : null" :style="f.type === 'number' ? 'max-width:180px' : ''" />
          <datalist v-if="f.datalist" :id="'dl-' + f.key"><option v-for="d in f.datalist(model)" :key="d" :value="d" /></datalist>
        </template>
      </Field>
    </template>
  </div>
</template>
