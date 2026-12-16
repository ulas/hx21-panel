// Yatay kaydırılan tablolar (dar ekranda .tbl-wrap) klavyeyle de kaydırılabilsin (WCAG 2.1.1, axe: scrollable-region-focusable):
// taşan kutuya tabindex=0 + role=region + ad verilir; taşma bitince geri alınır.
import { t as $t } from './i18n';

const SEL = '.tbl-wrap';
function label(el) {
  const h = el.closest('.card, .panel, section')?.querySelector('h2, h3') || document.querySelector('main h1, .as-box h1, h1');
  return h?.textContent?.trim() || $t('Kaydırılabilir tablo');
}
function scan() {
  for (const el of document.querySelectorAll(SEL)) {
    const over = el.scrollWidth > el.clientWidth + 1 || el.scrollHeight > el.clientHeight + 1;
    if (over && !el.hasAttribute('tabindex')) {
      el.setAttribute('tabindex', '0'); el.setAttribute('role', 'region'); el.setAttribute('aria-label', label(el)); el.dataset.sf = '1';
    } else if (!over && el.dataset.sf) {
      el.removeAttribute('tabindex'); el.removeAttribute('role'); el.removeAttribute('aria-label'); delete el.dataset.sf;
    }
  }
}
let queued = false;
const later = () => { if (!queued) { queued = true; requestAnimationFrame(() => { queued = false; scan(); }); } };
export function installScrollFocus() {
  new MutationObserver(later).observe(document.body, { childList: true, subtree: true, characterData: true });
  addEventListener('resize', later);
}
