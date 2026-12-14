/* global m, ZRUN_DATA */
(function () {
  "use strict";

  const D = window.ZRUN_DATA;
  const { Lang, SEO } = window.ZRUN;

  const InstallPage = {
    view() {
      const { Layout, CopyBlock } = window.ZRUN.components;
      const p = Lang.t().installPage;
      SEO.update(`${p.title} — z-run`, p.sub);
      return Layout(
        m("div", { class: "max-w-4xl mx-auto px-4 sm:px-6 py-14 space-y-10" }, [
          m("div", [
            m("span", { class: "font-mono text-xs text-[#F5A623]" }, p.eyebrow),
            m("h1", { class: "font-display text-3xl sm:text-4xl font-bold mt-1" }, p.title),
            m("p", { class: "text-[#949BA8] mt-3" }, p.sub),
          ]),
          m("section", { class: "card-surface rounded-2xl p-6 space-y-4" }, [
            m("h2", { class: "font-display text-xl font-bold" }, p.s1Title),
            m("p", { class: "text-sm text-[#949BA8]" }, p.s1Desc),
            m(CopyBlock, { text: D.installCmd }),
            m("p", { class: "text-xs text-[#949BA8]" }, p.s1Ver),
            m(CopyBlock, { text: `ZRUN_VERSION=${D.tag} ${D.installCmd}`, compact: true }),
          ]),
          m("section", { class: "card-surface rounded-2xl p-6 space-y-4" }, [
            m("h2", { class: "font-display text-xl font-bold" }, p.s2Title),
            m(CopyBlock, { text: "z-run -v", compact: true }),
            m(CopyBlock, { text: 'z-run -e \'console.log("z-run", { ok: true, n: 42 })\'', compact: true }),
          ]),
          m("section", { class: "card-surface rounded-2xl p-6 space-y-4" }, [
            m("h2", { class: "font-display text-xl font-bold" }, p.s3Title),
            m("p", { class: "text-sm text-[#949BA8]" }, p.s3Desc),
            m(CopyBlock, { text: "git clone https://github.com/carlos-sweb/z-run.git && cd z-run", compact: true }),
            m(CopyBlock, { text: "zig build install -Doptimize=ReleaseFast", compact: true }),
            m("p", { class: "text-xs text-[#949BA8]" }, p.s3JsOnly),
            m(CopyBlock, { text: "zig build install -Doptimize=ReleaseFast -Dts=false", compact: true }),
          ]),
          m("section", { class: "card-surface rounded-2xl p-6 space-y-3" }, [
            m("h2", { class: "font-display text-xl font-bold" }, p.s4Title),
            m(CopyBlock, { text: "z-run update", compact: true }),
            m(CopyBlock, { text: "z-run uninstall", compact: true }),
          ]),
        ])
      );
    },
  };

  window.ZRUN.pages.InstallPage = InstallPage;
})();
