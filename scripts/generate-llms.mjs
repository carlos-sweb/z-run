#!/usr/bin/env node
/**
 * Generates LLM-friendly plain-text documentation directly from the site's
 * single source of truth (data.js + docs.js + datadoc-en.json + datadoc-es.json).
 *
 * Outputs (all .txt, Markdown-formatted inside plain text):
 *   - llms.txt            (English master index, llmstxt.org format)
 *   - llms-full.txt       (English complete documentation in one file)
 *   - llms-es.txt         (Spanish index)
 *   - llms-es-full.txt    (Spanish complete documentation in one file)
 *   - docs/en/<id>.txt    (One focused file per section, EN)
 *   - docs/es/<id>.txt    (One focused file per section, ES)
 *   - sitemap.xml         (Sitemap covering root + llms*.txt + all section .txt files)
 *
 * Usage:
 *   node scripts/generate-llms.mjs          Write all generated files
 *   node scripts/generate-llms.mjs --check  Validate freshness & consistency (exit 1 on drift)
 */

import fs from "node:fs";
import path from "node:path";
import vm from "node:vm";
import { fileURLToPath } from "node:url";

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);
const ROOT = path.resolve(__dirname, "..");
const CHECK_ONLY = process.argv.includes("--check");

// --- Load SSOT into an isolated VM sandbox (zero browser dependencies) ---
function loadSources() {
  const sandbox = { window: {}, console };
  vm.runInNewContext(fs.readFileSync(path.join(ROOT, "data.js"), "utf8"), sandbox, {
    filename: "data.js",
  });
  vm.runInNewContext(fs.readFileSync(path.join(ROOT, "docs.js"), "utf8"), sandbox, {
    filename: "docs.js",
  });

  const data = sandbox.window.ZRUN_DATA;
  const loader = sandbox.window.ZRUN_DOCS_LOADER;
  if (!data || !loader || typeof loader.compileBundle !== "function") {
    throw new Error("Failed to load ZRUN_DATA / ZRUN_DOCS_LOADER from data.js and docs.js");
  }

  // Load locales manifest and per-language UI JSONs (fallback to data.i18n if present)
  const localesPath = path.join(ROOT, "locales.json");
  const localesJson = fs.existsSync(localesPath)
    ? JSON.parse(fs.readFileSync(localesPath, "utf8"))
    : { default: "en", locales: [{ code: "en" }, { code: "es" }] };

  data.i18n = data.i18n || {};
  for (const loc of localesJson.locales || []) {
    const i18nPath = path.join(ROOT, "i18n", `${loc.code}.json`);
    if (fs.existsSync(i18nPath)) {
      data.i18n[loc.code] = JSON.parse(fs.readFileSync(i18nPath, "utf8"));
    }
  }

  const dictEn = JSON.parse(fs.readFileSync(path.join(ROOT, "datadoc-en.json"), "utf8"));
  const dictEs = JSON.parse(fs.readFileSync(path.join(ROOT, "datadoc-es.json"), "utf8"));

  return {
    data,
    dictEn,
    dictEs,
    bundles: {
      en: loader.compileBundle(dictEn, dictEs),
      es: loader.compileBundle(dictEs, dictEn),
    },
  };
}

// --- Markdown-in-.txt rendering helpers ---
function escapeTableCell(value) {
  return String(value ?? "")
    .replace(/\r?\n+/g, " ")
    .replace(/\|/g, "\\|")
    .trim();
}

function resolveUrl(src, pagesUrl) {
  const s = String(src || "").trim();
  if (/^https?:\/\//i.test(s)) return s;
  const base = pagesUrl.replace(/\/+$/, "");
  const clean = s.replace(/^\.?\//, "");
  return `${base}/${clean}`;
}

function renderCodeFence(code, lang) {
  const body = String(code ?? "").replace(/\r\n/g, "\n").replace(/\n+$/, "");
  // Pick a fence length longer than any backtick run inside the snippet
  const matches = body.match(/`{3,}/g);
  const maxRun = matches ? Math.max(...matches.map((m) => m.length)) : 2;
  const fence = "`".repeat(Math.max(3, maxRun + 1));
  return `${fence}${lang || ""}\n${body}\n${fence}`;
}

function renderBlock(block, pagesUrl) {
  switch (block.type) {
    case "heading":
      return `## ${String(block.text || "").trim()}`;
    case "prose":
      return String(block.text || "").trim();
    case "code":
      return renderCodeFence(block.code, block.lang);
    case "cards": {
      const lines = (block.items || []).map(
        (it) => `- **${String(it.title || "").trim()}**: ${String(it.desc || "").trim()}`
      );
      return lines.join("\n");
    }
    case "table": {
      const headers = (block.headers || []).map(escapeTableCell);
      if (headers.length === 0) return "";
      const sep = headers.map(() => "---");
      const rows = (block.rows || []).map((row) =>
        `| ${headers.map((_, i) => escapeTableCell(row[i] ?? "")).join(" | ")} |`
      );
      return [
        `| ${headers.join(" | ")} |`,
        `| ${sep.join(" | ")} |`,
        ...rows,
      ].join("\n");
    }
    case "callout": {
      const kindMap = { warning: "WARNING", tip: "TIP", note: "NOTE" };
      const tag = kindMap[block.kind] || "NOTE";
      const title = String(block.title || "").trim();
      const text = String(block.text || "").trim();
      const header = title ? `> [!${tag}] ${title}` : `> [!${tag}]`;
      const bodyLines = text
        .split(/\r?\n/)
        .map((line) => (line.trim() ? `> ${line}` : ">"));
      return [header, ...bodyLines].join("\n");
    }
    case "image": {
      const url = resolveUrl(block.src, pagesUrl);
      const alt = String(block.alt || block.title || "Image").trim();
      const parts = [`![${alt}](${url})`];
      if (block.caption) parts.push(`*${String(block.caption).trim()}*`);
      return parts.join("\n");
    }
    default:
      return "";
  }
}

function renderSectionBody(section, pagesUrl) {
  return section.blocks
    .map((b) => renderBlock(b, pagesUrl))
    .filter((chunk) => chunk.length > 0)
    .join("\n\n");
}

function renderSectionFile(section, index, bundle, lang, data) {
  const base = data.pagesUrl.replace(/\/+$/, "");
  const otherLang = lang === "en" ? "es" : "en";
  const isEs = lang === "es";
  const groupObj = bundle.groups.find((g) => g.id === section.group);
  const groupLabel = groupObj ? `${groupObj.label} (\`${section.group}\`)` : `\`${section.group}\``;
  const prev = index > 0 ? bundle.sections[index - 1] : null;
  const next = index < bundle.sections.length - 1 ? bundle.sections[index + 1] : null;

  const lines = [
    `# ${section.title}${section.badge ? ` (${section.badge})` : ""}`,
    "",
  ];

  if (section.summary) {
    lines.push(`> ${section.summary}`, "");
  }

  lines.push(
    isEs ? `- **Versión**: ${data.tag}` : `- **Version**: ${data.tag}`,
    isEs ? `- **Sección**: \`${section.id}\` — ${groupLabel}` : `- **Section**: \`${section.id}\` — ${groupLabel}`
  );
  if (section.keywords) {
    lines.push(isEs ? `- **Palabras clave**: ${section.keywords}` : `- **Keywords**: ${section.keywords}`);
  }
  lines.push(
    isEs
      ? `- **Índice LLM (ES)**: ${base}/llms-es.txt`
      : `- **LLM Index (EN)**: ${base}/llms.txt`,
    isEs
      ? `- **Documentación completa (ES)**: ${base}/llms-es-full.txt`
      : `- **Full Documentation (EN)**: ${base}/llms-full.txt`,
    isEs
      ? `- **Versión en inglés**: ${base}/docs/en/${section.id}.txt`
      : `- **Spanish Version**: ${base}/docs/es/${section.id}.txt`,
    isEs
      ? `- **URL Web (SPA)**: ${base}/#!/es/docs/${section.id}`
      : `- **Web URL (SPA)**: ${base}/#!/en/docs/${section.id}`,
    isEs
      ? `- **Repositorio**: ${data.repo}`
      : `- **Repository**: ${data.repo}`,
    "",
    "---",
    "",
    renderSectionBody(section, base),
    "",
    "---",
    "",
    isEs ? "## Navegación" : "## Navigation",
    ""
  );

  if (prev) {
    lines.push(
      isEs
        ? `- Anterior: [${prev.title}](${base}/docs/es/${prev.id}.txt)`
        : `- Previous: [${prev.title}](${base}/docs/en/${prev.id}.txt)`
    );
  }
  if (next) {
    lines.push(
      isEs
        ? `- Siguiente: [${next.title}](${base}/docs/es/${next.id}.txt)`
        : `- Next: [${next.title}](${base}/docs/en/${next.id}.txt)`
    );
  }
  lines.push(
    isEs
      ? `- Índice completo: [llms-es.txt](${base}/llms-es.txt)`
      : `- Full index: [llms.txt](${base}/llms.txt)`,
    ""
  );

  return lines.join("\n");
}

function renderIndexFile(bundle, lang, data) {
  const base = data.pagesUrl.replace(/\/+$/, "");
  const isEs = lang === "es";
  const i18n = data.i18n[lang];
  const introSection = bundle.sections.find((s) => s.id === "intro");
  const ecoTable = introSection ? introSection.blocks.find((b) => b.type === "table") : null;

  const lines = [
    isEs
      ? `# z-run — Runtime Nativo de JavaScript y TypeScript en Zig 0.17 (${data.tag})`
      : `# z-run — Native JavaScript & TypeScript Runtime written in Zig 0.17 (${data.tag})`,
    "",
    `> ${i18n.hero.sub}`,
    "",
    isEs
      ? `Nota para LLMs: el portal web (${base}/) es una SPA en Mithril.js con rutas hash (\`#!/es/...\`). Usa estos archivos \`.txt\` estáticos para leer la documentación completa y actualizada sin ejecutar JavaScript.`
      : `Note for LLMs: the web portal (${base}/) is a Mithril.js hash-routed SPA (\`#!/en/...\`). Use these static \`.txt\` files to read the complete, up-to-date documentation without executing JavaScript.`,
    "",
    isEs ? "## Datos clave" : "## Key Facts",
    "",
    isEs ? `- **Versión actual**: ${data.tag}` : `- **Current Version**: ${data.tag}`,
    isEs ? `- **Repositorio**: ${data.repo}` : `- **Repository**: ${data.repo}`,
    isEs ? `- **Releases y binarios**: ${data.repo}/releases` : `- **Releases & Binaries**: ${data.repo}/releases`,
    isEs ? `- **Licencia**: MIT` : `- **License**: MIT`,
  ];

  for (const metric of i18n.metrics || []) {
    lines.push(`- **${metric.label}**: ${metric.value} (${metric.detail})`);
  }

  lines.push(
    "",
    isEs ? "## Instalación rápida" : "## Quick Install",
    "",
    renderCodeFence(data.installCmd, "bash"),
    ""
  );

  if (Array.isArray(i18n.installTabs) && i18n.installTabs.length > 1) {
    lines.push(isEs ? "### Alternativas desde fuente" : "### Build From Source Alternatives", "");
    for (const tab of i18n.installTabs.slice(1)) {
      lines.push(`- **${tab.label}**: \`${tab.cmd}\` — ${tab.note}`);
    }
    lines.push("");
  }

  if (ecoTable) {
    lines.push(
      isEs ? "## Ecosistema modular z-*" : "## Modular z-* Ecosystem",
      "",
      renderBlock(ecoTable, base),
      ""
    );
  }

  lines.push(
    isEs ? "## Documentación completa en un solo archivo" : "## Complete Documentation (Single File)",
    "",
    isEs
      ? `- [llms-es-full.txt](${base}/llms-es-full.txt): todas las ${bundle.sections.length} secciones en español.`
      : `- [llms-full.txt](${base}/llms-full.txt): all ${bundle.sections.length} sections concatenated in English.`,
    isEs
      ? `- [llms.txt](${base}/llms.txt): English index (primary edition).`
      : `- [llms-es.txt](${base}/llms-es.txt): Spanish documentation index.`,
    "",
    isEs ? "## Secciones de la documentación" : "## Documentation Sections",
    ""
  );

  for (const group of bundle.groups) {
    const groupSections = bundle.sections.filter((s) => s.group === group.id);
    if (groupSections.length === 0) continue;
    lines.push(`### ${group.label}`, "");
    for (const s of groupSections) {
      const desc = s.summary ? `: ${s.summary}` : "";
      lines.push(`- [${s.title}](${base}/docs/${lang}/${s.id}.txt)${desc}`);
    }
    lines.push("");
  }

  return lines.join("\n");
}

function renderFullFile(bundle, lang, data) {
  const base = data.pagesUrl.replace(/\/+$/, "");
  const isEs = lang === "es";
  const parts = [renderIndexFile(bundle, lang, data).trimEnd()];

  for (let i = 0; i < bundle.sections.length; i++) {
    const s = bundle.sections[i];
    const sectionHeader = [
      `## ${i + 1}. ${s.title}${s.badge ? ` (${s.badge})` : ""}`,
      "",
      s.summary ? `> ${s.summary}` : "",
      "",
      isEs
        ? `- **Sección**: \`${s.id}\` | **Archivo individual**: ${base}/docs/es/${s.id}.txt | **Web**: ${base}/#!/es/docs/${s.id}`
        : `- **Section**: \`${s.id}\` | **Standalone file**: ${base}/docs/en/${s.id}.txt | **Web**: ${base}/#!/en/docs/${s.id}`,
    ]
      .filter((line, idx, arr) => !(line === "" && arr[idx - 1] === ""))
      .join("\n");

    const body = renderSectionBody(s, base)
      // Demote section-internal H2 to H3 inside the concatenated full document
      .replace(/^## /gm, "### ");

    parts.push(`${sectionHeader}\n\n${body}`);
  }

  return parts.join("\n\n---\n\n") + "\n";
}

function renderSitemap(bundles, data) {
  const base = data.pagesUrl.replace(/\/+$/, "");
  const urls = [
    { loc: `${base}/`, changefreq: "weekly", priority: "1.0" },
    { loc: `${base}/llms.txt`, changefreq: "weekly", priority: "0.9" },
    { loc: `${base}/llms-full.txt`, changefreq: "weekly", priority: "0.9" },
    { loc: `${base}/llms-es.txt`, changefreq: "weekly", priority: "0.8" },
    { loc: `${base}/llms-es-full.txt`, changefreq: "weekly", priority: "0.8" },
  ];

  for (const lang of ["en", "es"]) {
    for (const s of bundles[lang].sections) {
      urls.push({
        loc: `${base}/docs/${lang}/${s.id}.txt`,
        changefreq: "weekly",
        priority: "0.7",
      });
    }
  }

  const body = urls
    .map(
      (u) =>
        `  <url>\n    <loc>${u.loc}</loc>\n    <changefreq>${u.changefreq}</changefreq>\n    <priority>${u.priority}</priority>\n  </url>`
    )
    .join("\n");

  return [
    `<?xml version="1.0" encoding="UTF-8"?>`,
    `<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9"`,
    `        xmlns:xhtml="http://www.w3.org/1999/xhtml">`,
    body,
    `</urlset>`,
    "",
  ].join("\n");
}

// --- Validation helpers ---
function collectKeyParityWarnings(dictEn, dictEs) {
  const warnings = [];
  const secEn = dictEn.sections || {};
  const secEs = dictEs.sections || {};
  const allSections = new Set([...Object.keys(secEn), ...Object.keys(secEs)]);
  for (const sec of allSections) {
    if (!secEn[sec]) {
      warnings.push(`Missing section "${sec}" in datadoc-en.json`);
      continue;
    }
    if (!secEs[sec]) {
      warnings.push(`Missing section "${sec}" in datadoc-es.json`);
      continue;
    }
    const keysEn = new Set(Object.keys(secEn[sec]));
    const keysEs = new Set(Object.keys(secEs[sec]));
    for (const k of keysEn) {
      if (!keysEs.has(k)) warnings.push(`Missing key "${sec}.${k}" in datadoc-es.json`);
    }
    for (const k of keysEs) {
      if (!keysEn.has(k)) warnings.push(`Missing key "${sec}.${k}" in datadoc-en.json`);
    }
  }
  return warnings;
}

function collectStaleVersionWarnings(bundles, currentVersion) {
  const warnings = [];
  const verRe = /\bv(0\.1\.\d+)\b/g;
  for (const lang of ["en", "es"]) {
    for (const s of bundles[lang].sections) {
      const text = s.summary || "";
      let m;
      while ((m = verRe.exec(text)) !== null) {
        if (m[1] !== currentVersion) {
          warnings.push(`Possible stale z-run version "v${m[1]}" (current v${currentVersion}) in ${lang}/${s.id} summary`);
        }
      }
    }
  }
  return warnings;
}

// --- Main ---
function main() {
  const { data, dictEn, dictEs, bundles } = loadSources();
  const outputs = new Map();
  const errors = [];

  // Check for unresolved placeholders in compiled bundles
  for (const lang of ["en", "es"]) {
    for (const s of bundles[lang].sections) {
      const found = JSON.stringify(s).match(/\{\{[\w.-]+\}\}/g);
      if (found) {
        errors.push(`Unresolved placeholder(s) in ${lang}/${s.id}: ${[...new Set(found)].join(", ")}`);
      }
    }
  }

  // Build output map (relative POSIX paths)
  outputs.set("llms.txt", renderIndexFile(bundles.en, "en", data));
  outputs.set("llms-full.txt", renderFullFile(bundles.en, "en", data));
  outputs.set("llms-es.txt", renderIndexFile(bundles.es, "es", data));
  outputs.set("llms-es-full.txt", renderFullFile(bundles.es, "es", data));
  outputs.set("sitemap.xml", renderSitemap(bundles, data));

  for (const lang of ["en", "es"]) {
    bundles[lang].sections.forEach((section, idx) => {
      outputs.set(
        `docs/${lang}/${section.id}.txt`,
        renderSectionFile(section, idx, bundles[lang], lang, data)
      );
    });
  }

  const warnings = [
    ...collectKeyParityWarnings(dictEn, dictEs),
    ...collectStaleVersionWarnings(bundles, data.version),
  ];

  // Detect orphan files under docs/{en,es}/
  const expectedDocs = new Set([...outputs.keys()].filter((p) => p.startsWith("docs/")));
  for (const lang of ["en", "es"]) {
    const dir = path.join(ROOT, "docs", lang);
    if (!fs.existsSync(dir)) continue;
    for (const entry of fs.readdirSync(dir)) {
      const rel = `docs/${lang}/${entry}`;
      if (!expectedDocs.has(rel)) {
        if (CHECK_ONLY) {
          errors.push(`Orphan file found: ${rel}`);
        } else {
          fs.rmSync(path.join(ROOT, rel), { force: true });
          console.log(`Removed orphan: ${rel}`);
        }
      }
    }
  }

  if (CHECK_ONLY) {
    for (const [rel, expected] of outputs.entries()) {
      const abs = path.join(ROOT, rel);
      if (!fs.existsSync(abs)) {
        errors.push(`Missing generated file: ${rel}`);
        continue;
      }
      const actual = fs.readFileSync(abs, "utf8");
      if (actual !== expected) {
        errors.push(`Out of sync: ${rel}`);
      }
    }

    for (const w of warnings) console.warn(`WARN: ${w}`);
    if (errors.length > 0) {
      for (const e of errors) console.error(`ERROR: ${e}`);
      console.error("\nRun `npm run generate:llms` to regenerate all LLM documentation files.");
      process.exit(1);
    }
    console.log(
      `OK: ${outputs.size} LLM doc files verified in sync (z-run ${data.tag}, ${bundles.en.sections.length} sections x 2 languages).`
    );
    return;
  }

  if (errors.length > 0) {
    for (const e of errors) console.error(`ERROR: ${e}`);
    process.exit(1);
  }

  let totalBytes = 0;
  for (const [rel, content] of outputs.entries()) {
    const abs = path.join(ROOT, rel);
    fs.mkdirSync(path.dirname(abs), { recursive: true });
    fs.writeFileSync(abs, content, "utf8");
    totalBytes += Buffer.byteLength(content, "utf8");
  }

  for (const w of warnings) console.warn(`WARN: ${w}`);
  console.log(
    `Generated ${outputs.size} files (${(totalBytes / 1024).toFixed(1)} KB total) for z-run ${data.tag}.`
  );
}

main();
