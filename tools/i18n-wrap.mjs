// Türkçe kaynak metinleri $t() çağrısına sarar.
//   node tools/i18n-wrap.mjs collect   → aday metinleri listeler (i18n/keys.json)
//   node tools/i18n-wrap.mjs write     → yalnız sözlükte (i18n/en.json) olanları sarar
import fs from 'node:fs';
import path from 'node:path';
import { createRequire } from 'node:module';
const require = createRequire(path.resolve('web/package.json'));
const { parse: sfcParse } = require('@vue/compiler-sfc');
const babel = require('@babel/parser');
const MagicString = require('magic-string');

const SRC = path.resolve('web/src');
const mode = process.argv[2];
const EN = JSON.parse(fs.readFileSync(path.join(SRC, 'i18n/en.json'), 'utf8'));
const found = new Map();
const LETTER = /[A-Za-zÇĞİÖŞÜçğıöşü]/;
const ATTRS = new Set(['label', 'placeholder', 'title', 'hint', 'help', 'aria-label', 'text', 'ok-text', 'noun', 'data-tip', 'description']);
const SKIP_FN = new Set(['hx', 'rpc', 'getCfg', 'import', 'require', 'querySelector', 'querySelectorAll', 'getItem', 'setItem', 'addEventListener',
  'removeEventListener', 'createElement', 'startsWith', 'endsWith', 'includes', 'split', 'join', 'test', 'match', 'replace', 'closest', 'getPropertyValue', 'toLocaleString', 'toLocaleTimeString', 'Intl']);

function cand(s) {
  if (!s || !LETTER.test(s)) return false;
  const x = s.trim();
  if (x.length < 2) return false;
  if (/^[a-z0-9_.\-\/:@*$#]+$/.test(x)) return false;        // tanımlayıcı / yol
  if (/^(https?:|\/|#|\.|var\(|M\d)/.test(x)) return false;
  if (/[;{}]|\d+px|^[a-z-]+:\s/.test(x)) return false;          // css
  return true;
}
const note = (k, f) => { if (!found.has(k)) found.set(k, new Set()); found.get(k).add(path.relative(SRC, f)); };
const q = (s) => "'" + s.replace(/\\/g, '\\\\').replace(/'/g, "\\'").replace(/\n/g, '\\n') + "'";

// Bir JS kaynağındaki literal'leri sar. base: dosyadaki başlangıç konumu.
function wrapJs(code, ms, base, file, { expr = false } = {}) {
  let ast;
  const opts = { sourceType: 'module', plugins: [], errorRecovery: false, allowReturnOutsideFunction: true };
  try { ast = expr ? babel.parseExpression(code, opts) : babel.parse(code, opts); }
  catch { try { ast = babel.parse(code, opts); } catch { return; } }
  const visit = (n, parent, key) => {
    if (!n || typeof n.type !== 'string') return;
    if (n.type === 'ImportDeclaration' || n.type === 'ExportAllDeclaration') return;
    if (n.type === 'CallExpression') {
      const c = n.callee;
      const name = c.type === 'Identifier' ? c.name : c.type === 'MemberExpression' && !c.computed ? c.property.name : '';
      if (name === '$t' || name === 't') { n.arguments.slice(1).forEach((x) => visit(x, n, 'arguments')); return; }
      if (SKIP_FN.has(name)) { visit(c, n, 'callee'); return; }
    }
    if (n.type === 'StringLiteral') {
      if (parent && ((parent.type === 'ObjectProperty' || parent.type === 'ObjectMethod') && key === 'key')) return;
      if (parent && parent.type === 'BinaryExpression' && /^[!=]==?$/.test(parent.operator)) return;
      if (parent && parent.type === 'MemberExpression' && key === 'property') return;
      if (parent && parent.type === 'SwitchCase') return;
      const v = n.value;
      if (!cand(v)) return;
      const k = v.trim();
      note(k, file);
      if (mode === 'write' && EN[k] != null) {
        const lead = v.slice(0, v.length - v.trimStart().length), trail = v.slice(v.trimEnd().length);
        const r = `$t(${q(k)})`;
        ms.overwrite(base + n.start, base + n.end, lead || trail ? `${q(lead)} + ${r} + ${q(trail)}` : r);
      }
      return;
    }
    if (n.type === 'TemplateLiteral') {
      if (parent && parent.type === 'TaggedTemplateExpression') return;
      const k = n.quasis.map((x, i) => x.value.cooked + (i < n.expressions.length ? `{${i}}` : '')).join('');
      if (cand(k.replace(/\{\d\}/g, ''))) {
        const kk = k.trim();
        note(kk, file);
        if (mode === 'write' && EN[kk] != null && k === kk) {
          const args = n.expressions.map((e) => code.slice(e.start, e.end));
          ms.overwrite(base + n.start, base + n.end, `$t(${[q(kk), ...args].join(', ')})`);
          return;
        }
      }
      for (const e of n.expressions) visit(e, n, 'expressions');
      return;
    }
    for (const k of Object.keys(n)) {
      if (k === 'loc' || k === 'start' || k === 'end' || k === 'extra' || k === 'leadingComments' || k === 'trailingComments') continue;
      const v = n[k];
      if (Array.isArray(v)) v.forEach((c) => visit(c, n, k));
      else if (v && typeof v.type === 'string') visit(v, n, k);
    }
  };
  visit(ast.program || ast, null, null);
}

function walkTpl(node, ms, file) {
  for (const c of node.children || []) {
    if (c.type === 1) { // eleman
      if (c.tag === 'style' || c.tag === 'script' || c.tag === 'code') continue;
      for (const p of c.props) {
        if (p.type === 6 && p.value && ATTRS.has(p.name)) {
          const v = p.value.content;
          if (cand(v)) {
            note(v.trim(), file);
            if (mode === 'write' && EN[v.trim()] != null) ms.overwrite(p.loc.start.offset, p.loc.end.offset, `:${p.name}="$t(${q(v.trim()).replace(/"/g, '&quot;')})"`);
          }
        } else if (p.type === 7 && p.exp && p.exp.loc) {
          if (p.name === 'for') {
            const src = p.exp.loc.source, m = /^(.*?\s+(?:in|of)\s+)([\s\S]*)$/.exec(src);
            if (m) wrapJs(m[2], ms, p.exp.loc.start.offset + m[1].length, file, { expr: true });
          } else if (p.name !== 'slot' && p.name !== 'model') {
            wrapJs(p.exp.loc.source, ms, p.exp.loc.start.offset, file, { expr: p.name !== 'on' });
          }
        }
      }
      walkTpl(c, ms, file);
    } else if (c.type === 2) { // metin
      const raw = c.loc.source, v = raw.trim();
      if (cand(v) && !/^[—·↓↑…%]+$/.test(v)) {
        note(v, file);
        if (mode === 'write' && EN[v] != null) {
          const lead = raw.slice(0, raw.length - raw.trimStart().length), trail = raw.slice(raw.trimEnd().length);
          ms.overwrite(c.loc.start.offset, c.loc.end.offset, `${lead}{{ $t(${q(v)}) }}${trail}`);
        }
      }
    } else if (c.type === 5) { // {{ }}
      wrapJs(c.content.loc.source, ms, c.content.loc.start.offset, file, { expr: true });
    }
  }
}

function files(d) { return fs.readdirSync(d, { withFileTypes: true }).flatMap((e) => e.isDirectory() ? files(path.join(d, e.name)) : [path.join(d, e.name)]); }
const SKIPF = new Set(['lib/i18n.js', 'lib/countries.js', 'lib/tooltip.js']);
for (const f of files(SRC)) {
  const rel = path.relative(SRC, f);
  if (SKIPF.has(rel) || rel.startsWith('i18n/')) continue;
  if (!/\.(vue|js)$/.test(f)) continue;
  const src = fs.readFileSync(f, 'utf8');
  const ms = new MagicString(src);
  let needImport = false;
  if (f.endsWith('.vue')) {
    const { descriptor } = sfcParse(src, { filename: f });
    if (descriptor.template?.ast) walkTpl(descriptor.template.ast, ms, f);
    for (const s of [descriptor.script, descriptor.scriptSetup].filter(Boolean)) {
      const before = ms.toString();
      wrapJs(s.content, ms, s.loc.start.offset, f);
      if (ms.toString() !== before && /\$t\(/.test(ms.toString().slice(s.loc.start.offset))) needImport = true;
    }
    if (mode === 'write') {
      let out = ms.toString();
      const sc = descriptor.scriptSetup || descriptor.script;
      if (needImport || /\$t\(/.test(out.slice(sc ? sc.loc.start.offset : 0, sc ? sc.loc.end.offset : 0))) {
        if (sc && !/import \{ t as \$t \}/.test(out)) {
          const imp = rel.startsWith('pages/') || rel.startsWith('ui/') || rel.startsWith('lib/') ? '../lib/i18n' : './lib/i18n';
          out = out.replace(/(<script[^>]*>\n)/, `$1import { t as $t } from '${imp}';\n`);
        }
      }
      if (out !== src) fs.writeFileSync(f, out);
    }
  } else {
    wrapJs(src, ms, 0, f);
    let out = ms.toString();
    if (mode === 'write' && out !== src) {
      if (!/import \{ t as \$t \}/.test(out)) {
        const imp = rel.startsWith('lib/') ? './i18n' : './lib/i18n';
        out = `import { t as $t } from '${imp}';\n` + out;
      }
      fs.writeFileSync(f, out);
    }
  }
}
if (mode === 'collect') {
  const o = {};
  for (const [k, v] of [...found.entries()].sort((a, b) => a[0].localeCompare(b[0], 'tr'))) o[k] = [...v].join(' ');
  fs.writeFileSync(path.join(SRC, 'i18n/keys.json'), JSON.stringify(o, null, 1));
  console.log(found.size, 'aday');
}
