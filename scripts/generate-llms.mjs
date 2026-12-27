#!/usr/bin/env node
/**
 * Generates English-only LLM plain-text documentation + multilingual SEO sitemap
 * directly from the site's single source of truth (data.js + docs.js + locales.json + i18n/en.json + datadoc-en.json).
 *
 * Outputs (all .txt, Markdown-formatted inside plain text):
 *   - llms.txt            (English master index, llmstxt.org format)
 *   - llms-full.txt       (English complete documentation in one file)
 *   - docs/en/<id>.txt    (One focused file per section, EN)
 *   - sitemap.xml         (SEO sitemap with hreflang alternates for all locales in locales.json)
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

  const localesJson = JSON.parse(fs.readFileSync(path.join(ROOT, "locales.json"), "utf8"));
  const enUi = JSON.parse(fs.readFileSync(path.join(ROOT, "i18n", "en.json"), "utf8"));
  data.i18n = { en: enUi };

  const dictEn = JSON.parse(fs.readFileSync(path.join(ROOT, "datadoc-en.json"), "utf8"));
  const otherDicts = {};
  for (const f of fs.readdirSync(ROOT)) {
    const m = f.match(/^datadoc-([a-z0-9_-]+)\.json$/i);
    if (m && m[1] !== "en") {
      otherDicts[m[1]] = JSON.parse(fs.readFileSync(path.join(ROOT, f), "utf8"));
    }
  }

  return {
    data,
    locales: localesJson.locales || [{ code: "en" }],
    dictEn,
    otherDicts,
    bundleEn: loader.compileBundle(dictEn, null),
  };
}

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
    case "cards":
      return (block.items || [])
        .map((it) => `- **${String(it.title || "").trim()}**: ${String(it.desc || "").trim()}`)
        .join("\n");
    case "table": {
      const headers = (block.headers || []).map(escapeTableCell);
      if (headers.length === 0) return "";
      const sep = headers.map(() => "---");
      const rows = (block.rows || []).map(
        (row) => `| ${headers.map((_, i) => escapeTableCell(row[i] ?? "")).join(" | ")} |`
      );
      return [`| ${headers.join(" | ")} |`, `| ${sep.join(" | ")} |`, ...rows].join("\n");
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

function renderSectionFile(section, index, bundle, data) {
  const base = data.pagesUrl.replace(/\/+$/, "");
  const groupObj = bundle.groups.find((g) => g.id === section.group);
  const groupLabel = groupObj ? `${groupObj.label} (\`${section.group}\`)` : `\`${section.group}\``;
  const prev = index > 0 ? bundle.sections[index - 1] : null;
  const next = index < bundle.sections.length - 1 ? bundle.sections[index + 1] : null;

  const lines = [`# ${section.title}${section.badge ? ` (${section.badge})` : ""}`, ""];
  if (section.summary) lines.push(`> ${section.summary}`, "");

  lines.push(`- **Version**: ${data.tag}`, `- **Section**: \`${section.id}\` — ${groupLabel}`);
  if (section.keywords) lines.push(`- **Keywords**: ${section.keywords}`);
  lines.push(
    `- **LLM Index**: ${base}/llms.txt`,
    `- **Full Documentation**: ${base}/llms-full.txt`,
    `- **Web URL (SPA)**: ${base}/#!/en/docs/${section.id}`,
    `- **Repository**: ${data.repo}`,
    "",
    "---",
    "",
    renderSectionBody(section, base),
    "",
    "---",
    "",
    "## Navigation",
    ""
  );

  if (prev) lines.push(`- Previous: [${prev.title}](${base}/docs/en/${prev.id}.txt)`);
  if (next) lines.push(`- Next: [${next.title}](${base}/docs/en/${next.id}.txt)`);
  lines.push(`- Full index: [llms.txt](${base}/llms.txt)`, "");

  return lines.join("\n");
}

function renderIndexFile(bundle, data) {
  const base = data.pagesUrl.replace(/\/+$/, "");
  const i18n = data.i18n.en;
  const introSection = bundle.sections.find((s) => s.id === "intro");
  const ecoTable = introSection ? introSection.blocks.find((b) => b.type === "table") : null;

  const lines = [
    `# z-run — Native JavaScript & TypeScript Runtime written in Zig 0.17 (${data.tag})`,
    "",
    `> ${i18n.hero.sub}`,
    "",
    `Note for LLMs: the web portal (${base}/) is a Mithril.js hash-routed SPA (\`#!/en/...\`). Use these static \`.txt\` files to read the complete, up-to-date English documentation without executing JavaScript.`,
    "",
    "## Key Facts",
    "",
    `- **Current Version**: ${data.tag}`,
    `- **Repository**: ${data.repo}`,
    `- **Releases & Binaries**: ${data.repo}/releases`,
    `- **License**: MIT`,
  ];

  for (const metric of i18n.metrics || []) {
    lines.push(`- **${metric.label}**: ${metric.value} (${metric.detail})`);
  }

  lines.push("", "## Quick Install", "", renderCodeFence(data.installCmd, "bash"), "");

  if (Array.isArray(i18n.installTabs) && i18n.installTabs.length > 1) {
    lines.push("### Build From Source Alternatives", "");
    for (const tab of i18n.installTabs.slice(1)) {
      lines.push(`- **${tab.label}**: \`${tab.cmd}\` — ${tab.note}`);
    }
    lines.push("");
  }

  if (ecoTable) {
    lines.push("## Modular z-* Ecosystem", "", renderBlock(ecoTable, base), "");
  }

  lines.push(
    "## Complete Documentation (Single File)",
    "",
    `- [llms-full.txt](${base}/llms-full.txt): all ${bundle.sections.length} sections concatenated in English.`,
    "",
    "## Documentation Sections",
    ""
  );

  for (const group of bundle.groups) {
    const groupSections = bundle.sections.filter((s) => s.group === group.id);
    if (groupSections.length === 0) continue;
    lines.push(`### ${group.label}`, "");
    for (const s of groupSections) {
      const desc = s.summary ? `: ${s.summary}` : "";
      lines.push(`- [${s.title}](${base}/docs/en/${s.id}.txt)${desc}`);
    }
    lines.push("");
  }

  return lines.join("\n");
}

function renderFullFile(bundle, data) {
  const base = data.pagesUrl.replace(/\/+$/, "");
  const parts = [renderIndexFile(bundle, data).trimEnd()];

  for (let i = 0; i < bundle.sections.length; i++) {
    const s = bundle.sections[i];
    const sectionHeader = [
      `## ${i + 1}. ${s.title}${s.badge ? ` (${s.badge})` : ""}`,
      "",
      s.summary ? `> ${s.summary}` : "",
      "",
      `- **Section**: \`${s.id}\` | **Standalone file**: ${base}/docs/en/${s.id}.txt | **Web**: ${base}/#!/en/docs/${s.id}`,
    ]
      .filter((line, idx, arr) => !(line === "" && arr[idx - 1] === ""))
      .join("\n");

    const body = renderSectionBody(s, base).replace(/^## /gm, "### ");
    parts.push(`${sectionHeader}\n\n${body}`);
  }

  return parts.join("\n\n---\n\n") + "\n";
}

function renderSitemap(bundleEn, locales, data) {
  const base = data.pagesUrl.replace(/\/+$/, "");
  const hreflangs = locales
    .map((l) => `    <xhtml:link rel="alternate" hreflang="${l.code}" href="${base}/#!/${l.code}" />`)
    .concat([`    <xhtml:link rel="alternate" hreflang="x-default" href="${base}/" />`])
    .join("\n");

  const entries = [
    [
      "  <url>",
      `    <loc>${base}/</loc>`,
      hreflangs,
      "    <changefreq>weekly</changefreq>",
      "    <priority>1.0</priority>",
      "  </url>",
    ].join("\n"),
    `  <url>\n    <loc>${base}/llms.txt</loc>\n    <changefreq>weekly</changefreq>\n    <priority>0.9</priority>\n  </url>`,
    `  <url>\n    <loc>${base}/llms-full.txt</loc>\n    <changefreq>weekly</changefreq>\n    <priority>0.9</priority>\n  </url>`,
  ];

  for (const s of bundleEn.sections) {
    entries.push(
      `  <url>\n    <loc>${base}/docs/en/${s.id}.txt</loc>\n    <changefreq>weekly</changefreq>\n    <priority>0.7</priority>\n  </url>`
    );
  }

  return [
    `<?xml version="1.0" encoding="UTF-8"?>`,
    `<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9"`,
    `        xmlns:xhtml="http://www.w3.org/1999/xhtml">`,
    entries.join("\n"),
    `</urlset>`,
    "",
  ].join("\n");
}

function collectKeyParityWarnings(dictEn, otherDicts) {
  const warnings = [];
  const secEn = dictEn.sections || {};
  for (const [lang, dict] of Object.entries(otherDicts)) {
    const secOther = dict.sections || {};
    const allSections = new Set([...Object.keys(secEn), ...Object.keys(secOther)]);
    for (const sec of allSections) {
      if (!secEn[sec]) {
        warnings.push(`Extra section "${sec}" in datadoc-${lang}.json`);
        continue;
      }
      if (!secOther[sec]) {
        warnings.push(`Missing section "${sec}" in datadoc-${lang}.json`);
        continue;
      }
      const keysEn = new Set(Object.keys(secEn[sec]));
      const keysOther = new Set(Object.keys(secOther[sec]));
      for (const k of keysEn) {
        if (!keysOther.has(k)) warnings.push(`Missing key "${sec}.${k}" in datadoc-${lang}.json`);
      }
      for (const k of keysOther) {
        if (!keysEn.has(k)) warnings.push(`Extra key "${sec}.${k}" in datadoc-${lang}.json`);
      }
    }
  }
  return warnings;
}

function collectStaleVersionWarnings(bundleEn, currentVersion) {
  const warnings = [];
  const verRe = /\bv(0\.1\.\d+)\b/g;
  for (const s of bundleEn.sections) {
    const text = s.summary || "";
    let m;
    while ((m = verRe.exec(text)) !== null) {
      if (m[1] !== currentVersion) {
        warnings.push(`Possible stale z-run version "v${m[1]}" (current v${currentVersion}) in en/${s.id} summary`);
      }
    }
  }
  return warnings;
}

function main() {
  const { data, locales, dictEn, otherDicts, bundleEn } = loadSources();
  const outputs = new Map();
  const errors = [];

  for (const s of bundleEn.sections) {
    const found = JSON.stringify(s).match(/\{\{[\w.-]+\}\}/g);
    if (found) {
      errors.push(`Unresolved placeholder(s) in en/${s.id}: ${[...new Set(found)].join(", ")}`);
    }
  }

  outputs.set("llms.txt", renderIndexFile(bundleEn, data));
  outputs.set("llms-full.txt", renderFullFile(bundleEn, data));
  outputs.set("sitemap.xml", renderSitemap(bundleEn, locales, data));

  bundleEn.sections.forEach((section, idx) => {
    outputs.set(`docs/en/${section.id}.txt`, renderSectionFile(section, idx, bundleEn, data));
  });

  const warnings = [
    ...collectKeyParityWarnings(dictEn, otherDicts),
    ...collectStaleVersionWarnings(bundleEn, data.version),
  ];

  // Ensure only docs/en/*.txt exists under docs/
  const expectedDocs = new Set([...outputs.keys()].filter((p) => p.startsWith("docs/")));
  const docsRoot = path.join(ROOT, "docs");
  if (fs.existsSync(docsRoot)) {
    for (const sub of fs.readdirSync(docsRoot)) {
      const subPath = path.join(docsRoot, sub);
      if (fs.statSync(subPath).isDirectory()) {
        if (sub !== "en") {
          if (CHECK_ONLY) {
            errors.push(`Unexpected non-English docs directory: docs/${sub}/`);
          } else {
            fs.rmSync(subPath, { recursive: true, force: true });
            console.log(`Removed non-English dir: docs/${sub}/`);
          }
          continue;
        }
        for (const entry of fs.readdirSync(subPath)) {
          const rel = `docs/${sub}/${entry}`;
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
    }
  }

  if (CHECK_ONLY) {
    for (const [rel, expected] of outputs.entries()) {
      const abs = path.join(ROOT, rel);
      if (!fs.existsSync(abs)) {
        errors.push(`Missing generated file: ${rel}`);
        continue;
      }
      if (fs.readFileSync(abs, "utf8") !== expected) {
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
      `OK: ${outputs.size} English LLM/SEO doc files verified in sync (z-run ${data.tag}, ${bundleEn.sections.length} sections, ${locales.length} SEO locales).`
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
  console.log(`Generated ${outputs.size} English LLM/SEO files (${(totalBytes / 1024).toFixed(1)} KB total) for z-run ${data.tag}.`);
}

main();
