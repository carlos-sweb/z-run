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
      const list = Array.isArray(navigator.languages) && navigator.languages.length > 0
        ? navigator.languages
        : [navigator.language || navigator.userLanguage || ""];
      for (const raw of list) {
        const code = String(raw || "").trim().toLowerCase();
        if (!code) continue;
        if (code === "es" || code.startsWith("es-") || code.startsWith("es_")) return "es";
        if (code === "en" || code.startsWith("en-") || code.startsWith("en_")) return "en";
      }
      return "en";
    },
    current() {
      const p = m.route.param("lang");
      const lang = p === "en" || p === "es" ? p : Lang.detectDefault();
      document.documentElement.lang = lang;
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

  // --- Dynamic per-route SEO meta tags (memoized to avoid redundant DOM writes) ---
  let lastSeoKey = "";
  function setMeta(selector, content) {
    const el = document.querySelector(selector);
    if (el && content) el.setAttribute("content", content);
  }
  const SEO = {
    update(title, description) {
      const t = title || D.i18n[Lang.current()].pageTitle;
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
