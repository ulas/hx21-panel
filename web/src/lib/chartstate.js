// Grafiklerin ortak süre seçimi: router'da saklanır (ui.range), her grafikte aynı
import { ui, savePref } from './ui';

export const chart = {
  get range() { return ui.range; },
  set range(v) { savePref('range', v); },
};
