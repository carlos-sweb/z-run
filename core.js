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

  // --- Async Language Registry & Loader (manifest-driven: ./locales.json + ./i18n/{lang}.json) ---
  const FALLBACK_LOCALES = [
    { code: "en", label: "EN", native: "English", dir: "ltr", flag: "FlagUs" },
    { code: "es", label: "ES", native: "Español", dir: "ltr", flag: "FlagEs" },
  ];
  const i18nCache = {};
  const i18nInflight = {};
  let manifestPromise = null;

  const Lang = {
    defaultCode: "en",
    manifest: FALLBACK_LOCALES.slice(),
    list() {
      return Lang.manifest;
    },
    getMeta(code) {
      const c = String(code || "").toLowerCase();
      return Lang.manifest.find((l) => l.code === c) || null;
    },
    isSupported(code) {
      return Boolean(Lang.getMeta(code));
    },
    loadManifest() {
      if (manifestPromise) return manifestPromise;
      const ver = D.assetRev || D.version || "1";
      manifestPromise = fetch(`./locales.json?v=${encodeURIComponent(ver)}`)
        .then((res) => {
          if (!res.ok) throw new Error(`HTTP ${res.status} loading locales.json`);
          return res.json();
        })
        .then((json) => {
          if (json && Array.isArray(json.locales) && json.locales.length > 0) {
            Lang.manifest = json.locales;
            Lang.defaultCode = Lang.isSupported(json.default) ? json.default : json.locales[0].code;
          }
          return Lang.manifest;
        })
        .catch(() => Lang.manifest);
      return manifestPromise;
    },
    detectDefault() {
      try {
        const saved = localStorage.getItem("zrun-lang");
        if (saved && Lang.isSupported(saved)) return saved;
      } catch (_) {}
      const prefs = Array.isArray(navigator.languages) && navigator.languages.length > 0
        ? navigator.languages
        : [navigator.language || navigator.userLanguage || ""];
      for (const raw of prefs) {
        const code = String(raw || "").trim().toLowerCase().replace(/_/g, "-");
        if (!code) continue;
        if (Lang.isSupported(code)) return code;
        const base = code.split("-")[0];
        if (base && Lang.isSupported(base)) return base;
      }
      return Lang.defaultCode;
    },
    applyDocument(code) {
      const meta = Lang.getMeta(code) || Lang.getMeta(Lang.defaultCode);
      document.documentElement.lang = (meta && meta.code) || Lang.defaultCode;
      document.documentElement.dir = (meta && meta.dir) || "ltr";
    },
    load(code) {
      const target = Lang.isSupported(code) ? String(code).toLowerCase() : Lang.defaultCode;
      if (i18nCache[target]) {
        Lang.applyDocument(target);
        return Promise.resolve(i18nCache[target]);
      }
      if (i18nInflight[target]) return i18nInflight[target];

      const ver = D.assetRev || D.version || "1";
      const url = `./i18n/${encodeURIComponent(target)}.json?v=${encodeURIComponent(ver)}`;
      i18nInflight[target] = fetch(url)
        .then((res) => {
          if (!res.ok) throw new Error(`HTTP ${res.status} loading ${url}`);
          return res.json();
        })
        .then((dict) => {
          i18nCache[target] = dict;
          D.i18n = D.i18n || {};
          D.i18n[target] = dict;
          delete i18nInflight[target];
          Lang.applyDocument(target);
          return dict;
        })
        .catch((err) => {
          delete i18nInflight[target];
          if (target !== Lang.defaultCode) {
            return Lang.load(Lang.defaultCode);
          }
          throw err;
        });
      return i18nInflight[target];
    },
    init() {
      return Lang.loadManifest().then(() => {
        const hash = String(window.location.hash || "").replace(/^#!/, "");
        const mSeg = hash.match(/^\/([a-zA-Z0-9_-]+)(?=\/|$)/);
        const initial = mSeg && Lang.isSupported(mSeg[1]) ? mSeg[1].toLowerCase() : Lang.detectDefault();
        return Lang.load(initial).then(() => initial);
      });
    },
    current() {
      const p = m.route && m.route.param ? m.route.param("lang") : null;
      const lang = p && Lang.isSupported(p) ? p.toLowerCase() : Lang.detectDefault();
      Lang.applyDocument(lang);
      return lang;
    },
    t() {
      const cur = Lang.current();
      return i18nCache[cur] || i18nCache[Lang.defaultCode] || (D.i18n && (D.i18n[cur] || D.i18n[Lang.defaultCode]));
    },
    path(subpath) {
      const lang = Lang.current();
      if (!subpath || subpath === "/") return `/${lang}`;
      return `/${lang}${subpath.startsWith("/") ? subpath : "/" + subpath}`;
    },
    switchTo(nextLang) {
      if (!Lang.isSupported(nextLang)) return;
      try {
        localStorage.setItem("zrun-lang", nextLang);
      } catch (_) {}
      const cur = m.route.get() || "/";
      const rest = cur.replace(/^\/[a-zA-Z0-9_-]+(?=\/|$)/, "");
      m.route.set(`/${nextLang}${rest}`);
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

  function renderInlineLinks(text) {
    const parts = String(text).split(/(\[[^\]]+\]\(https?:\/\/[^)]+\))/g);
    return parts.map((part) => {
      const lm = part.match(/^\[([^\]]+)\]\((https?:\/\/[^)]+)\)$/);
      if (lm) {
        return m(
          "a",
          {
            href: lm[2],
            target: "_blank",
            rel: "noopener noreferrer",
            class: "underline text-[#F5A623] hover:text-[#FBBF24] break-all",
          },
          renderInlineCode(lm[1])
        );
      }
      return renderInlineCode(part);
    });
  }

  function renderRichText(text) {
    const parts = String(text).split(/(\*\*[^*]+\*\*)/g);
    return parts.map((part) => {
      if (part.startsWith("**") && part.endsWith("**") && part.length >= 4) {
        return m("strong", { class: "font-semibold text-[#F4F5F7]" }, renderInlineLinks(part.slice(2, -2)));
      }
      return renderInlineLinks(part);
    });
  }

  // --- Custom Prism.js grammar for Blood (https://blood-lang.org/) ---
  if (window.Prism && window.Prism.languages && !window.Prism.languages.blood) {
    window.Prism.languages.blood = {
      comment: {
        pattern: /\/\/.*/,
        greedy: true,
      },
      string: {
        pattern: /c?"(?:\\.|[^"\\\r\n])*"/,
        greedy: true,
      },
      annotation: {
        pattern: /@[a-zA-Z_]\w*/,
        alias: "decorator",
      },
      keyword: /\b(?:pub|priv|fn|struct|enum|union|trait|impl|let|mut|move|const|static|match|if|else|while|for|in|loop|break|continue|return|needs|fails|provide|try|catch|defer|errdefer|test|assert|extern|service|namespace|linear|as|where|Package|Ffi|Link|Dep|Grant)\b/,
      boolean: /\b(?:true|false)\b/,
      "class-name": /\b(?:u8|u16|u32|u64|u128|i8|i16|i32|i64|i128|f32|f64|bool|char|str|Vec|Option|Result|Bytes|Map|Set|Ptr|MutPtr|CStr|CSize|StatsBuf|Some|None|Ok|Err)\b/,
      function: /\b[a-z_]\w*(?=\s*(?:<[^>]+>)?\s*\()/,
      number: /\b(?:0x[\da-fA-F_]+|0b[01_]+|0o[0-7_]+|\d+(?:\.\d+)?(?:[eE][+-]?\d+)?(?:[ui](?:8|16|32|64|128)|f(?:32|64))?)\b/,
      operator: /=>|->|\.\.=|\.\.|&&|\|\||[=!<>]=|[-+*/%=&|^!<>?]/,
      punctuation: /[{}[\];(),.:]/,
    };
  }

  // --- Prism.js syntax highlighter helper ---
  function highlightCode(code, lang) {
    if (!window.Prism || !window.Prism.languages) return null;
    const map = { js: "javascript", ts: "typescript", sh: "bash", bash: "bash", zig: "zig", blood: "blood" };
    const key = map[lang] || lang;
    const grammar = window.Prism.languages[key];
    if (!grammar) return null;
    try {
      return window.Prism.highlight(code, grammar, key);
    } catch (_) {
      return null;
    }
  }

  // --- Dynamic per-route SEO meta tags (memoized to avoid redundant DOM writes) ---
  let lastSeoKey = "";
  function setMeta(selector, content) {
    const el = document.querySelector(selector);
    if (el && content) el.setAttribute("content", content);
  }
  const SEO = {
    update(title, description) {
      const dict = Lang.t();
      const t = title || (dict && dict.pageTitle) || "z-run";
      const d = description || "";
      const key = `${t}||${d}`;
      if (key === lastSeoKey) return;
      lastSeoKey = key;
      document.title = t;
      if (d) {
        setMeta('meta[name="description"]', d);
        setMeta('meta[property="og:description"]', d);
        setMeta('meta[name="twitter:description"]', d);
      }
      setMeta('meta[property="og:title"]', t);
      setMeta('meta[name="twitter:title"]', t);
    },
  };

  // --- Lucide-Mithril icon helper (graceful fallback before ESM loads) ---
  function Icon(name, attrs, fallback) {
    const Comp = window.ZRUN_ICONS && window.ZRUN_ICONS[name];
    if (Comp) {
      return m(Comp, Object.assign({ size: 15, strokeWidth: 2, class: "inline-block shrink-0" }, attrs || {}));
    }
    return fallback ? m("span", { "aria-hidden": "true" }, fallback) : null;
  }

  const prev = window.ZRUN || {};
  window.ZRUN = Object.assign(prev, {
    Theme,
    Lang,
    SEO,
    Icon,
    renderInlineCode,
    renderRichText,
    highlightCode,
    components: prev.components || {},
    pages: prev.pages || {},
  });
})();
