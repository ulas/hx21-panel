import { t as $t } from './lib/i18n';
import { createApp } from 'vue';
import { createRouter, createWebHashHistory } from 'vue-router';
import App from './App.vue';
import Login from './pages/Login.vue';
import { sections, pathOf } from './menu';
import { session, setExpiredHandler } from './lib/api';
import { toast } from './lib/store';
import './style.css';
import { installTooltips } from './lib/tooltip';
import { installScrollFocus } from './lib/scrollfocus';
installTooltips();
installScrollFocus();

const routes = [
  { path: '/login', component: Login, meta: { public: true } },
  { path: '/', redirect: '/status/overview' },
];
for (const s of sections)
  for (const p of s.pages)
    if (p.load) routes.push({ path: pathOf(s, p), component: p.load, meta: { section: s.id, page: p.id } });
routes.push({ path: '/:any(.*)', redirect: '/status/overview' });

// Adres kısa kalır: 192.168.1.1/#/login gibi; ?lang= ve ?next= gibi parametreler adrese yazılmaz.
// Dil değişiminde bir kez taşınan ?lang= açılışta okunduktan sonra adresten silinir.
if (location.search) history.replaceState(history.state, '', location.pathname + location.hash);
const router = createRouter({ history: createWebHashHistory(), routes });
const NEXT = 'hx21.next';   // girişten sonra dönülecek sayfa (adres yerine oturum deposunda)
const setNext = (p) => { try { sessionStorage.setItem(NEXT, p); } catch { /* */ } };

router.beforeEach((to) => {
  if (!to.meta.public && !session.active) { if (to.path !== '/status/overview') setNext(to.fullPath); return '/login'; }
  if (to.path === '/login' && session.active) return '/status/overview';
});

// Sayfa parçası yüklenemezse (ör. panel güncellendi) sayfayı yenile
router.onError((e) => {
  if (/Failed to fetch dynamically imported module|Importing a module script failed/.test(e.message)) location.reload();
});

setExpiredHandler(() => {
  if (router.currentRoute.value.path !== '/login') {
    toast($t('Oturum süresi doldu, yeniden giriş yapın'), 'err');
    setNext(router.currentRoute.value.fullPath);
    router.push('/login');
  }
});

const app = createApp(App);
app.config.globalProperties.$t = $t;
app.use(router).mount('#app');
