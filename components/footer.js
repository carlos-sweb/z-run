/* global m, ZRUN_DATA */
(function () {
  "use strict";

  const D = window.ZRUN_DATA;
  const { Lang, Icon } = window.ZRUN;

  const Footer = {
    view() {
      const t = Lang.t();
      return m("footer", { class: "border-t border-[#262A36] mt-20 py-10 text-sm text-[#949BA8]" }, [
        m("div", { class: "max-w-6xl mx-auto px-4 sm:px-6 flex flex-col sm:flex-row items-center justify-between gap-4" }, [
          m("div", { class: "flex items-center gap-2" }, [
            m("span", { class: "font-display font-bold text-[#F4F5F7]" }, "z-run"),
            m("span", { class: "font-mono text-xs text-[#F5A623]" }, D.tag),
            m("span", t.footer.tagline),
          ]),
          m("div", { class: "flex items-center gap-5 text-xs sm:text-sm" }, [
            m(m.route.Link, { href: Lang.path("/install"), class: "hover:text-[#F4F5F7]" }, t.nav.install),
            m(m.route.Link, { href: Lang.path("/docs"), class: "hover:text-[#F4F5F7]" }, t.footer.docs),
            m(m.route.Link, { href: Lang.path("/releases"), class: "hover:text-[#F4F5F7]" }, t.nav.releases),
            m("a", { href: D.repo, target: "_blank", rel: "noopener noreferrer", class: "inline-flex items-center gap-1 hover:text-[#F4F5F7]" }, [
              "GitHub",
              Icon("ExternalLink", { size: 13 }),
            ]),
          ]),
        ]),
      ]);
    },
  };

  window.ZRUN.components.Footer = Footer;
})();
