/* global m */
(function () {
  "use strict";

  const { Lang, pages } = window.ZRUN;

  // --- Mount Mithril SPA with /:lang/... routing (safe on GitHub Pages) ---
  const root = document.getElementById("app");
  m.route.prefix = "#!";
  const defaultLang = Lang.detectDefault();

  m.route(root, `/${defaultLang}`, {
    "/:lang": pages.HomePage,
    "/:lang/install": pages.InstallPage,
    "/:lang/docs": pages.DocsRoute,
    "/:lang/docs/:section": pages.DocsRoute,
    "/:lang/compile": pages.CompilePage,
    "/:lang/releases": pages.ReleasesPage,
  });
})();
