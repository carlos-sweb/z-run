/* global m, ZRUN_DATA */
(function () {
  "use strict";

  const D = window.ZRUN_DATA;
  const { Lang, SEO, Icon } = window.ZRUN;

  const HomePage = {
    view() {
      const { Layout, CopyBlock, InstallBar, TerminalShowcase } = window.ZRUN.components;
      const t = Lang.t();
      SEO.update(t.pageTitle, t.hero.sub);
      return Layout([
        m("section", { class: "hero-grid border-b border-[#262A36]/70" }, [
          m("div", { class: "max-w-6xl mx-auto px-4 sm:px-6 pt-14 pb-20 lg:pt-20 lg:pb-24 grid lg:grid-cols-12 gap-10 lg:gap-12 items-center" }, [
            m("div", { class: "lg:col-span-6 space-y-6 min-w-0" }, [
              m("div", { class: "inline-flex items-center gap-2 px-3 py-1 rounded-full bg-[#13151B] border border-[#262A36] text-xs font-mono" }, [
                m("span", { class: "w-2 h-2 rounded-full bg-[#4ADE80]" }),
                m("span", { class: "text-[#F4F5F7]" }, "Test262 100.00%"),
                m("span", { class: "text-[#6B7280]" }, "·"),
                m("span", { class: "text-[#949BA8]" }, "45,639 / 45,639 PASS"),
              ]),
              m("h1", { class: "font-display text-4xl sm:text-5xl lg:text-[54px] font-bold leading-[1.06] text-[#F4F5F7]" }, [
                t.hero.h1Pre,
                m("span", { class: "text-[#F5A623]" }, "JavaScript"),
                t.hero.h1Mid,
                m("span", { class: "text-[#38BDF8]" }, "TypeScript"),
                t.hero.h1Post,
              ]),
              m("p", { class: "text-base sm:text-lg text-[#949BA8] leading-relaxed max-w-xl" }, t.hero.sub),
              m(InstallBar),
              m("div", { class: "flex flex-wrap items-center gap-3 pt-1" }, [
                m(m.route.Link, { href: Lang.path("/docs"), class: "btn-amber px-5 py-2.5 rounded-xl text-sm inline-flex items-center gap-2" }, [
                  Icon("BookOpen", { size: 15 }),
                  m("span", t.hero.ctaDocs),
                  Icon("ArrowRight", { size: 15 }, "→"),
                ]),
                m(m.route.Link, { href: Lang.path("/releases"), class: "px-5 py-2.5 rounded-xl text-sm font-medium bg-[#13151B] border border-[#262A36] text-[#F4F5F7] hover:border-[#F5A623]/50 transition-colors inline-flex items-center gap-2" }, [
                  Icon("Download", { size: 15 }),
                  m("span", t.hero.ctaBinaries),
                ]),
              ]),
            ]),
            m("div", { class: "lg:col-span-6 min-w-0" }, m(TerminalShowcase)),
          ]),
        ]),

        // Proof Strip
        m("section", { class: "max-w-6xl mx-auto px-4 sm:px-6 -mt-8 relative z-10" }, [
          m("div", { class: "grid grid-cols-2 lg:grid-cols-4 gap-3 sm:gap-4" },
            t.metrics.map((item) =>
              m("div", { class: "card-surface rounded-2xl p-5" }, [
                m("div", { class: "font-display text-2xl sm:text-3xl font-bold text-[#F5A623]" }, item.value),
                m("div", { class: "text-sm font-semibold text-[#F4F5F7] mt-1" }, item.label),
                m("div", { class: "text-xs text-[#949BA8] mt-1" }, item.detail),
              ])
            )
          ),
        ]),

        // Built-in Batteries
        m("section", { class: "max-w-6xl mx-auto px-4 sm:px-6 mt-20" }, [
          m("div", { class: "max-w-2xl mb-10" }, [
            m("h2", { class: "font-display text-3xl sm:text-4xl font-bold text-[#F4F5F7]" }, t.home.batteriesTitle),
            m("p", { class: "text-[#949BA8] mt-3 text-base" }, t.home.batteriesSub),
          ]),
          m("div", { class: "grid sm:grid-cols-2 lg:grid-cols-3 gap-4" },
            t.features.map((f) =>
              m("div", { class: "card-surface rounded-2xl p-6 flex flex-col justify-between" }, [
                m("div", [
                  m("span", { class: "inline-block font-mono text-[11px] px-2.5 py-0.5 rounded-full bg-[#1B1E27] text-[#F5A623] border border-[#262A36] mb-3" }, f.badge),
                  m("h3", { class: "font-display text-lg font-bold text-[#F4F5F7]" }, f.title),
                  m("p", { class: "text-sm text-[#949BA8] mt-2 leading-relaxed" }, f.desc),
                ]),
              ])
            )
          ),
        ]),

        // Quick 3-step banner
        m("section", { class: "max-w-6xl mx-auto px-4 sm:px-6 mt-20" }, [
          m("div", { class: "rounded-2xl bg-[#13151B] border border-[#262A36] p-6 sm:p-10 grid lg:grid-cols-12 gap-8 items-center" }, [
            m("div", { class: "lg:col-span-5 min-w-0" }, [
              m("h2", { class: "font-display text-2xl sm:text-3xl font-bold text-[#F4F5F7]" }, t.home.quickTitle),
              m("p", { class: "text-sm text-[#949BA8] mt-2 leading-relaxed" }, t.home.quickSub),
              m("div", { class: "mt-5" },
                m(m.route.Link, { href: Lang.path("/install"), class: "text-sm font-semibold text-[#F5A623] hover:underline" }, t.home.quickLink)
              ),
            ]),
            m("div", { class: "lg:col-span-7 space-y-3 min-w-0" }, [
              m(CopyBlock, { text: D.installCmd, compact: true }),
              m(CopyBlock, { text: "z-run -e 'console.log(Crypto.uuid.v7())'", compact: true }),
              m(CopyBlock, { text: "z-run compile app.ts -o ./app", compact: true }),
            ]),
          ]),
        ]),
      ]);
    },
  };

  window.ZRUN.pages.HomePage = HomePage;
})();
