/* global m */
(function () {
  "use strict";

  const { Lang, SEO } = window.ZRUN;

  const CompilePage = {
    view() {
      const { Layout, CopyBlock } = window.ZRUN.components;
      const p = Lang.t().compilePage;
      SEO.update(`${p.title} — z-run`, p.sub);
      return Layout(
        m("div", { class: "max-w-4xl mx-auto px-4 sm:px-6 py-14 space-y-10" }, [
          m("div", [
            m("span", { class: "font-mono text-xs text-[#F5A623]" }, p.eyebrow),
            m("h1", { class: "font-display text-3xl sm:text-4xl font-bold mt-1" }, p.title),
            m("p", { class: "text-[#949BA8] mt-3" }, p.sub),
          ]),
          m("section", { class: "card-surface rounded-2xl p-6 space-y-4" }, [
            m("h2", { class: "font-display text-xl font-bold" }, p.m1Title),
            m("p", { class: "text-sm text-[#949BA8]" }, p.m1Desc),
            m(CopyBlock, { text: "z-run compile app.ts -o ./my-tool", compact: true }),
            m(CopyBlock, { text: "./my-tool --flag value", compact: true }),
          ]),
          m("section", { class: "card-surface rounded-2xl p-6 space-y-4" }, [
            m("h2", { class: "font-display text-xl font-bold" }, p.m2Title),
            m("p", { class: "text-sm text-[#949BA8]" }, p.m2Desc),
            m(CopyBlock, { text: "zig build -Dscript=app.js -Dname=my-app -Doptimize=ReleaseFast", compact: true }),
          ]),
          m("section", { class: "card-surface rounded-2xl p-6 space-y-4" }, [
            m("h2", { class: "font-display text-xl font-bold" }, p.flagsTitle),
            m("p", { class: "text-sm text-[#949BA8]" }, p.flagsDesc),
            m("div", { class: "grid sm:grid-cols-2 gap-3" },
              p.flags.map((f) =>
                m("div", { class: "rounded-xl bg-[#0E1015] border border-[#262A36] p-3.5" }, [
                  m("code", { class: "text-xs font-mono text-[#F5A623]" }, f.opt),
                  m("p", { class: "text-xs text-[#949BA8] mt-1" }, f.effect),
                ])
              )
            ),
          ]),
        ])
      );
    },
  };

  window.ZRUN.pages.CompilePage = CompilePage;
})();
