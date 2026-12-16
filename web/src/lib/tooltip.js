// Tüm panelde biçimli ipucu: `title` ya da `data-tip` taşıyan her öğe için
// fareyle üzerine gelince / klavyeyle odaklanınca koyu bir balon gösterir.
// Tarayıcının gecikmeli, sade `title` kutusunun yerini alır.
let bubble = null, cur = null, timer = null;

function el() {
  if (!bubble) {
    bubble = document.createElement('div');
    bubble.className = 'xtip';
    bubble.setAttribute('role', 'tooltip');
    bubble.id = 'xtip';
    document.body.appendChild(bubble);
  }
  return bubble;
}

function textOf(t) {
  // title'ı data-tip'e taşı (yerel kutu çıkmasın); ekran okuyucu için aria-label korunur
  if (t.hasAttribute('title')) {
    const v = t.getAttribute('title');
    t.removeAttribute('title');
    if (v) { t.dataset.tip = v; if (!t.getAttribute('aria-label') && !t.textContent.trim()) t.setAttribute('aria-label', v); }
  }
  return t.dataset.tip || '';
}

function show(t) {
  const txt = textOf(t);
  if (!txt || t.getAttribute('aria-expanded') === 'true') return;   // açtığı menünün üstünü örtmesin
  const b = el();
  // çok satırlıysa ilk satır başlık şeridi olur; "Ad: değer" satırları iki sütun
  b.textContent = '';
  const lines = txt.split('\n');
  const rich = t.dataset.tipRich !== undefined && lines.length > 1;
  b.classList.toggle('rich', rich);
  if (!rich) b.textContent = txt;
  else {
    const h = document.createElement('div'); h.className = 'xt-h'; h.textContent = lines[0]; b.appendChild(h);
    const body = document.createElement('div'); body.className = 'xt-b';
    for (const l of lines.slice(1)) {
      if (!l.trim()) continue;
      const row = document.createElement('div'); row.className = 'xt-r';
      const i = l.indexOf(': ');
      if (i > 0) {
        const k = document.createElement('span'); k.textContent = l.slice(0, i);
        const v = document.createElement('b'); v.textContent = l.slice(i + 2);
        row.append(k, v);
      } else row.textContent = l;
      body.appendChild(row);
    }
    b.appendChild(body);
  }
  b.style.display = 'block';
  b.style.left = '0px'; b.style.top = '0px';
  const r = t.getBoundingClientRect(), w = b.offsetWidth, h = b.offsetHeight;
  let x, y, below = false;
  b.classList.remove('side');
  if (rich && t.dataset.tipPos === 'below') {
    // bitişik öğeleri (ör. port soketleri) örtmesin: altta, ortalı
    x = Math.max(8, Math.min(r.left + r.width / 2 - w / 2, window.innerWidth - w - 8));
    y = r.bottom + 10;
    if (y + h > window.innerHeight - 8) y = Math.max(8, r.top - h - 10);
    below = y > r.top;
  } else if (rich) {
    // ayrıntı kartı: öğenin yanında (sağda, sığmazsa solda), ekrandan taşmadan
    b.classList.add('side');
    x = r.right + 10;
    if (x + w > window.innerWidth - 8) x = r.left - w - 10;
    x = Math.max(8, x);
    y = Math.max(8, Math.min(r.top - 4, window.innerHeight - h - 8));
  } else {
    x = Math.max(8, Math.min(r.left + r.width / 2 - w / 2, window.innerWidth - w - 8));
    y = r.top - h - 8;
    if (y < 8) { y = r.bottom + 8; below = true; }
  }
  b.style.left = `${x + window.scrollX}px`;
  b.style.top = `${y + window.scrollY}px`;
  b.classList.toggle('below', below);
  t.setAttribute('aria-describedby', 'xtip');
  cur = t;
}
function hide() {
  clearTimeout(timer);
  if (bubble) bubble.style.display = 'none';
  if (cur) cur.removeAttribute('aria-describedby');
  cur = null;
}
const target = (e) => e.target.closest?.('[title], [data-tip]');

export function installTooltips() {
  document.addEventListener('mouseover', (e) => {
    const t = target(e);
    if (t === cur) return;
    hide();
    if (t) { textOf(t); timer = setTimeout(() => show(t), 250); }
  });
  document.addEventListener('focusin', (e) => { const t = target(e); hide(); if (t) show(t); });
  document.addEventListener('focusout', hide);
  document.addEventListener('scroll', hide, true);
  document.addEventListener('keydown', (e) => { if (e.key === 'Escape') hide(); });
  document.addEventListener('mousedown', hide);
  // menü açan düğmeye tıklanınca (odakla yeniden çıkan) ipucu menünün üstünde kalmasın
  document.addEventListener('click', () => requestAnimationFrame(() => { if (cur?.getAttribute('aria-expanded') === 'true') hide(); }));
}
