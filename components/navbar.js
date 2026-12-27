/* global m, ZRUN_DATA */
(function () {
  "use strict";

  const D = window.ZRUN_DATA;
  const { Theme, Lang, Icon } = window.ZRUN;

  // Lazy per-flag ESM loader using circle-flags-mithril/flags/{Flag}.js
  window.ZRUN_FLAGS = window.ZRUN_FLAGS || {};
  const flagInflight = {};

  function ensureFlag(flagName) {
    if (!flagName || window.ZRUN_FLAGS[flagName] || flagInflight[flagName]) return;
    flagInflight[flagName] = import(`circle-flags-mithril/flags/${flagName}.js`)
      .then((mod) => {
        if (mod && mod.default) {
          window.ZRUN_FLAGS[flagName] = mod.default;
          if (window.m && window.m.redraw) window.m.redraw();
        }
      })
      .catch(() => {})
      .finally(() => {
        delete flagInflight[flagName];
      });
  }

  function FlagBadge(flagName, size) {
    if (flagName) ensureFlag(flagName);
    const Comp = flagName && window.ZRUN_FLAGS[flagName];
    if (Comp) {
      return m(Comp, { size: size || 16, class: "rounded-full shrink-0 block" });
    }
    return m("span", {
      class: "inline-block rounded-full bg-[#262A36] shrink-0",
      style: `width:${size || 16}px;height:${size || 16}px`,
      "aria-hidden": "true",
    });
  }

  const LangDropdown = {
    oninit(vnode) {
      vnode.state.open = false;
      vnode.state.onDocClick = (e) => {
        if (vnode.state.open && vnode.dom && !vnode.dom.contains(e.target)) {
          vnode.state.open = false;
          m.redraw();
        }
      };
      vnode.state.onKeyDown = (e) => {
        if (vnode.state.open && e.key === "Escape") {
          vnode.state.open = false;
          m.redraw();
        }
      };
    },
    oncreate(vnode) {
      document.addEventListener("click", vnode.state.onDocClick);
      document.addEventListener("keydown", vnode.state.onKeyDown);
    },
    onremove(vnode) {
      document.removeEventListener("click", vnode.state.onDocClick);
      document.removeEventListener("keydown", vnode.state.onKeyDown);
    },
    view(vnode) {
      const lang = Lang.current();
      const locales = Lang.list();
      const active = Lang.getMeta(lang) || locales[0] || { code: lang, label: lang.toUpperCase(), native: lang, flag: null };

      return m("div", { class: "relative" }, [
        m(
          "button",
          {
            type: "button",
            onclick: () => {
              vnode.state.open = !vnode.state.open;
            },
            "aria-haspopup": "listbox",
            "aria-expanded": vnode.state.open ? "true" : "false",
            "aria-label": `${active.native}`,
            class:
              "theme-elevated theme-ink inline-flex items-center gap-1.5 px-2.5 py-1.5 rounded-lg bg-[#1B1E27] border border-[#262A36] hover:border-[#F5A623]/50 font-mono text-xs text-[#F4F5F7] transition-colors cursor-pointer",
          },
          [
            FlagBadge(active.flag, 16),
            m("span", active.label),
            Icon("ChevronDown", { size: 13, class: "text-[#949BA8] transition-transform " + (vnode.state.open ? "rotate-180" : "") }, "▾"),
          ]
        ),
        vnode.state.open
          ? m(
              "div",
              {
                role: "listbox",
                "aria-label": "Language",
                class:
                  "theme-elevated absolute right-0 mt-1.5 min-w-[160px] max-h-72 overflow-y-auto rounded-xl bg-[#13151B] border border-[#262A36] shadow-xl py-1 z-50",
              },
              locales.map((loc) => {
                const isActive = loc.code === lang;
                return m(
                  "button",
                  {
                    type: "button",
                    role: "option",
                    "aria-selected": isActive ? "true" : "false",
                    onclick: () => {
                      vnode.state.open = false;
                      Lang.switchTo(loc.code);
                    },
                    class:
                      "w-full flex items-center justify-between gap-2.5 px-3 py-2 text-left text-xs transition-colors cursor-pointer " +
                      (isActive
                        ? "bg-[#F5A623]/15 text-[#F5A623] font-semibold"
                        : "text-[#D1D5DB] hover:bg-[#1B1E27] hover:text-[#F4F5F7]"),
                  },
                  [
                    m("span", { class: "inline-flex items-center gap-2 min-w-0" }, [
                      FlagBadge(loc.flag, 16),
                      m("span", { class: "truncate" }, loc.native),
                    ]),
                    isActive ? Icon("Check", { size: 13, class: "text-[#F5A623] shrink-0" }, "✓") : null,
                  ]
                );
              })
            )
          : null,
      ]);
    },
  };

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
            m(LangDropdown),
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
