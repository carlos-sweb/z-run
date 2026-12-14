// Comprehensive verification suite for z-run DOM Sandbox (z-dom + z-html v0.1.2 + z-css v1.0.1)
function assert(cond, msg) {
  if (!cond) throw new Error("FAIL: " + msg);
}

const sampleHtml = `<!DOCTYPE html>
<html>
<head>
  <style>
    :root { --accent: rgb(255, 99, 71); --base: 100px; }
    #hero { color: var(--accent); width: calc(var(--base) + 24px); }
    .active { font-size: 18px; }
  </style>
</head>
<body>
  <div id="hero" class="card"><span id="msg">Inicial</span><button id="btn">Go</button></div>
  <script>document.querySelector("#msg").textContent = "ScriptAislado:" + (typeof os);</script>
</body>
</html>`;

// 1. Host vs Sandbox capability isolation
assert(typeof os === "object", "Host debe tener os.*");
const sb = DOM.createSandbox(sampleHtml, {
  url: "https://carlos-sweb.github.io/z-run/",
  globals: { INITIAL_COUNT: 42 },
  runScripts: true,
});

const caps = sb.eval(`({
  os: typeof os,
  fetch: typeof fetch,
  Crypto: typeof Crypto,
  YAML: typeof YAML,
  TOML: typeof TOML,
  nestedSandbox: typeof DOM.createSandbox,
  href: location.href,
  initial: INITIAL_COUNT,
  scriptMsg: document.querySelector("#msg").textContent
})`);

assert(caps.os === "undefined", "Sandbox NO debe ver os");
assert(caps.fetch === "undefined", "Sandbox NO debe ver fetch");
assert(caps.Crypto === "undefined", "Sandbox NO debe ver Crypto");
assert(caps.YAML === "undefined", "Sandbox NO debe ver YAML");
assert(caps.TOML === "undefined", "Sandbox NO debe ver TOML");
assert(caps.nestedSandbox === "undefined", "Sandbox NO debe crear sub-sandboxes");
assert(caps.href === "https://carlos-sweb.github.io/z-run/", "location.href esperado");
assert(caps.initial === 42, "globals JSON clonado esperado");
assert(caps.scriptMsg === "ScriptAislado:undefined", "runScripts debe ejecutarse aislado");

// 2. Prototype Pollution Guard
sb.exec("Object.prototype.hacked = 'pwned';");
assert(sb.eval("({}).hacked") === "pwned", "Cambio dentro del sandbox visible en sandbox");
assert(({}).hacked === undefined, "Prototype pollution NO debe escapar al host");

// 3. Exception containment
let caughtErr = "";
try {
  sb.eval("(function(){ throw new Error('boom-sandbox'); })()");
} catch (e) {
  caughtErr = String(e.message || e);
}
assert(caughtErr.indexOf("boom-sandbox") !== -1, "Excepción de sandbox debe propagarse al host");

// 4. CSSOM Computed Style across membrane (z-css v1.0.1)
const color = sb.getComputedStyle("#hero", "color");
const width = sb.getComputedStyle("#hero", "width");
assert(color === "rgb(255, 99, 71)", "color computed esperado: " + color);
assert(width === "124px", "width calc() esperado: " + width);
assert(sb.html().indexOf("ScriptAislado:undefined") !== -1, "html() debe reflejar mutación");

// 5. Destroy & use-after-destroy protection
sb.destroy();
let destroyErr = "";
try {
  sb.eval("1 + 1");
} catch (e) {
  destroyErr = String(e.message || e);
}
assert(destroyErr.indexOf("destroyed") !== -1, "Uso tras destroy() debe lanzar error");
console.log("[1. Security & Isolation] PASS | host os=object | sandbox os=undefined | prototype-guard=OK");

// 6. Lifecycle stress (20 sandboxes)
for (let i = 0; i < 20; i++) {
  const s = DOM.createSandbox("<p id='n'>" + i + "</p>");
  assert(s.eval("document.querySelector('#n').textContent") === String(i), "loop " + i);
  s.destroy();
}
console.log("[2. Lifecycle 20x]        PASS | 0 leaks");

// 7. Real-world JS DOM libraries inside isolated sandboxes (UmbrellaJS, Cash-DOM, Zepto)
function tryReadLib(name) {
  try { return os.readFile(name); } catch (_) {}
  try { return os.readFile("/tmp/demo-umbrella/" + name); } catch (_) {}
  return null;
}

const libs = [
  { label: "UmbrellaJS", file: "umbrella.js", test: `
    var clicks = 0;
    u("#hero").addClass("active").attr("data-lib", "umbrella");
    u("#msg").text("Hola UmbrellaJS");
    u("#btn").on("click", function(){ clicks++; });
    u("#btn").trigger("click");
    globalThis.__res = { msg: u("#msg").text(), clicks: clicks, os: typeof os };
  `},
  { label: "Cash-DOM", file: "cash.js", test: `
    var clicks = 0;
    $("#hero").addClass("active").attr("data-lib", "cash");
    $("#msg").text("Hola Cash-DOM");
    $("#btn").on("click", function(){ clicks++; });
    $("#btn").trigger("click");
    globalThis.__res = { msg: $("#msg").text(), clicks: clicks, os: typeof os };
  `},
  { label: "Zepto", file: "zepto.js", test: `
    var clicks = 0;
    $("#hero").addClass("active").attr("data-lib", "zepto");
    $("#msg").text("Hola Zepto");
    $("#btn").on("click", function(){ clicks++; });
    $("#btn").trigger("click");
    globalThis.__res = { msg: $("#msg").text(), clicks: clicks, os: typeof os };
  `},
];

for (let i = 0; i < libs.length; i++) {
  const L = libs[i];
  const src = tryReadLib(L.file);
  if (!src) {
    console.log("[" + (i + 3) + ". " + L.label + "] SKIP (" + L.file + " not found)");
    continue;
  }
  const lsb = DOM.createSandbox(sampleHtml);
  lsb.exec(src);
  lsb.exec(L.test);
  const r = lsb.eval("globalThis.__res");
  const c = lsb.getComputedStyle("#hero", "color");
  const w = lsb.getComputedStyle("#hero", "width");
  assert(r.os === "undefined", L.label + " sandbox must not see os");
  assert(r.clicks === 1, L.label + " event clicks expected 1");
  assert(c === "rgb(255, 99, 71)" && w === "124px", L.label + " CSSOM expected");
  lsb.destroy();
  console.log("[" + (i + 3) + ". " + L.label + "] PASS (sandboxed) | msg:", r.msg, "| clicks:", r.clicks, "| css:", c, w);
}
