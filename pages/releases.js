/* global m, ZRUN_DATA */
(function () {
  "use strict";

  const D = window.ZRUN_DATA;
  const { Lang, SEO } = window.ZRUN;

  const ReleasesPage = {
    oninit(vnode) {
      vnode.state.filter = "ALL";
    },
    view(vnode) {
      const { Layout, CopyBlock } = window.ZRUN.components;
      const p = Lang.t().releasesPage;
      SEO.update(`${p.title} (${D.tag}) — z-run`, p.sub);
      const filters = [
        { id: "ALL", label: p.allFilter },
        { id: "Linux", label: "Linux" },
        { id: "macOS", label: "macOS" },
        { id: "FreeBSD", label: "FreeBSD" },
        { id: "Windows", label: "Windows" },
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
                  const bundleFile = `zrun-sdk-${D.tag}.tar.gz`;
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
                            href: `${baseDownload}/${bundleFile}`,
                            title: `${bundleFile} (libzrun-core + libzrun + all plugins .a/.so + zrun_sdk.zig + zrun.h)`,
                            class: "inline-flex items-center gap-1 px-3 py-1.5 rounded-lg text-xs font-mono bg-[#1B1E27] text-[#D1D5DB] border border-[#262A36] hover:border-[#F5A623]/60 hover:text-[#F5A623] transition-colors",
                          },
                          "SDK Bundle ↓"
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
          m("div", { class: "card-surface rounded-2xl p-6 space-y-4" }, [
            m("div", [
              m("h2", { class: "font-display text-lg font-bold" }, Lang.current() === "es" ? "Librerías y plugins precompilados (C-ABI v1)" : "Precompiled Libraries & Plugins (C-ABI v1)"),
              m("p", { class: "text-xs text-[#949BA8] mt-1" }, Lang.current() === "es"
                ? "9 targets estáticos (.a/.lib incl. Windows x64/ARM64) + 3 Linux GNU dinámicos (.so) publicados en 1 archivo unificado por repo."
                : "9 static targets (.a/.lib incl. Windows x64/ARM64) + 3 Linux GNU dynamic targets (.so) published as 1 unified archive per repo."),
            ]),
            m("div", { class: "grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-3 gap-3" },
              [
                { name: "libzregex", tag: "v1.0.1", repo: "z-regex", size: "6.3 MB (14 targets)", desc: "ECMA-262 RegExp + Unicode 16 + JIT (.a/.lib/.so/.dll)" },
                { name: "libzjson", tag: "v1.0.1", repo: "z-json", size: "976 KB (14 targets)", desc: "RFC 8259 SIMD JSON C-ABI v1 (0 deps; swappable stub)" },
                { name: "libzyaml", tag: "v1.0.1", repo: "z-yaml", size: "1.4 MB (14 targets)", desc: "YAML 1.2 Core Schema SIMD C-ABI v1 (structured errors, parse/parseAll/stringify/validate)" },
                { name: "libztoml", tag: "v1.0.1", repo: "z-toml", size: "1.1 MB (14 targets)", desc: "TOML 1.0.0 SIMD C-ABI v1 (884/884 toml-test, structured errors, parse/stringify/validate)" },
                { name: "libzkdl", tag: "v0.1.3", repo: "z-kdl", size: "3.4 MB (14 targets)", desc: "KDL v2.0.0 (338/338 spec, KDL.validate, AST, structured errors & canonical serializer)" },
                { name: "libzmd", tag: "v1.0.1", repo: "z-md", size: "4.1 MB (14 targets)", desc: "CommonMark 0.31.2 (652/652 spec, AST, structured errors & safe HTML5 renderer)" },
                { name: "libzxml", tag: "v0.1.3", repo: "z-xml", size: "2.7 MB (14 targets)", desc: "W3C XML 1.0 5th Ed. (568/568 xmlconf, XML.validate, structured errors, Billion Laughs guard)" },
                { name: "libzshell", tag: "v0.1.1", repo: "z-shell", size: "14 targets", desc: "Pure-Zig cross-platform Shell engine (pipelines, builtins, globs)" },
                { name: "libzdom", tag: "v1.0.0", repo: "z-dom", size: "14 targets", desc: "WHATWG DOM + CSSOM + isolated JS sandbox (with z-html & z-css)" },
                { name: "libzfetch", tag: "v0.1.0", repo: "z-fetch", size: "30 MB (14 targets)", desc: "WHATWG fetch(), Headers, HTTP/1.1 + TLS 1.2/1.3 (0 C deps)" },
                { name: "libzvoca", tag: "v0.4.0", repo: "z-voca", size: "6.0 MB (12 targets)", desc: "Voca.* (all 67 methods + chain, standalone C-ABI v1)" },
                { name: "libzargs", tag: "v0.4.0", repo: "z-args", size: "908 KB (12 targets)", desc: "ParseArgs (all 4 tiers: simple/Builder/Schema/Commands, standalone C-ABI v1)" },
                { name: "libzcrypto", tag: "v0.3.0", repo: "z-crypto", size: "1.5 MB (12 targets)", desc: "Crypto (all 9 namespaces + os.crypto, standalone C-ABI v1)" },
                { name: "libzqr", tag: "v1.7.0", repo: "z-libqr", size: "4.6 MB (14 targets)", desc: "Qr.* (Tiers 1–3, encode/decode/SVG + pure-Zig PNG)" },
                { name: "libzpng", tag: "v0.1.0", repo: "z-png", size: "648 KB (14 targets)", desc: "ISO/IEC 15948 PNG (176/176 PngSuite, 0 C deps)" },
                { name: "libztemporal", tag: "v0.3.0", repo: "z-temporal", size: "560 KB (14 targets)", desc: "TC39 Temporal C-ABI v1 (.a/.lib/.so/.dll)" },
              ].map((lib) =>
                m(
                  "a",
                  {
                    href: `https://github.com/carlos-sweb/${lib.repo}/releases/tag/${lib.tag}`,
                    target: "_blank",
                    rel: "noopener noreferrer",
                    class: "flex flex-col justify-between p-3.5 rounded-xl bg-[#13151B] border border-[#262A36] hover:border-[#F5A623]/60 transition-colors",
                  },
                  [
                    m("div", { class: "flex items-center justify-between gap-2" }, [
                      m("span", { class: "font-mono text-sm font-semibold text-[#F4F5F7]" }, lib.name),
                      m("span", { class: "font-mono text-[11px] px-2 py-0.5 rounded bg-[#F5A623]/15 text-[#F5A623]" }, `${lib.tag} ↗`),
                    ]),
                    m("p", { class: "text-xs text-[#949BA8] mt-1.5" }, lib.desc),
                    m("span", { class: "font-mono text-[11px] text-[#6B7280] mt-2" }, `${lib.size} · .a + .so`),
                  ]
                )
              )
            ),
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

  window.ZRUN.pages.ReleasesPage = ReleasesPage;
})();
