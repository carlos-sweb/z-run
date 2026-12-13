/* global m, ZRUN_DATA */
(function () {
  "use strict";

  const D = window.ZRUN_DATA;

  // --- Theme State (dark / light, persisted in localStorage) ---
  const Theme = {
    isLight() {
      return document.documentElement.classList.contains("light");
    },
    toggle() {
      const nextLight = !Theme.isLight();
      document.documentElement.classList.toggle("light", nextLight);
      document.documentElement.classList.toggle("dark", !nextLight);
      try {
        localStorage.setItem("zrun-theme", nextLight ? "light" : "dark");
      } catch (_) {}
    },
  };

  // --- Language Helpers (URL-driven: #!/es/... and #!/en/...) ---
  const Lang = {
    detectDefault() {
      try {
        const saved = localStorage.getItem("zrun-lang");
        if (saved === "es" || saved === "en") return saved;
      } catch (_) {}
      const nav = (navigator.language || "es").toLowerCase();
      return nav.startsWith("es") ? "es" : "en";
    },
    current() {
      const p = m.route.param("lang");
      const lang = p === "en" || p === "es" ? p : Lang.detectDefault();
      document.documentElement.lang = lang;
      document.title = D.i18n[lang].pageTitle;
      return lang;
    },
    t() {
      return D.i18n[Lang.current()];
    },
    path(subpath) {
      const lang = Lang.current();
      if (!subpath || subpath === "/") return `/${lang}`;
      return `/${lang}${subpath.startsWith("/") ? subpath : "/" + subpath}`;
    },
    switchTo(nextLang) {
      if (nextLang !== "es" && nextLang !== "en") return;
      try {
        localStorage.setItem("zrun-lang", nextLang);
      } catch (_) {}
      const cur = m.route.get() || "/";
      const rest = cur.replace(/^\/(es|en)(?=\/|$)/, "");
      m.route.set(`/${nextLang}${rest}`);
    },
  };

  // --- Shared Copy Block Component ---
  const CopyBlock = {
    oninit(vnode) {
      vnode.state.copied = false;
      vnode.state.timer = null;
    },
    onremove(vnode) {
      if (vnode.state.timer) clearTimeout(vnode.state.timer);
    },
    copy(vnode, text) {
      const done = () => {
        vnode.state.copied = true;
        m.redraw();
        if (vnode.state.timer) clearTimeout(vnode.state.timer);
        vnode.state.timer = setTimeout(() => {
          vnode.state.copied = false;
          m.redraw();
        }, 1800);
      };
      if (navigator.clipboard && navigator.clipboard.writeText) {
        navigator.clipboard.writeText(text).then(done).catch(done);
      } else {
        const ta = document.createElement("textarea");
        ta.value = text;
        ta.style.position = "fixed";
        ta.style.opacity = "0";
        document.body.appendChild(ta);
        ta.select();
        try { document.execCommand("copy"); } catch (_) {}
        document.body.removeChild(ta);
        done();
      }
    },
    view(vnode) {
      const t = Lang.t();
      const { text, prefix = "$", compact = false } = vnode.attrs;
      const copied = vnode.state.copied;
      return m(
        "div",
        {
          class:
            "theme-code group relative flex items-center justify-between gap-3 rounded-xl bg-[#0E1015] border border-[#262A36] hover:border-[#F5A623]/50 transition-colors " +
            (compact ? "px-3.5 py-2.5" : "px-4 py-3.5"),
        },
        [
          m("div", { class: "flex items-center gap-2.5 overflow-x-auto font-mono text-xs sm:text-sm whitespace-nowrap" }, [
            prefix ? m("span", { class: "theme-amber text-[#F5A623] select-none font-semibold" }, prefix) : null,
            m("code", { class: "theme-ink text-[#F4F5F7]" }, text),
          ]),
          m(
            "button",
            {
              type: "button",
              onclick: () => CopyBlock.copy(vnode, text),
              "aria-label": t.copy.aria,
              class:
                "shrink-0 rounded-lg px-2.5 py-1.5 text-xs font-medium transition-colors cursor-pointer focus:outline-none focus:ring-2 focus:ring-[#F5A623] " +
                (copied
                  ? "bg-[#4ADE80]/15 text-[#16A34A] dark:text-[#4ADE80] border border-[#4ADE80]/40"
                  : "theme-elevated theme-muted bg-[#1B1E27] text-[#949BA8] hover:text-[#F4F5F7] border border-[#262A36]"),
            },
            copied ? t.copy.done : t.copy.idle
          ),
        ]
      );
    },
  };

  // --- Interactive Hero Install Bar (Bun-style) ---
  const InstallBar = {
    oninit(vnode) {
      vnode.state.active = "bash";
    },
    view(vnode) {
      const tabs = Lang.t().installTabs;
      const current = tabs.find((x) => x.id === vnode.state.active) || tabs[0];
      return m("div", { class: "w-full max-w-2xl" }, [
        m("div", { class: "flex flex-wrap items-center gap-1.5 mb-2.5" },
          tabs.map((tab) => {
            const active = tab.id === current.id;
            return m(
              "button",
              {
                type: "button",
                onclick: () => { vnode.state.active = tab.id; },
                class:
                  "px-3 py-1 rounded-lg text-xs font-medium transition-colors cursor-pointer " +
                  (active
                    ? "bg-[#F5A623]/15 text-[#F5A623] border border-[#F5A623]/40"
                    : "text-[#949BA8] hover:text-[#F4F5F7] border border-transparent hover:bg-[#1B1E27]"),
              },
              tab.label
            );
          })
        ),
        m(CopyBlock, { text: current.cmd }),
        m("p", { class: "mt-2 text-xs text-[#949BA8]" }, current.note),
      ]);
    },
  };

  // --- Interactive Terminal Showcase (Signature Element) ---
  const TerminalShowcase = {
    oninit(vnode) {
      vnode.state.active = "console";
    },
    view(vnode) {
      const demos = Lang.t().demos;
      const demo = demos.find((d) => d.id === vnode.state.active) || demos[0];
      return m("div", { class: "terminal-dark rounded-2xl bg-[#11131A] terminal-shadow overflow-hidden border border-[#262A36]" }, [
        m("div", { class: "flex items-center justify-between gap-2 px-4 py-2.5 bg-[#171A23] border-b border-[#262A36]" }, [
          m("div", { class: "flex items-center gap-1.5" }, [
            m("span", { class: "w-2.5 h-2.5 rounded-full bg-[#FF5F56]/80" }),
            m("span", { class: "w-2.5 h-2.5 rounded-full bg-[#FFBD2E]/80" }),
            m("span", { class: "w-2.5 h-2.5 rounded-full bg-[#27C93F]/80" }),
          ]),
          m("div", { class: "flex items-center gap-1 overflow-x-auto" },
            demos.map((d) => {
              const active = d.id === demo.id;
              return m(
                "button",
                {
                  type: "button",
                  onclick: () => { vnode.state.active = d.id; },
                  class:
                    "px-2.5 py-1 rounded-md text-xs font-mono transition-colors cursor-pointer whitespace-nowrap " +
                    (active
                      ? "bg-[#F5A623]/15 text-[#F5A623] font-semibold"
                      : "text-[#949BA8] hover:text-[#F4F5F7]"),
                },
                d.label
              );
            })
          ),
        ]),
        m("div", { class: "p-5 font-mono text-xs sm:text-[13px] leading-relaxed overflow-x-auto min-h-[290px]" }, [
          demo.code
            ? m("div", { class: "mb-3 pb-3 border-b border-[#262A36]/80" }, [
                m("div", { class: "text-[11px] text-[#6B7280] mb-1.5" }, "// app.ts"),
                demo.code.map((line) => m("div", { class: "whitespace-pre" }, m.trust(line))),
              ])
            : null,
          m("div", { class: "flex items-start gap-2 mb-3 text-[#F4F5F7]" }, [
            m("span", { class: "text-[#F5A623] select-none" }, "$"),
            m("span", { class: "break-all" }, demo.cmd),
          ]),
          m("div", { class: "space-y-0.5 text-[#E5E7EB]" },
            demo.lines.map((line) => m("div", { class: "whitespace-pre" }, m.trust(line)))
          ),
        ]),
      ]);
    },
  };

  // --- Navbar ---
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
            m("div", { class: "theme-elevated inline-flex items-center rounded-lg bg-[#1B1E27] border border-[#262A36] p-0.5 font-mono text-xs" }, [
              m(
                "button",
                {
                  type: "button",
                  onclick: () => Lang.switchTo("es"),
                  "aria-label": "Español",
                  class:
                    "px-2 py-1 rounded-md transition-colors cursor-pointer " +
                    (lang === "es" ? "bg-[#F5A623] text-[#0B0C10] font-semibold" : "text-[#949BA8] hover:text-[#F4F5F7]"),
                },
                "ES"
              ),
              m(
                "button",
                {
                  type: "button",
                  onclick: () => Lang.switchTo("en"),
                  "aria-label": "English",
                  class:
                    "px-2 py-1 rounded-md transition-colors cursor-pointer " +
                    (lang === "en" ? "bg-[#F5A623] text-[#0B0C10] font-semibold" : "text-[#949BA8] hover:text-[#F4F5F7]"),
                },
                "EN"
              ),
            ]),
            m(
              "button",
              {
                type: "button",
                onclick: () => Theme.toggle(),
                title: Theme.isLight() ? t.theme.toDarkTitle : t.theme.toLightTitle,
                "aria-label": Theme.isLight() ? t.theme.toDarkTitle : t.theme.toLightTitle,
                class: "theme-elevated theme-ink px-2.5 py-1.5 rounded-lg text-xs sm:text-sm bg-[#1B1E27] text-[#F4F5F7] border border-[#262A36] hover:border-[#F5A623]/50 transition-colors cursor-pointer",
              },
              Theme.isLight() ? t.theme.toDark : t.theme.toLight
            ),
            m(
              "a",
              {
                href: D.repo,
                target: "_blank",
                rel: "noopener noreferrer",
                class: "hidden sm:inline-flex theme-elevated theme-ink items-center gap-1.5 px-3 py-1.5 rounded-lg text-xs sm:text-sm font-medium bg-[#1B1E27] text-[#F4F5F7] border border-[#262A36] hover:border-[#F5A623]/50 transition-colors",
              },
              ["GitHub", m("span", { class: "theme-muted text-[#949BA8]" }, "↗")]
            ),
            m(
              "button",
              {
                type: "button",
                "aria-label": "Menu",
                onclick: () => { vnode.state.menuOpen = !vnode.state.menuOpen; },
                class: "theme-elevated theme-ink md:hidden p-2 rounded-lg bg-[#1B1E27] border border-[#262A36] text-[#F4F5F7]",
              },
              vnode.state.menuOpen ? "✕" : "☰"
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

  // --- Footer ---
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
            m("a", { href: D.repo, target: "_blank", rel: "noopener noreferrer", class: "hover:text-[#F4F5F7]" }, "GitHub"),
          ]),
        ]),
      ]);
    },
  };

  function Layout(content) {
    return m("div", { class: "theme-bg min-h-screen flex flex-col bg-[#0B0C10]" }, [
      m(Navbar),
      m("main", { class: "flex-1" }, content),
      m(Footer),
    ]);
  }

  // --- HOME PAGE ---
  const HomePage = {
    view() {
      const t = Lang.t();
      return Layout([
        m("section", { class: "hero-grid border-b border-[#262A36]/70" }, [
          m("div", { class: "max-w-6xl mx-auto px-4 sm:px-6 pt-14 pb-20 lg:pt-20 lg:pb-24 grid lg:grid-cols-12 gap-10 lg:gap-12 items-center" }, [
            m("div", { class: "lg:col-span-6 space-y-6" }, [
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
                  t.hero.ctaDocs,
                  m("span", "→"),
                ]),
                m(m.route.Link, { href: Lang.path("/releases"), class: "px-5 py-2.5 rounded-xl text-sm font-medium bg-[#13151B] border border-[#262A36] text-[#F4F5F7] hover:border-[#F5A623]/50 transition-colors" },
                  t.hero.ctaBinaries
                ),
              ]),
            ]),
            m("div", { class: "lg:col-span-6" }, m(TerminalShowcase)),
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
            m("div", { class: "lg:col-span-5" }, [
              m("h2", { class: "font-display text-2xl sm:text-3xl font-bold text-[#F4F5F7]" }, t.home.quickTitle),
              m("p", { class: "text-sm text-[#949BA8] mt-2 leading-relaxed" }, t.home.quickSub),
              m("div", { class: "mt-5" },
                m(m.route.Link, { href: Lang.path("/install"), class: "text-sm font-semibold text-[#F5A623] hover:underline" }, t.home.quickLink)
              ),
            ]),
            m("div", { class: "lg:col-span-7 space-y-3" }, [
              m(CopyBlock, { text: D.installCmd, compact: true }),
              m(CopyBlock, { text: "z-run -e 'console.log(Crypto.uuid.v7())'", compact: true }),
              m(CopyBlock, { text: "z-run compile app.ts -o ./app", compact: true }),
            ]),
          ]),
        ]),
      ]);
    },
  };

  // --- INSTALL PAGE ---
  const InstallPage = {
    view() {
      const p = Lang.t().installPage;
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

  // --- Inline markdown formatter (`code` and **bold**) for docs prose/callouts ---
  function renderInlineCode(text) {
    const parts = String(text).split(/(`[^`]+`)/g);
    return parts.map((part) => {
      if (part.startsWith("`") && part.endsWith("`") && part.length >= 2) {
        return m(
          "code",
          { class: "px-1.5 py-0.5 rounded bg-[#1B1E27] border border-[#262A36] text-[#F5A623] font-mono text-[0.85em]" },
          part.slice(1, -1)
        );
      }
      return part;
    });
  }

  function renderRichText(text) {
    const parts = String(text).split(/(\*\*[^*]+\*\*)/g);
    return parts.map((part) => {
      if (part.startsWith("**") && part.endsWith("**") && part.length >= 4) {
        return m("strong", { class: "font-semibold text-[#F4F5F7]" }, renderInlineCode(part.slice(2, -2)));
      }
      return renderInlineCode(part);
    });
  }

  // --- Prism.js syntax highlighter helper ---
  function highlightCode(code, lang) {
    if (!window.Prism || !window.Prism.languages) return null;
    const map = { js: "javascript", ts: "typescript", sh: "bash", bash: "bash", zig: "zig" };
    const key = map[lang] || lang;
    const grammar = window.Prism.languages[key];
    if (!grammar) return null;
    try {
      return window.Prism.highlight(code, grammar, key);
    } catch (_) {
      return null;
    }
  }

  // --- Copyable Multi-line Code Card for Docs ---
  const DocCodeCard = {
    oninit(vnode) {
      vnode.state.copied = false;
      vnode.state.timer = null;
    },
    onremove(vnode) {
      if (vnode.state.timer) clearTimeout(vnode.state.timer);
    },
    view(vnode) {
      const { code, lang = "js", ui } = vnode.attrs;
      const copied = vnode.state.copied;
      const onCopy = () => {
        const done = () => {
          vnode.state.copied = true;
          m.redraw();
          if (vnode.state.timer) clearTimeout(vnode.state.timer);
          vnode.state.timer = setTimeout(() => {
            vnode.state.copied = false;
            m.redraw();
          }, 1800);
        };
        if (navigator.clipboard && navigator.clipboard.writeText) {
          navigator.clipboard.writeText(code).then(done).catch(done);
        } else {
          done();
        }
      };
      return m("div", { class: "card-surface rounded-2xl overflow-hidden" }, [
        m("div", { class: "flex items-center justify-between px-4 py-2 bg-[#171A23] border-b border-[#262A36]" }, [
          m("span", { class: "font-mono text-[11px] uppercase tracking-wider text-[#949BA8]" }, lang),
          m(
            "button",
            {
              type: "button",
              onclick: onCopy,
              class:
                "px-2.5 py-1 rounded-md text-xs font-medium transition-colors cursor-pointer " +
                (copied
                  ? "bg-[#4ADE80]/15 text-[#16A34A] dark:text-[#4ADE80] border border-[#4ADE80]/40"
                  : "bg-[#1B1E27] text-[#949BA8] hover:text-[#F4F5F7] border border-[#262A36]"),
            },
            copied ? ui.copied : ui.copy
          ),
        ]),
        m("pre", { class: "p-5 text-xs sm:text-sm font-mono text-[#E5E7EB] overflow-x-auto leading-relaxed bg-[#0E1015]" },
          (() => {
            const html = highlightCode(code, lang);
            return m("code", { class: `language-${lang}` }, html !== null ? m.trust(html) : code);
          })()
        ),
      ]);
    },
  };

  // --- DOCS PAGE (13 dedicated sections + sidebar + live search) ---
  const DocsPage = {
    oninit(vnode) {
      vnode.state.query = "";
      vnode.state.mobileNavOpen = false;
      vnode.state.lastSection = null;
    },
    renderBlock(block, ui) {
      switch (block.type) {
        case "heading":
          return m("h2", { class: "font-display text-xl sm:text-2xl font-bold text-[#F4F5F7] pt-3" }, block.text);
        case "prose":
          return m("p", { class: "text-sm sm:text-base text-[#D1D5DB] leading-relaxed" }, renderRichText(block.text));
        case "code":
          return m(DocCodeCard, { code: block.code, lang: block.lang, ui });
        case "cards":
          return m("div", { class: "grid sm:grid-cols-2 gap-3.5" },
            block.items.map((it) =>
              m("div", { class: "card-surface rounded-2xl p-5" }, [
                m("h3", { class: "font-display text-base font-bold text-[#F5A623]" }, it.title),
                m("p", { class: "text-xs sm:text-sm text-[#949BA8] mt-1.5 leading-relaxed" }, renderRichText(it.desc)),
              ])
            )
          );
        case "table":
          return m("div", { class: "overflow-x-auto rounded-2xl border border-[#262A36] bg-[#13151B]" }, [
            m("table", { class: "w-full text-left text-xs sm:text-sm" }, [
              m("thead", { class: "border-b border-[#262A36] bg-[#171A23] text-[11px] uppercase text-[#949BA8]" }, [
                m("tr", block.headers.map((h) => m("th", { class: "px-4 py-3 font-mono" }, h))),
              ]),
              m("tbody", { class: "divide-y divide-[#262A36]/70" },
                block.rows.map((row) =>
                  m("tr", { class: "hover:bg-[#1B1E27]/40" },
                    row.map((cell, ci) =>
                      m(
                        "td",
                        {
                          class:
                            "px-4 py-3 align-top " +
                            (ci === 0 ? "font-mono text-[#F5A623] whitespace-nowrap" : "text-[#D1D5DB]"),
                        },
                        renderRichText(cell)
                      )
                    )
                  )
                )
              ),
            ]),
          ]);
        case "callout": {
          const isWarn = block.kind === "warning";
          const isTip = block.kind === "tip";
          const borderCls = isWarn
            ? "border-[#F97316]/50 bg-[#F97316]/10"
            : isTip
              ? "border-[#4ADE80]/40 bg-[#4ADE80]/10"
              : "border-[#38BDF8]/40 bg-[#38BDF8]/10";
          const titleCls = isWarn ? "text-[#F97316]" : isTip ? "text-[#16A34A] dark:text-[#4ADE80]" : "text-[#38BDF8]";
          return m("div", { class: `rounded-2xl border p-4 sm:p-5 ${borderCls}` }, [
            m("div", { class: `font-display font-bold text-sm ${titleCls}` }, block.title),
            m("p", { class: "text-xs sm:text-sm text-[#D1D5DB] mt-1.5 leading-relaxed" }, renderRichText(block.text)),
          ]);
        }
        default:
          return null;
      }
    },
    view(vnode) {
      const lang = Lang.current();
      const docs = (window.ZRUN_DOCS && window.ZRUN_DOCS[lang]) || window.ZRUN_DOCS.es;
      const sections = docs.sections;
      const reqId = m.route.param("section") || sections[0].id;
      const curIdx = Math.max(0, sections.findIndex((s) => s.id === reqId));
      const section = sections[curIdx] || sections[0];

      if (vnode.state.lastSection !== section.id) {
        vnode.state.lastSection = section.id;
        window.scrollTo({ top: 0, behavior: "auto" });
      }

      const q = vnode.state.query.trim().toLowerCase();
      const filtered = q
        ? sections.filter((s) =>
            `${s.title} ${s.short} ${s.summary} ${s.keywords} ${s.badge}`.toLowerCase().includes(q)
          )
        : sections;

      const prevSec = curIdx > 0 ? sections[curIdx - 1] : null;
      const nextSec = curIdx + 1 < sections.length ? sections[curIdx + 1] : null;

      const renderSidebarContent = () => [
        m("div", { class: "mb-4" }, [
          m("input", {
            type: "search",
            value: vnode.state.query,
            placeholder: docs.ui.searchPlaceholder,
            oninput: (e) => { vnode.state.query = e.target.value; },
            class:
              "w-full rounded-xl bg-[#0E1015] border border-[#262A36] px-3 py-2 text-xs text-[#F4F5F7] placeholder-[#6B7280] focus:outline-none focus:border-[#F5A623]",
          }),
        ]),
        filtered.length === 0
          ? m("p", { class: "text-xs text-[#949BA8] px-2 py-2" }, docs.ui.noResults)
          : docs.groups.map((grp) => {
              const items = filtered.filter((s) => s.group === grp.id);
              if (items.length === 0) return null;
              return m("div", { class: "mb-5" }, [
                m("div", { class: "px-2.5 mb-1.5 font-mono text-[11px] uppercase tracking-wider text-[#949BA8]" }, grp.label),
                m("div", { class: "space-y-0.5" },
                  items.map((item) => {
                    const active = item.id === section.id;
                    return m(
                      m.route.Link,
                      {
                        href: Lang.path(`/docs/${item.id}`),
                        onclick: () => { vnode.state.mobileNavOpen = false; },
                        class:
                          "flex items-center justify-between gap-2 px-2.5 py-1.5 rounded-lg text-sm transition-colors " +
                          (active
                            ? "bg-[#F5A623]/15 text-[#F5A623] font-semibold"
                            : "text-[#949BA8] hover:text-[#F4F5F7] hover:bg-[#1B1E27]/60"),
                      },
                      [
                        m("span", { class: "truncate" }, item.short || item.title),
                        active ? m("span", { class: "w-1.5 h-1.5 rounded-full bg-[#F5A623] shrink-0" }) : null,
                      ]
                    );
                  })
                ),
              ]);
            }),
      ];

      return Layout(
        m("div", { class: "max-w-6xl mx-auto px-4 sm:px-6 py-8 lg:py-12" }, [
          // Mobile section switcher
          m("div", { class: "lg:hidden mb-6" }, [
            m(
              "button",
              {
                type: "button",
                onclick: () => { vnode.state.mobileNavOpen = !vnode.state.mobileNavOpen; },
                class: "w-full flex items-center justify-between px-4 py-2.5 rounded-xl bg-[#13151B] border border-[#262A36] text-sm font-medium text-[#F4F5F7]",
              },
              [
                m("span", `${docs.ui.menuLabel}: ${section.short}`),
                m("span", { class: "text-[#F5A623]" }, vnode.state.mobileNavOpen ? "▲" : "▼"),
              ]
            ),
            vnode.state.mobileNavOpen
              ? m("div", { class: "mt-2 p-4 rounded-2xl bg-[#13151B] border border-[#262A36]" }, renderSidebarContent())
              : null,
          ]),

          m("div", { class: "grid lg:grid-cols-12 gap-8 lg:gap-10 items-start" }, [
            // Desktop sticky sidebar
            m("aside", { class: "hidden lg:block lg:col-span-3 sticky top-22 max-h-[calc(100vh-6.5rem)] overflow-y-auto pr-2" },
              renderSidebarContent()
            ),

            // Active documentation article
            m("article", { class: "lg:col-span-9 min-w-0 space-y-6" }, [
              m("header", { class: "pb-5 border-b border-[#262A36]" }, [
                m("div", { class: "flex flex-wrap items-center gap-2 mb-2" }, [
                  m("span", { class: "font-mono text-[11px] px-2.5 py-0.5 rounded-full bg-[#F5A623]/15 text-[#F5A623] border border-[#F5A623]/30" }, section.badge),
                  m("span", { class: "font-mono text-xs text-[#949BA8]" }, `docs / ${section.id}`),
                ]),
                m("h1", { class: "font-display text-3xl sm:text-4xl font-bold text-[#F4F5F7]" }, section.title),
                m("p", { class: "text-base text-[#949BA8] mt-2.5 leading-relaxed" }, section.summary),
              ]),

              // Content blocks
              m("div", { class: "space-y-5" },
                section.blocks.map((b) => DocsPage.renderBlock(b, docs.ui))
              ),

              // Prev / Next navigation
              m("nav", { class: "pt-8 mt-10 border-t border-[#262A36] grid sm:grid-cols-2 gap-3" }, [
                prevSec
                  ? m(
                      m.route.Link,
                      {
                        href: Lang.path(`/docs/${prevSec.id}`),
                        class: "card-surface rounded-xl p-4 flex flex-col items-start",
                      },
                      [
                        m("span", { class: "text-xs text-[#949BA8]" }, `← ${docs.ui.prev}`),
                        m("span", { class: "font-display font-bold text-sm text-[#F4F5F7] mt-1" }, prevSec.title),
                      ]
                    )
                  : m("div"),
                nextSec
                  ? m(
                      m.route.Link,
                      {
                        href: Lang.path(`/docs/${nextSec.id}`),
                        class: "card-surface rounded-xl p-4 flex flex-col items-end text-right",
                      },
                      [
                        m("span", { class: "text-xs text-[#949BA8]" }, `${docs.ui.next} →`),
                        m("span", { class: "font-display font-bold text-sm text-[#F5A623] mt-1" }, nextSec.title),
                      ]
                    )
                  : m("div"),
              ]),
            ]),
          ]),
        ])
      );
    },
  };

  // --- COMPILE PAGE ---
  const CompilePage = {
    view() {
      const p = Lang.t().compilePage;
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

  // --- RELEASES / BINARIES PAGE ---
  const ReleasesPage = {
    oninit(vnode) {
      vnode.state.filter = "ALL";
    },
    view(vnode) {
      const p = Lang.t().releasesPage;
      const filters = [
        { id: "ALL", label: p.allFilter },
        { id: "Linux", label: "Linux" },
        { id: "macOS", label: "macOS" },
        { id: "FreeBSD", label: "FreeBSD" },
      ];
      const list = D.targets.filter((t) => vnode.state.filter === "ALL" || t.os === vnode.state.filter);
      const baseDownload = `${D.repo}/releases/download/${D.tag}`;

      return Layout(
        m("div", { class: "max-w-5xl mx-auto px-4 sm:px-6 py-14 space-y-8" }, [
          m("div", { class: "flex flex-col sm:flex-row sm:items-end justify-between gap-4" }, [
            m("div", [
              m("span", { class: "font-mono text-xs text-[#F5A623]" }, `${p.eyebrowPrefix} · ${D.tag}`),
              m("h1", { class: "font-display text-3xl sm:text-4xl font-bold mt-1" }, p.title),
              m("p", { class: "text-[#949BA8] mt-2 max-w-2xl" }, p.sub),
            ]),
            m(
              "a",
              {
                href: `${baseDownload}/SHA256SUMS.txt`,
                target: "_blank",
                rel: "noopener noreferrer",
                class: "shrink-0 px-4 py-2 rounded-xl text-xs font-mono bg-[#1B1E27] border border-[#262A36] text-[#F5A623] hover:border-[#F5A623]/60",
              },
              "SHA256SUMS.txt ↗"
            ),
          ]),
          m("div", { class: "flex flex-wrap items-center gap-2" },
            filters.map((f) => {
              const active = vnode.state.filter === f.id;
              return m(
                "button",
                {
                  type: "button",
                  onclick: () => { vnode.state.filter = f.id; },
                  class:
                    "px-3.5 py-1.5 rounded-xl text-xs font-medium transition-colors cursor-pointer " +
                    (active
                      ? "bg-[#F5A623] text-[#0B0C10] font-semibold"
                      : "bg-[#13151B] text-[#949BA8] border border-[#262A36] hover:text-[#F4F5F7]"),
                },
                f.label
              );
            })
          ),
          m("div", { class: "overflow-x-auto rounded-2xl border border-[#262A36] bg-[#13151B]" }, [
            m("table", { class: "w-full text-left text-sm" }, [
              m("thead", { class: "border-b border-[#262A36] bg-[#171A23] text-xs uppercase text-[#949BA8]" }, [
                m("tr", [
                  m("th", { class: "px-4 py-3 font-mono" }, p.colTarget),
                  m("th", { class: "px-4 py-3" }, p.colOs),
                  m("th", { class: "px-4 py-3" }, p.colArch),
                  m("th", { class: "px-4 py-3 hidden md:table-cell" }, p.colNotes),
                  m("th", { class: "px-4 py-3 text-right" }, p.colDownload),
                ]),
              ]),
              m("tbody", { class: "divide-y divide-[#262A36]/70" },
                list.map((t) => {
                  const cliFile = `z-run-${t.target}.tar.gz`;
                  const sdkFile = `libzrun-${t.target}.tar.gz`;
                  const coreFile = `libzrun-core-${t.target}.tar.gz`;
                  return m("tr", { class: "hover:bg-[#1B1E27]/50" }, [
                    m("td", { class: "px-4 py-3.5 font-mono text-xs sm:text-sm text-[#F4F5F7] whitespace-nowrap" }, t.target),
                    m("td", { class: "px-4 py-3.5 text-[#949BA8]" }, t.os),
                    m("td", { class: "px-4 py-3.5 text-[#D1D5DB]" }, t.arch),
                    m("td", { class: "px-4 py-3.5 text-xs text-[#949BA8] hidden md:table-cell" }, p.targetNotes[t.target] || ""),
                    m("td", { class: "px-4 py-3.5 text-right whitespace-nowrap" },
                      m("div", { class: "inline-flex items-center gap-2" }, [
                        m(
                          "a",
                          {
                            href: `${baseDownload}/${cliFile}`,
                            title: cliFile,
                            class: "inline-flex items-center gap-1 px-3 py-1.5 rounded-lg text-xs font-mono bg-[#F5A623]/15 text-[#F5A623] border border-[#F5A623]/30 hover:bg-[#F5A623] hover:text-[#0B0C10] transition-colors",
                          },
                          "CLI ↓"
                        ),
                        m(
                          "a",
                          {
                            href: `${baseDownload}/${sdkFile}`,
                            title: `${sdkFile} (libzrun.a + zrun_sdk.zig + zrun.h)`,
                            class: "inline-flex items-center gap-1 px-3 py-1.5 rounded-lg text-xs font-mono bg-[#1B1E27] text-[#D1D5DB] border border-[#262A36] hover:border-[#F5A623]/60 hover:text-[#F5A623] transition-colors",
                          },
                          "SDK .a ↓"
                        ),
                        m(
                          "a",
                          {
                            href: `${baseDownload}/${coreFile}`,
                            title: `${coreFile} (libzrun-core.a + zrun_sdk.zig + zrun.h)`,
                            class: "inline-flex items-center gap-1 px-3 py-1.5 rounded-lg text-xs font-mono bg-[#1B1E27] text-[#949BA8] border border-[#262A36] hover:border-[#F5A623]/60 hover:text-[#F5A623] transition-colors",
                          },
                          "Core .a ↓"
                        ),
                      ])
                    ),
                  ]);
                })
              ),
            ]),
          ]),
          m("div", { class: "card-surface rounded-2xl p-6 space-y-3" }, [
            m("h2", { class: "font-display text-lg font-bold" }, p.verifyTitle),
            m(CopyBlock, {
              text: `curl -fsSLO ${baseDownload}/SHA256SUMS.txt && sha256sum -c --ignore-missing SHA256SUMS.txt`,
              compact: true,
            }),
          ]),
        ])
      );
    },
  };

  // --- Mount Mithril SPA with /:lang/... routing (safe on GitHub Pages) ---
  const root = document.getElementById("app");
  m.route.prefix = "#!";
  const defaultLang = Lang.detectDefault();

  m.route(root, `/${defaultLang}`, {
    "/:lang": HomePage,
    "/:lang/install": InstallPage,
    "/:lang/docs": DocsPage,
    "/:lang/docs/:section": DocsPage,
    "/:lang/compile": CompilePage,
    "/:lang/releases": ReleasesPage,
  });
})();
