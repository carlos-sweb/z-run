/* global m */
(function () {
  "use strict";

  const { Lang, SEO, renderRichText } = window.ZRUN;

  const DocsPage = {
    oninit(vnode) {
      vnode.state.query = "";
      vnode.state.mobileNavOpen = false;
      vnode.state.lastSection = null;
    },
    renderBlock(block, ui) {
      const { DocCodeCard } = window.ZRUN.components;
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
        case "image":
          return m("figure", { class: "card-surface rounded-2xl p-5 flex flex-col sm:flex-row items-center gap-5" }, [
            m("div", { class: "bg-white p-3 rounded-xl shadow-md shrink-0" }, [
              m("img", {
                src: block.src,
                alt: block.alt || "",
                width: block.width || 220,
                height: block.height || 220,
                class: "block rounded-lg",
                loading: "lazy",
              }),
            ]),
            m("figcaption", { class: "space-y-2 text-center sm:text-left" }, [
              block.title ? m("div", { class: "font-display font-bold text-base text-[#F5A623]" }, block.title) : null,
              block.caption
                ? m("p", { class: "text-xs sm:text-sm text-[#D1D5DB] leading-relaxed" }, renderRichText(block.caption))
                : null,
            ]),
          ]);
        default:
          return null;
      }
    },
    view(vnode) {
      const { Layout } = window.ZRUN.components;
      const lang = Lang.current();
      const docs = (window.ZRUN_DOCS && (window.ZRUN_DOCS[lang] || window.ZRUN_DOCS[Lang.defaultCode] || window.ZRUN_DOCS.en)) || null;
      if (!docs) {
        return Layout(
          m("div", { class: "max-w-6xl mx-auto px-4 sm:px-6 py-16 text-sm font-mono text-[#949BA8]" }, "Loading...")
        );
      }

      const sections = docs.sections;
      const reqId = m.route.param("section") || sections[0].id;
      const curIdx = Math.max(0, sections.findIndex((s) => s.id === reqId));
      const section = sections[curIdx] || sections[0];

      SEO.update(`${section.title} — z-run Docs`, section.summary);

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
            m("aside", { class: "hidden lg:block lg:col-span-3 sticky top-20 max-h-[calc(100vh-6rem)] overflow-y-auto pr-2" },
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

  // RouteResolver: loads only ./i18n/{lang}.json + ./datadoc-{lang}.json on demand (cached in memory)
  const DocsRoute = {
    onmatch(args) {
      const lang = Lang.isSupported(args.lang) ? args.lang : Lang.detectDefault();
      return Promise.all([
        Lang.load(lang),
        window.ZRUN_DOCS_LOADER.load(lang),
      ]).then(() => DocsPage);
    },
  };

  window.ZRUN.pages.DocsPage = DocsPage;
  window.ZRUN.pages.DocsRoute = DocsRoute;
})();
