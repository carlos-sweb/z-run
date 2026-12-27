/* global m */
(function () {
  "use strict";

  const { Lang, pages } = window.ZRUN;

  // --- Mount Mithril SPA with async per-locale loading (safe on GitHub Pages) ---
  const root = document.getElementById("app");
  m.route.prefix = "#!";

  function withLang(Page) {
    return {
      onmatch(args) {
        const lang = Lang.isSupported(args.lang) ? args.lang : Lang.detectDefault();
        return Lang.load(lang).then(() => Page);
      },
    };
  }

  Lang.init().then((defaultLang) => {
    m.route(root, `/${defaultLang}`, {
      "/:lang": withLang(pages.HomePage),
      "/:lang/install": withLang(pages.InstallPage),
      "/:lang/docs": pages.DocsRoute,
      "/:lang/docs/:section": pages.DocsRoute,
      "/:lang/compile": withLang(pages.CompilePage),
      "/:lang/releases": withLang(pages.ReleasesPage),
    });
  });
})();
