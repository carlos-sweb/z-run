/* global m, ZRUN_DATA */
(function () {
  "use strict";

  const D = window.ZRUN_DATA;
  const { Theme, Lang, Icon } = window.ZRUN;

  const Navbar = {
    oninit(vnode) {
      vnode.state.menuOpen = false;
    },
    view(vnode) {
      const lang = Lang.current();
      const t = Lang.t();
      const route = m.route.get();
      const links = [
        { sub: "/", label: t.nav.home },
        { sub: "/install", label: t.nav.install },
        { sub: "/docs", label: t.nav.docs },
        { sub: "/compile", label: t.nav.compile },
        { sub: "/releases", label: t.nav.releases },
      ];
      return m("header", { class: "theme-nav sticky top-0 z-40 backdrop-blur-md bg-[#0B0C10]/85 border-b border-[#262A36]/80" }, [
        m("div", { class: "max-w-6xl mx-auto px-4 sm:px-6 h-16 flex items-center justify-between gap-4" }, [
          // Brand
          m(m.route.Link, { href: Lang.path("/"), class: "flex items-center gap-2.5 group" }, [
            m("span", {
              class: "theme-elevated theme-amber w-8 h-8 rounded-lg bg-[#1B1E27] border border-[#F5A623]/40 flex items-center justify-center font-display font-bold text-[#F5A623] text-base group-hover:border-[#F5A623] transition-colors",
            }, "Z"),
            m("span", { class: "theme-ink font-display font-bold text-lg tracking-tight text-[#F4F5F7]" }, "z-run"),
            m("span", { class: "theme-amber hidden sm:inline-block font-mono text-[11px] px-2 py-0.5 rounded-full bg-[#F5A623]/10 text-[#F5A623] border border-[#F5A623]/30" }, D.tag),
          ]),
          // Desktop Nav
          m("nav", { class: "hidden md:flex items-center gap-1" },
            links.map((l) => {
              const href = Lang.path(l.sub);
              const active = l.sub === "/docs"
                ? (route === href || route.startsWith(href + "/"))
                : route === href;
              return m(
                m.route.Link,
                {
                  href,
                  class:
                    "px-3 py-1.5 rounded-lg text-sm font-medium transition-colors " +
                    (active
                      ? "theme-elevated theme-amber bg-[#1B1E27] text-[#F5A623]"
                      : "theme-muted text-[#949BA8] hover:text-[#F5A623]"),
                },
                l.label
              );
            })
          ),
          // Right controls: Lang switch + Theme toggle + GitHub
          m("div", { class: "flex items-center gap-1.5 sm:gap-2" }, [
            (function () {
              const locales = Lang.list();
              if (locales.length <= 3) {
                return m(
                  "div",
                  { class: "theme-elevated inline-flex items-center rounded-lg bg-[#1B1E27] border border-[#262A36] p-0.5 font-mono text-xs" },
                  locales.map((loc) =>
                    m(
                      "button",
                      {
                        type: "button",
                        onclick: () => Lang.switchTo(loc.code),
                        "aria-label": loc.native,
                        class:
                          "px-2 py-1 rounded-md transition-colors cursor-pointer " +
                          (lang === loc.code ? "bg-[#F5A623] text-[#0B0C10] font-semibold" : "text-[#949BA8] hover:text-[#F4F5F7]"),
                      },
                      loc.label
                    )
                  )
                );
              }
              return m(
                "select",
                {
                  "aria-label": "Language",
                  value: lang,
                  onchange: (e) => Lang.switchTo(e.target.value),
                  class: "theme-elevated rounded-lg bg-[#1B1E27] border border-[#262A36] px-2 py-1.5 font-mono text-xs text-[#F4F5F7] cursor-pointer",
                },
                locales.map((loc) => m("option", { value: loc.code }, loc.native))
              );
            })(),
            m(
              "button",
              {
                type: "button",
                onclick: () => Theme.toggle(),
                title: Theme.isLight() ? t.theme.toDarkTitle : t.theme.toLightTitle,
                "aria-label": Theme.isLight() ? t.theme.toDarkTitle : t.theme.toLightTitle,
                class: "theme-elevated theme-ink inline-flex items-center gap-1.5 px-2.5 py-1.5 rounded-lg text-xs sm:text-sm bg-[#1B1E27] text-[#F4F5F7] border border-[#262A36] hover:border-[#F5A623]/50 transition-colors cursor-pointer",
              },
              [
                Theme.isLight() ? Icon("Moon", { size: 14 }) : Icon("Sun", { size: 14 }),
                m("span", Theme.isLight() ? t.theme.toDark : t.theme.toLight),
              ]
            ),
            m(
              "a",
              {
                href: D.repo,
                target: "_blank",
                rel: "noopener noreferrer",
                class: "hidden sm:inline-flex theme-elevated theme-ink items-center gap-1.5 px-3 py-1.5 rounded-lg text-xs sm:text-sm font-medium bg-[#1B1E27] text-[#F4F5F7] border border-[#262A36] hover:border-[#F5A623]/50 transition-colors",
              },
              ["GitHub", Icon("ExternalLink", { size: 13, class: "theme-muted text-[#949BA8] inline-block shrink-0" }, "↗")]
            ),
            m(
              "button",
              {
                type: "button",
                "aria-label": "Menu",
                onclick: () => { vnode.state.menuOpen = !vnode.state.menuOpen; },
                class: "theme-elevated theme-ink md:hidden inline-flex items-center justify-center p-2 rounded-lg bg-[#1B1E27] border border-[#262A36] text-[#F4F5F7]",
              },
              vnode.state.menuOpen ? Icon("X", { size: 18 }, "✕") : Icon("Menu", { size: 18 }, "☰")
            ),
          ]),
        ]),
        vnode.state.menuOpen
          ? m("div", { class: "theme-surface md:hidden border-t border-[#262A36] bg-[#13151B] px-4 py-3 flex flex-col gap-1" },
              links.map((l) => {
                const href = Lang.path(l.sub);
                return m(
                  m.route.Link,
                  {
                    href,
                    onclick: () => { vnode.state.menuOpen = false; },
                    class:
                      "px-3 py-2 rounded-lg text-sm font-medium " +
                      (route === href ? "theme-elevated theme-amber bg-[#1B1E27] text-[#F5A623]" : "theme-muted text-[#949BA8]"),
                  },
                  l.label
                );
              })
            )
          : null,
      ]);
    },
  };

  window.ZRUN.components.Navbar = Navbar;
})();
