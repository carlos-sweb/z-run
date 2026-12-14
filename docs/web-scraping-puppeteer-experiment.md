# Proyecto / Experimento: `z-scrape` — Web Scraping Especializado (DOM Estático + Post-`window.ready` estilo Puppeteer)

> Relacionado: [modular-ls-experiment.md](modular-ls-experiment.md) (proyecto `zls` vs Bun).

## 1. Objetivo

Construir un motor/herramienta especializada de Web Scraping sobre `z-run` (`z-fetch` + `z-dom v1.0.0` + `z-html v0.1.2` + `z-css v1.0.1`) que cubra **dos niveles de scraping** desde un único binario nativo (sin Chromium ni dependencias C):

1. **Modo 1 — DOM Estático / SSR (`runScripts: false`):**
   - Descarga HTML con `z-fetch` y consulta/extrae con `z-dom` (`querySelectorAll`, CSS4, `getComputedStyle`) a velocidad nativa (~9 ms vs 41–61 ms en Node/V8).
2. **Modo 2 — DOM Dinámico Post-`window.ready` al estilo Puppeteer (`page.goto`, `waitForSelector`, `click`, `type`, `evaluate`):**
   - Ejecuta los scripts de la página **dentro de un `DOM.createSandbox` aislado** (sin acceso a `os.*`), resuelve sub-recursos controlados (`<script src>`, `<link rel="stylesheet">`, `fetch` con política de origen/whitelist), espera el ciclo real `DOMContentLoaded` → `window.load` → `networkidle` y reacciona a cambios del DOM mediante `MutationObserver`.

---

## 2. Hipótesis Falsable

- **H1 (Rendimiento y huella):** Para sitios SSR y sitios con hidratación JS ligera/moderada (sin WebGL/Canvas/layout complejo), `z-scrape` logra **≥ 10x menor consumo de RAM** (< 30 MB vs > 300 MB de Chromium/Puppeteer), **≥ 5x menor latencia por página**, y un binario standalone de **~5–6 MB estático / ~200 KB dinámico** (vs ~400 MB de Puppeteer + Chromium).
- **H2 (Cobertura práctica):** Mediante una API ergonómica estilo Puppeteer (`browser.newPage()`, `page.goto()`, `page.waitForSelector()`, `page.click()`, `page.type()`, `page.evaluate()`, `page.content()`) + `MutationObserver` + carga controlada de `<script src>` y `<link rel="stylesheet">`, es posible scrapear sitios dinámicos con hidratación JS sin levantar un navegador completo.
- **Condición de falsación:** Si en un benchmark de 20 sitios reales (10 SSR + 10 dinámicos JS) más del 50% de los sitios dinámicos fallan por dependencias de APIs de navegador faltantes (ej. `IntersectionObserver`, `ResizeObserver`, `fetch` con cookies complejas, `localStorage`, bundlers pesados), se documentará exactamente qué Web APIs mínimas faltan o si el límite natural de un motor headless sin Chromium está ahí.

---

## 3. Arquitectura Propuesta (`Page` API estilo Puppeteer)

```mermaid
flowchart LR
  User["Script del usuario (Host)"] --> Page["Page API (goto / waitForSelector / click / type / evaluate)"]
  Page --> Net["Resource Loader (z-fetch + CookieJar + política CORS/whitelist)"]
  Page --> SB["DOM.createSandbox (ZRunEngine aislado, sin os.*)"]
  SB --> Lifecycle["loading -> scripts -> DOMContentLoaded -> window.load -> networkidle"]
  SB --> Obs["MutationObserver nativo (dispara waitForSelector sin polling)"]
  SB --> DOM["z-dom v1.0.0 (z-html v0.1.2 + z-css v1.0.1)"]
```

### API objetivo (borrador)

```js
import { launch } from "./zscrape.js";

const browser = await launch({
  userAgent: "z-scrape/0.1",
  allowExternalScripts: true,
  allowedOrigins: ["https://example.com"], // política estricta de red
  timeoutMs: 10000,
});

const page = await browser.newPage();

// Modo 1: rápido (solo HTML/SSR, sin ejecutar JS)
await page.goto("https://example.com", { waitUntil: "parse", runScripts: false });

// Modo 2: estilo Puppeteer (ejecuta scripts en sandbox + espera window.load / selector)
await page.goto("https://example.com/app", { waitUntil: "load", runScripts: true });
await page.waitForSelector("#products .card", { timeout: 5000 });
await page.type("#search", "zig");
await page.click("#search-btn");
await page.waitForSelector("#results .item");

const items = await page.evaluate(() =>
  document.querySelectorAll("#results .item").map((el) => ({
    title: el.querySelector("h3")?.textContent.trim(),
    price: el.querySelector(".price")?.textContent.trim(),
  }))
);

await page.close();
await browser.close();
```

---

## 4. Bloques Técnicos Necesarios (por orden de prioridad)

1. **Resource Loader en el Host (sobre `z-fetch`):**
   - Resolución de URLs relativas (`new URL(href, baseUrl)`).
   - Descarga controlada de `<link rel="stylesheet" href="...">` → inyección con `document.addStylesheet(css)`.
   - Descarga controlada de `<script src="...">` (respetando orden, `defer`, `async`) → ejecución en sandbox con `sb.exec(src)`.
   - `CookieJar` por sesión (`Set-Cookie` → `Cookie` respetando dominio/path).
2. **Puente controlado de `fetch()` + Timers dentro del Sandbox:**
   - Exponer un `fetch()` proxy seguro hacia el host sujeto a `allowedOrigins` / `maxRequests` / `timeoutMs`.
   - Cola de timers (`setTimeout`, `clearTimeout`, `queueMicrotask`) con límite máximo de ticks para alcanzar `networkidle` sin bucles infinitos.
3. **Primitivas interactivas estilo Puppeteer:**
   - `page.waitForSelector(sel, { timeout })`: conectado a `MutationObserver` (`childList: true, subtree: true, attributes: true`) en `z-dom v1.0.0`.
   - `page.click(sel)`: mueve foco (`el.focus()`), actualiza `:hover`/`:active` y despacha `mousedown` → `mouseup` → `click` (`bubbles: true, cancelable: true`).
   - `page.type(sel, text)`: enfoca el `<input>`/`<textarea>`, actualiza `el.value` y despacha `keydown` → `input` → `keyup` → `change`.
   - `page.getComputedStyle(sel, prop)` y `page.content()`.
4. **Web APIs ligeras adicionales dentro del sandbox (según demanda):**
   - `localStorage` / `sessionStorage` en memoria por origen.
   - `URL` / `URLSearchParams` y `history.pushState`.

---

## 5. Plan de Evaluación (Benchmark)

| Dimensión | `z-scrape` (`z-run`) | Node 26 + `happy-dom` | Node 26 + Puppeteer (Chromium) |
| :--- | :---: | :---: | :---: |
| **Tamaño del artefacto** | ~5.5 MB estático / ~200 KB dinámico | Node + `node_modules` | ~400 MB (Chromium) |
| **Cold start** | < 10 ms | ~80–150 ms | ~400–900 ms |
| **RAM pico (10 páginas)** | < 30 MB (objetivo) | ~120–200 MB | ~350–600 MB |
| **Tiempo por página (SSR)** | ~9 ms | ~60 ms | ~150–400 ms |
| **Tiempo por página (JS dinámico)** | Por medir | Por medir | Referencia 100% compatibilidad |

---

## 6. Límites Honestos (Fuera de Alcance)

- **No** pretende reemplazar a Chromium en sitios con Canvas/WebGL, layouts dependientes de `getBoundingClientRect()` real o sistemas anti-bot/CAPTCHA.
- Su nicho ganador es el **80% de scraping industrial/SSR/microservicios** donde levantar Chromium es demasiado lento y costoso en RAM/CPU, pero un parser HTML plano sin ejecución JS ni `window.load` se queda corto.
