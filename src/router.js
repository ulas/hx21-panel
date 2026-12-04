import { createRouter, createWebHashHistory } from "vue-router";
import { MENU } from "./data/menu";
import { auth } from "./lib/auth";
import Dashboard from "./pages/Dashboard.vue";
import DeviceList from "./pages/DeviceList.vue";
import Login from "./pages/Login.vue";
import Placeholder from "./pages/Placeholder.vue";

// Yapılmış gerçek sayfalar (diğer yollar yer tutucu):
const PAGES = {
  "/": Dashboard,
  "/status/devices": DeviceList,
};

// Menüdeki her yol için rota üret.
const routes = [{ path: "/", component: Dashboard, meta: { title: "Genel Bakış", group: "status" } }];
for (const g of MENU) {
  for (const it of g.items) {
    if (it.path === "/") continue;
    routes.push({
      path: it.path,
      component: PAGES[it.path] || Placeholder,
      meta: { title: it.label, group: g.id, pkg: it.pkg },
    });
  }
}
routes.push({ path: "/login", component: Login, meta: { public: true } });
routes.push({ path: "/:pathMatch(.*)*", redirect: "/" });

// Router'da /panel/ tabanıyla çakışmamak için hash history (statik servis için en güvenli).
const router = createRouter({ history: createWebHashHistory(), routes });

router.beforeEach((to) => {
  if (to.meta.public) {
    if (auth.in && to.path === "/login") return "/";
    return true;
  }
  if (!auth.in) return { path: "/login", query: { r: to.fullPath } };
  return true;
});

export default router;
