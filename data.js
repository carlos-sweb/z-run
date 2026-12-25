window.ZRUN_DATA = {
  version: "0.1.60",
  assetRev: "0.1.60-r1",
  tag: "v0.1.60",
  repo: "https://github.com/carlos-sweb/z-run",
  pagesUrl: "https://carlos-sweb.github.io/z-run",
  installCmd: "curl -fsSL https://carlos-sweb.github.io/z-run/install.sh | bash",

  i18n: {
    es: {
      pageTitle: "z-run — Runtime nativo de JavaScript y TypeScript escrito en Zig",
      nav: { home: "Inicio", install: "Instalar", docs: "Docs", compile: "Compilar", releases: "Binarios" },
      theme: { toLight: "Claro", toDark: "Oscuro", toLightTitle: "Cambiar a modo claro", toDarkTitle: "Cambiar a modo oscuro" },
      copy: { idle: "Copiar", done: "Copiado", aria: "Copiar comando" },
      footer: { tagline: "· Escrito en Zig 0.17 · Licencia MIT", docs: "Documentación" },
      hero: {
        h1Pre: "Ejecuta ",
        h1Mid: " y ",
        h1Post: " en un solo binario nativo.",
        sub: "z-run es un runtime ligero escrito desde cero en Zig 0.17. Sin dependencias externas, con Shell (z-shell), DOM Engine (HTML5 + CSS 2026), Fetch (HTTP/TLS), Crypto, YAML, TOML, KDL, Markdown, XML, QR (SVG/PNG), Temporal y compilación a ejecutables standalone o microservicios dinámicos de ~184 KB.",
        ctaDocs: "Leer documentación",
        ctaBinaries: "Descargar binarios (9 targets)",
      },
      installTabs: [
        {
          id: "bash",
          label: "Linux / macOS / BSD",
          cmd: "curl -fsSL https://carlos-sweb.github.io/z-run/install.sh | bash",
          note: "Detecta tu OS y arquitectura, verifica SHA256 e instala en ~/.z-run/bin/z-run.",
        },
        {
          id: "zig",
          label: "Desde fuente (Zig 0.17)",
          cmd: "git clone https://github.com/carlos-sweb/z-run && cd z-run && zig build install -Doptimize=ReleaseFast",
          note: "Compilación nativa con Zig 0.17.0. Las dependencias se descargan con hashes verificados.",
        },
        {
          id: "js-only",
          label: "Binario solo JS",
          cmd: "zig build install -Doptimize=ReleaseFast -Dts=false -Dcrypto=false -Dyaml=false -Dtoml=false",
          note: "Desactiva módulos en tiempo de compilación: el linker ni siquiera los incluye.",
        },
      ],
      metrics: [
        { value: "100.00%", label: "Test262 ejecutados", detail: "45,639 / 45,639 PASS · 0 FAIL · 92/92 áreas" },
        { value: "99.54%", label: "Conformidad TS", detail: "Suite oficial TypeScript (modo --ts-strip-only)" },
        { value: "0", label: "Dependencias runtime", detail: "Binario nativo estático compilado con Zig 0.17" },
        { value: "9", label: "Targets cross-compilados", detail: "Linux musl (x64/ARM64/RISC-V), macOS, FreeBSD y Windows" },
      ],
      home: {
        batteriesTitle: "Todo lo esencial en un binario.",
        batteriesSub: "Construido sobre el ecosistema modular z-* en Zig: motor ECMAScript completo, utilidades del sistema y librerías nativas listas para usar sin `npm install`.",
        quickTitle: "Listo en 10 segundos",
        quickSub: "Instala el binario precompilado para tu arquitectura, ejecuta scripts JS/TS o compila tu propio CLI independiente.",
        quickLink: "Ver guía completa de instalación →",
      },
      demos: [
        {
          id: "console",
          label: "Console",
          cmd: "z-run -e 'console.log({ user: \"John\", tags: [\"zig\", \"js\"], ok: true }); console.table([{ lang: \"Zig\", fast: true }, { lang: \"JS\", fast: true }])'",
          lines: [
            '{',
            '  user: <span class="t-green">"John"</span>,',
            '  tags: [<span class="t-green">"zig"</span>, <span class="t-green">"js"</span>],',
            '  ok: <span class="t-yellow">true</span>,',
            '}',
            '┌───┬──────┬──────┐',
            '│   │ <span class="t-bold">lang</span> │ <span class="t-bold">fast</span> │',
            '├───┼──────┼──────┤',
            '│ <span class="t-yellow">0</span> │ Zig  │ <span class="t-yellow">true</span> │',
            '│ <span class="t-yellow">1</span> │ JS   │ <span class="t-yellow">true</span> │',
            '└───┴──────┴──────┘',
          ],
        },
        {
          id: "ts",
          label: "TypeScript",
          cmd: "z-run app.ts",
          code: [
            '<span class="t-cyan">interface</span> User { name: <span class="t-yellow">string</span>; role: <span class="t-green">"admin"</span> | <span class="t-green">"dev"</span> }',
            '<span class="t-cyan">enum</span> Status { Ready = <span class="t-yellow">1</span>, Running }',
            '<span class="t-cyan">const</span> u: User = { name: <span class="t-green">"John"</span>, role: <span class="t-green">"admin"</span> };',
            'console.log(u.name, Status[Status.Running]);',
          ],
          lines: [
            'John Running',
            '<span class="t-dim"># Ejecuta .ts/.mts/.cts directo sin tsc ni node_modules</span>',
            '<span class="t-dim"># Compatible con Zod, Valibot, Radash, Neverthrow y Superstruct</span>',
          ],
        },
        {
          id: "crypto",
          label: "Crypto & UUID",
          cmd: "z-run -e 'console.log({ id: Crypto.uuid.v7(), sha: Crypto.hash.sha256(\"z-run\").slice(0, 16) })'",
          lines: [
            '{',
            '  id: <span class="t-green">"0195f1b4-3c8a-7d2e-9f01-a4c6e8b02d1f"</span>,',
            '  sha: <span class="t-green">"3bcac954788baadd"</span>,',
            '}',
            '<span class="t-dim"># Incluye UUID v4/v7, SHA-256/512, BLAKE3, HMAC, AEAD, TOTP y JWS</span>',
          ],
        },
        {
          id: "compile",
          label: "z-run compile",
          cmd: "z-run compile app.ts -o ./my-cli && ./my-cli --hello",
          lines: [
            '<span class="t-green">✓</span> Empaquetado ./my-cli (binario standalone autoextraíble)',
            'Hola desde un binario nativo sin instalar nada',
            '<span class="t-dim"># Distribuye un solo ejecutable con tu script JS o TS embebido</span>',
          ],
        },
        {
          id: "data",
          label: "YAML / TOML",
          cmd: "z-run -e 'console.log(TOML.parse(\"port = 8080\\nname = \\\"api\\\"\"))'",
          lines: [
            '{',
            '  port: <span class="t-yellow">8080</span>,',
            '  name: <span class="t-green">"api"</span>,',
            '}',
            '<span class="t-dim"># YAML.parse/stringify y TOML.parse/stringify nativos en Zig</span>',
          ],
        },
      ],
      features: [
        {
          badge: "ECMAScript 2025",
          title: "100% Test262 sin atajos",
          desc: "Bytecode VM + tree-walker con 45,639 / 45,639 tests ejecutados en verde: ES Modules, Top-Level await, import attributes, Temporal (4,611/4,611), RegExp /v, Proxy, Decorators Stage 3, TCO y Atomics.",
        },
        {
          badge: "z-ts integrado",
          title: "TypeScript directo, sin build",
          desc: "Ejecuta archivos .ts, .mts y .cts al vuelo con type-stripping + enum, namespace y parameter properties. Soporta modo estricto --ts-strip-only (99.54% conformidad oficial).",
        },
        {
          badge: "Baterías en Zig",
          title: "Crypto, Formatos, Voca y Args",
          desc: "Globales nativos sin instalar paquetes: Crypto (UUID v4/v7, SHA, BLAKE3, HMAC, AEAD, TOTP, JWS), YAML, TOML, KDL, Markdown, XML, Voca y ParseArgs.",
        },
        {
          badge: "Un solo ejecutable",
          title: "Compila scripts a binarios",
          desc: "Con `z-run compile app.ts -o app` generas un binario nativo standalone listo para copiar a cualquier servidor sin instalar runtime.",
        },
        {
          badge: "Modularidad real",
          title: "Apaga lo que no necesites",
          desc: "Flags de compilación `-Dts=false`, `-Dcrypto=false`, `-Dyaml=false`, `-Dtoml=false`, `-Dvoca=false`, `-Dargs=false` eliminan el código muerto desde el linker.",
        },
        {
          badge: "DX de terminal",
          title: "Console expresivo y con color",
          desc: "Paleta ANSI automática en TTY (respeta NO_COLOR/FORCE_COLOR), objetos multi-línea, console.table Unicode, Map/Set/TypedArray, printf (%s/%d/%o/%j), time, count y group.",
        },
      ],
      installPage: {
        eyebrow: "INSTALACIÓN",
        title: "Instala z-run en tu sistema",
        sub: "Binarios nativos precompilados con Zig 0.17 para Linux (musl estático y GNU .so), macOS, FreeBSD y Windows.",
        s1Title: "1. Instalador rápido (recomendado)",
        s1Desc: "Detecta automáticamente tu sistema operativo y arquitectura, descarga el tarball oficial desde GitHub Releases, valida el hash SHA256 y agrega `~/.z-run/bin` a tu PATH.",
        s1Ver: "Para instalar una versión específica:",
        s2Title: "2. Verifica la instalación",
        s3Title: "3. Compilar desde fuente (Zig 0.17.0)",
        s3Desc: "Si prefieres compilar localmente o personalizar qué módulos se incluyen en el binario:",
        s3JsOnly: "Compilación sin TypeScript (binario solo JavaScript):",
        s4Title: "Desinstalar",
      },
      docsPage: {
        eyebrow: "DOCUMENTACIÓN",
        title: "Guía rápida y referencia",
        sub: "Todo lo que necesitas para escribir scripts en JavaScript o TypeScript con z-run.",
        cliTitle: "Opciones de línea de comandos",
        colFlag: "Comando / Flag",
        colDesc: "Descripción",
        apisTitle: "APIs incluidas",
        cliFlags: [
          { flag: "z-run <script.js|ts> [args...]", desc: "Ejecuta un script (autodetecta ES Module, Classic Script y TypeScript)." },
          { flag: "-e, --eval <code>", desc: "Evalúa una cadena de código directamente." },
          { flag: "-p, --print", desc: "Con -e, imprime el valor resultante con formato coloreado." },
          { flag: "--ts", desc: "Fuerza modo TypeScript para -e, --preload, REPL o scripts sin extensión .ts." },
          { flag: "--ts-strip-only", desc: "Modo estricto compatible con Node: rechaza enum, namespace y parameter properties." },
          { flag: "--module / --script", desc: "Fuerza el goal symbol como ES Module o Classic Script." },
          { flag: "--preload <file>", desc: "Evalúa un archivo previo antes de ejecutar el script principal." },
          { flag: "--engine=bytecode|ast|tree", desc: "Selecciona el motor de ejecución (bytecode por defecto)." },
          { flag: "--disasm", desc: "Muestra el desensamblado de bytecode antes de ejecutar." },
          { flag: "z-run compile <file> -o <out>", desc: "Empaqueta un script .js o .ts en un binario ejecutable standalone." },
          { flag: "-v, --version / -h, --help", desc: "Imprime la versión instalada o la ayuda de CLI." },
        ],
        apis: [
          {
            title: "Global os (archivos, argumentos y salida)",
            code: `const raw = os.readFile("config.toml");
os.writeFile("out.txt", "listo\\n");
console.log(os.args); // argumentos después del script
os.exit(0);`,
          },
          {
            title: "Crypto & UUID (nativo en Zig)",
            code: `Crypto.uuid.v4();                  // UUID aleatorio
Crypto.uuid.v7();                  // UUID ordenable por tiempo
Crypto.hash.sha256("hola");        // SHA-256 hex (también sha512, blake3)
Crypto.hmac.sha256("clave", "msg");
Crypto.totp.generate("JBSWY3DPEHPK3PXP");
Crypto.jws.sign({ sub: "1" }, "secret");`,
          },
          {
            title: "YAML, TOML, Voca y ParseArgs",
            code: `const cfg = TOML.parse(os.readFile("app.toml"));
const yml = YAML.stringify({ env: "prod", replicas: 3 });
const slug = Voca.slugify("Hola Mundo desde z-run!");
const cli = ParseArgs.simple(os.args, { port: { type: "number", default: 8080 } });`,
          },
          {
            title: "Console expresivo (colores automáticos en TTY)",
            code: `console.log({ user: "John", active: true, score: 99 });
console.table([{ id: 1, name: "Ana" }, { id: 2, name: "Luis" }]);
console.time("carga");
console.count("req");
console.timeEnd("carga");
console.group("detalle"); console.log("anidado"); console.groupEnd();`,
          },
          {
            title: "Alcance de TypeScript (z-ts)",
            code: `// Soportado: tipos, interfaces, generics, as/satisfies, type imports,
// enum (numéricos, string y reverse mapping), namespace y parameter properties.
// Ejecución directa:
//   z-run app.ts
// Modo estricto compatible con Node (solo sintaxis borrable):
//   z-run --ts-strip-only app.ts`,
          },
        ],
      },
      compilePage: {
        eyebrow: "EJECUTABLES STANDALONE",
        title: "Compila tu script a un binario",
        sub: "Empaqueta un archivo .js o .ts junto con el motor en un único ejecutable nativo sin dependencias externas.",
        m1Title: "Modo 1: z-run compile (instantáneo)",
        m1Desc: "Crea un binario autoextraíble anexando tu script (ya preprocesado si es TypeScript) al ejecutable de z-run. No requiere tener Zig instalado en la máquina.",
        m2Title: "Modo 2: Embebido en build-time (Zig)",
        m2Desc: "Usa `@embedFile` para compilar un binario mínimo optimizado para cualquier arquitectura soportada por Zig.",
        flagsTitle: "Recorte modular por feature flags",
        flagsDesc: "Cada flag elimina tanto la superficie JS como la dependencia Zig correspondiente del grafo de compilación:",
        flags: [
          { opt: "-Dts=false", effect: "Elimina z-ts (binario solo JavaScript)." },
          { opt: "-Dregex=false", effect: "Reemplaza z-regex por un stub liviano (~2 KB), ahorrando ~1.6 MB." },
          { opt: "-Dtemporal=false", effect: "Reemplaza TC39 Temporal por un stub (~2 KB), ahorrando ~1.8 MB." },
          { opt: "-Dcrypto=false", effect: "Elimina el global Crypto y sus dependencias z-crypto/z-uuid." },
          { opt: "-Dcrypto-<submod>=false", effect: "Recorte fino por submódulo: uuid, random, hash, hmac, aead, password, base32, totp, jws." },
          { opt: "-Dyaml=false", effect: "Elimina el global YAML." },
          { opt: "-Dtoml=false", effect: "Elimina el global TOML." },
          { opt: "-Dvoca=false", effect: "Elimina el global Voca." },
          { opt: "-Dargs=false", effect: "Elimina el global ParseArgs y os.argsParser." },
          { opt: "qr = true (zrun.toml)", effect: "Plugin opcional SDK: habilita Qr (SVG/ASCII/PNG) enlazando libzqr." },
          { opt: "fetch = true (zrun.toml)", effect: "Plugin opcional SDK: habilita fetch() y Headers (HTTP/TLS 1.3) enlazando libzfetch." },
          { opt: "dom = true (zrun.toml)", effect: "Plugin opcional SDK: habilita DOM (WHATWG HTML5 + CSSOM + sandbox) enlazando libzdom." },
        ],
      },
      releasesPage: {
        eyebrowPrefix: "BINARIOS OFICIALES",
        title: "Descarga directa por arquitectura",
        sub: "Todos los binarios CLI y paquetes SDK (libzrun.a + zrun_sdk.zig + zrun.h) se cross-compilan localmente con Zig 0.17 en modo ReleaseFast y se publican con suma SHA256 verificable.",
        allFilter: "Todos",
        colTarget: "Target Zig",
        colOs: "OS",
        colArch: "Arquitectura",
        colNotes: "Notas",
        colDownload: "Descarga (CLI / SDK)",
        verifyTitle: "Verificación manual de integridad",
        targetNotes: {
          "x86_64-linux-musl": "PC / servidores Intel & AMD · 2.6 MB (estático)",
          "aarch64-linux-musl": "AWS Graviton, Raspberry Pi 4/5, ARM64 · 2.4 MB (estático)",
          "riscv64-linux-musl": "Placas y servidores RISC-V 64 · 2.6 MB (estático)",
          "aarch64-macos": "Mac Apple Silicon M1 / M2 / M3 / M4 · 2.4 MB",
          "x86_64-macos": "Mac Intel 64-bit · 2.5 MB",
          "x86_64-freebsd": "Servidores FreeBSD 64-bit · 3.0 MB",
          "aarch64-freebsd": "FreeBSD ARM64 · 2.9 MB",
          "x86_64-windows-gnu": "Windows 10/11 64-bit (z-run.exe) · 3.3 MB",
          "aarch64-windows-gnu": "Windows ARM64 (z-run.exe) · 3.2 MB",
        },
      },
    },

    en: {
      pageTitle: "z-run — Native JavaScript & TypeScript runtime written in Zig",
      nav: { home: "Home", install: "Install", docs: "Docs", compile: "Compile", releases: "Binaries" },
      theme: { toLight: "Light", toDark: "Dark", toLightTitle: "Switch to light mode", toDarkTitle: "Switch to dark mode" },
      copy: { idle: "Copy", done: "Copied", aria: "Copy command" },
      footer: { tagline: "· Written in Zig 0.17 · MIT License", docs: "Documentation" },
      hero: {
        h1Pre: "Run ",
        h1Mid: " and ",
        h1Post: " in a single native binary.",
        sub: "z-run is a minimal runtime written from scratch in Zig 0.17. Zero external dependencies, with DOM Engine (HTML5 + CSS 2026), Fetch (HTTP/TLS), Crypto, YAML, TOML, KDL, Markdown, XML, QR (SVG/PNG), Temporal, and compilation to standalone binaries or ~184 KB dynamic microservices.",
        ctaDocs: "Read documentation",
        ctaBinaries: "Download binaries (9 targets)",
      },
      installTabs: [
        {
          id: "bash",
          label: "Linux / macOS / BSD",
          cmd: "curl -fsSL https://carlos-sweb.github.io/z-run/install.sh | bash",
          note: "Auto-detects your OS & architecture, verifies SHA256, and installs to ~/.z-run/bin/z-run.",
        },
        {
          id: "zig",
          label: "From source (Zig 0.17)",
          cmd: "git clone https://github.com/carlos-sweb/z-run && cd z-run && zig build install -Doptimize=ReleaseFast",
          note: "Native build with Zig 0.17.0. Dependencies are fetched from pinned releases with verified hashes.",
        },
        {
          id: "js-only",
          label: "JS-only binary",
          cmd: "zig build install -Doptimize=ReleaseFast -Dts=false -Dcrypto=false -Dyaml=false -Dtoml=false",
          note: "Disable modules at compile time: the linker strips them completely.",
        },
      ],
      metrics: [
        { value: "100.00%", label: "Test262 executed", detail: "45,639 / 45,639 PASS · 0 FAIL · 92/92 areas" },
        { value: "99.54%", label: "TS Conformance", detail: "Official TypeScript suite (--ts-strip-only mode)" },
        { value: "0", label: "Runtime dependencies", detail: "Single static native binary built with Zig 0.17" },
        { value: "9", label: "Cross-compiled targets", detail: "Linux musl (x64/ARM64/RISC-V), macOS, FreeBSD & Windows" },
      ],
      home: {
        batteriesTitle: "Everything essential in one binary.",
        batteriesSub: "Built on the modular z-* Zig ecosystem: complete ECMAScript engine, OS utilities, and native libraries ready out of the box with no `npm install`.",
        quickTitle: "Up and running in 10 seconds",
        quickSub: "Install the prebuilt binary for your architecture, run JS/TS scripts directly, or bake your own standalone CLI.",
        quickLink: "See full installation guide →",
      },
      demos: [
        {
          id: "console",
          label: "Console",
          cmd: "z-run -e 'console.log({ user: \"John\", tags: [\"zig\", \"js\"], ok: true }); console.table([{ lang: \"Zig\", fast: true }, { lang: \"JS\", fast: true }])'",
          lines: [
            '{',
            '  user: <span class="t-green">"John"</span>,',
            '  tags: [<span class="t-green">"zig"</span>, <span class="t-green">"js"</span>],',
            '  ok: <span class="t-yellow">true</span>,',
            '}',
            '┌───┬──────┬──────┐',
            '│   │ <span class="t-bold">lang</span> │ <span class="t-bold">fast</span> │',
            '├───┼──────┼──────┤',
            '│ <span class="t-yellow">0</span> │ Zig  │ <span class="t-yellow">true</span> │',
            '│ <span class="t-yellow">1</span> │ JS   │ <span class="t-yellow">true</span> │',
            '└───┴──────┴──────┘',
          ],
        },
        {
          id: "ts",
          label: "TypeScript",
          cmd: "z-run app.ts",
          code: [
            '<span class="t-cyan">interface</span> User { name: <span class="t-yellow">string</span>; role: <span class="t-green">"admin"</span> | <span class="t-green">"dev"</span> }',
            '<span class="t-cyan">enum</span> Status { Ready = <span class="t-yellow">1</span>, Running }',
            '<span class="t-cyan">const</span> u: User = { name: <span class="t-green">"John"</span>, role: <span class="t-green">"admin"</span> };',
            'console.log(u.name, Status[Status.Running]);',
          ],
          lines: [
            'John Running',
            '<span class="t-dim"># Runs .ts/.mts/.cts directly with no tsc or node_modules</span>',
            '<span class="t-dim"># Verified with Zod, Valibot, Radash, Neverthrow & Superstruct</span>',
          ],
        },
        {
          id: "crypto",
          label: "Crypto & UUID",
          cmd: "z-run -e 'console.log({ id: Crypto.uuid.v7(), sha: Crypto.hash.sha256(\"z-run\").slice(0, 16) })'",
          lines: [
            '{',
            '  id: <span class="t-green">"0195f1b4-3c8a-7d2e-9f01-a4c6e8b02d1f"</span>,',
            '  sha: <span class="t-green">"3bcac954788baadd"</span>,',
            '}',
            '<span class="t-dim"># Includes UUID v4/v7, SHA-256/512, BLAKE3, HMAC, AEAD, TOTP & JWS</span>',
          ],
        },
        {
          id: "compile",
          label: "z-run compile",
          cmd: "z-run compile app.ts -o ./my-cli && ./my-cli --hello",
          lines: [
            '<span class="t-green">✓</span> Packaged ./my-cli (self-extracting standalone binary)',
            'Hello from a native binary with zero installs',
            '<span class="t-dim"># Ship a single executable with your JS or TS script embedded</span>',
          ],
        },
        {
          id: "data",
          label: "YAML / TOML",
          cmd: "z-run -e 'console.log(TOML.parse(\"port = 8080\\nname = \\\"api\\\"\"))'",
          lines: [
            '{',
            '  port: <span class="t-yellow">8080</span>,',
            '  name: <span class="t-green">"api"</span>,',
            '}',
            '<span class="t-dim"># Native Zig YAML.parse/stringify and TOML.parse/stringify</span>',
          ],
        },
      ],
      features: [
        {
          badge: "ECMAScript 2025",
          title: "100% Test262, no shortcuts",
          desc: "Bytecode VM + tree-walker passing 45,639 / 45,639 executed tests: ES Modules, Top-Level await, import attributes, Temporal (4,611/4,611), RegExp /v, Proxy, Stage 3 Decorators, TCO, and Atomics.",
        },
        {
          badge: "Built-in z-ts",
          title: "Direct TypeScript, zero build",
          desc: "Run .ts, .mts, and .cts files directly with type-stripping plus enum, namespace, and parameter properties. Supports strict --ts-strip-only mode (99.54% official conformance).",
        },
        {
          badge: "Zig batteries",
          title: "Crypto, Formats, Voca & Args",
          desc: "Native globals without installing packages: Crypto (UUID v4/v7, SHA, BLAKE3, HMAC, AEAD, TOTP, JWS), YAML, TOML, KDL, Markdown, XML, Voca, and ParseArgs.",
        },
        {
          badge: "Single executable",
          title: "Compile scripts into binaries",
          desc: "Run `z-run compile app.ts -o app` to produce a standalone native executable ready to copy to any server without installing a runtime.",
        },
        {
          badge: "True modularity",
          title: "Strip what you don't need",
          desc: "Compile-time flags `-Dts=false`, `-Dcrypto=false`, `-Dyaml=false`, `-Dtoml=false`, `-Dvoca=false`, `-Dargs=false` drop unused code straight from the linker.",
        },
        {
          badge: "Terminal DX",
          title: "Expressive colored console",
          desc: "Automatic ANSI palette on TTY (respects NO_COLOR/FORCE_COLOR), multi-line objects, Unicode console.table, Map/Set/TypedArray, printf (%s/%d/%o/%j), time, count, and group.",
        },
      ],
      installPage: {
        eyebrow: "INSTALLATION",
        title: "Install z-run on your machine",
        sub: "Prebuilt native binaries cross-compiled with Zig 0.17 for Linux (static musl & GNU .so), macOS, FreeBSD, and Windows.",
        s1Title: "1. Quick installer (recommended)",
        s1Desc: "Automatically detects your OS and architecture, downloads the official tarball from GitHub Releases, verifies SHA256, and adds `~/.z-run/bin` to your PATH.",
        s1Ver: "Install a specific version:",
        s2Title: "2. Verify your installation",
        s3Title: "3. Build from source (Zig 0.17.0)",
        s3Desc: "If you prefer building locally or customizing which modules are compiled in:",
        s3JsOnly: "Build without TypeScript (JavaScript-only binary):",
        s4Title: "Uninstall",
      },
      docsPage: {
        eyebrow: "DOCUMENTATION",
        title: "Quick start & reference",
        sub: "Everything you need to write JavaScript or TypeScript scripts with z-run.",
        cliTitle: "Command-line options",
        colFlag: "Command / Flag",
        colDesc: "Description",
        apisTitle: "Built-in APIs",
        cliFlags: [
          { flag: "z-run <script.js|ts> [args...]", desc: "Run a script file (auto-detects ES Module, Classic Script, and TypeScript)." },
          { flag: "-e, --eval <code>", desc: "Evaluate a code string directly." },
          { flag: "-p, --print", desc: "With -e, print the resulting value with colored formatting." },
          { flag: "--ts", desc: "Force TypeScript mode for -e, --preload, REPL, or extensionless scripts." },
          { flag: "--ts-strip-only", desc: "Strict Node-compatible mode: rejects enum, namespace, and parameter properties." },
          { flag: "--module / --script", desc: "Force ES Module or Classic Script goal symbol." },
          { flag: "--preload <file>", desc: "Evaluate a preload script before the main target." },
          { flag: "--engine=bytecode|ast|tree", desc: "Select execution engine (bytecode by default)." },
          { flag: "--disasm", desc: "Print bytecode disassembly before execution." },
          { flag: "z-run compile <file> -o <out>", desc: "Package a .js or .ts script into a standalone native executable." },
          { flag: "-v, --version / -h, --help", desc: "Print the installed version or CLI help." },
        ],
        apis: [
          {
            title: "Global os (files, arguments & exit)",
            code: `const raw = os.readFile("config.toml");
os.writeFile("out.txt", "done\\n");
console.log(os.args); // arguments after the script path
os.exit(0);`,
          },
          {
            title: "Crypto & UUID (native Zig)",
            code: `Crypto.uuid.v4();                  // random UUID
Crypto.uuid.v7();                  // time-ordered UUID
Crypto.hash.sha256("hello");       // SHA-256 hex (also sha512, blake3)
Crypto.hmac.sha256("key", "msg");
Crypto.totp.generate("JBSWY3DPEHPK3PXP");
Crypto.jws.sign({ sub: "1" }, "secret");`,
          },
          {
            title: "YAML, TOML, Voca & ParseArgs",
            code: `const cfg = TOML.parse(os.readFile("app.toml"));
const yml = YAML.stringify({ env: "prod", replicas: 3 });
const slug = Voca.slugify("Hello World from z-run!");
const cli = ParseArgs.simple(os.args, { port: { type: "number", default: 8080 } });`,
          },
          {
            title: "Expressive console (automatic TTY colors)",
            code: `console.log({ user: "John", active: true, score: 99 });
console.table([{ id: 1, name: "Ana" }, { id: 2, name: "Luis" }]);
console.time("load");
console.count("req");
console.timeEnd("load");
console.group("details"); console.log("nested"); console.groupEnd();`,
          },
          {
            title: "TypeScript scope (z-ts)",
            code: `// Supported: types, interfaces, generics, as/satisfies, type imports,
// enum (numeric, string & reverse mapping), namespace, and parameter properties.
// Direct execution:
//   z-run app.ts
// Strict Node-compatible mode (erasable syntax only):
//   z-run --ts-strip-only app.ts`,
          },
        ],
      },
      compilePage: {
        eyebrow: "STANDALONE EXECUTABLES",
        title: "Compile your script to a binary",
        sub: "Bundle a .js or .ts file together with the engine into a single native executable with zero external dependencies.",
        m1Title: "Mode 1: z-run compile (instant)",
        m1Desc: "Produces a self-extracting binary by appending your script (pre-stripped if TypeScript) to the z-run executable. Does not require Zig installed.",
        m2Title: "Mode 2: Build-time embed (Zig)",
        m2Desc: "Uses `@embedFile` to build a minimal binary optimized for any target architecture supported by Zig.",
        flagsTitle: "Modular compile-time feature flags",
        flagsDesc: "Each flag removes both the JS-visible API and its underlying Zig dependency from the build graph:",
        flags: [
          { opt: "-Dts=false", effect: "Removes z-ts (JavaScript-only binary)." },
          { opt: "-Dregex=false", effect: "Replaces z-regex with a ~2 KB stub, saving ~1.6 MB." },
          { opt: "-Dtemporal=false", effect: "Replaces TC39 Temporal with a ~2 KB stub, saving ~1.8 MB." },
          { opt: "-Dcrypto=false", effect: "Removes Crypto global and z-crypto/z-uuid deps." },
          { opt: "-Dcrypto-<submod>=false", effect: "Fine-grained sub-flags: uuid, random, hash, hmac, aead, password, base32, totp, jws." },
          { opt: "-Dyaml=false", effect: "Removes YAML global." },
          { opt: "-Dtoml=false", effect: "Removes TOML global." },
          { opt: "-Dvoca=false", effect: "Removes Voca global." },
          { opt: "-Dargs=false", effect: "Removes ParseArgs global and os.argsParser." },
          { opt: "qr = true (zrun.toml)", effect: "Optional SDK plugin: enables Qr (SVG/ASCII/PNG) via libzqr." },
          { opt: "fetch = true (zrun.toml)", effect: "Optional SDK plugin: enables fetch() & Headers (HTTP/TLS 1.3) via libzfetch." },
          { opt: "dom = true (zrun.toml)", effect: "Optional SDK plugin: enables DOM (WHATWG HTML5 + CSSOM + sandbox) via libzdom." },
        ],
      },
      releasesPage: {
        eyebrowPrefix: "OFFICIAL BINARIES",
        title: "Direct download by architecture",
        sub: "All CLI binaries and precompiled SDK bundles (libzrun.a + zrun_sdk.zig + zrun.h) are cross-compiled locally with Zig 0.17 in ReleaseFast mode and published with verifiable SHA256 checksums.",
        allFilter: "All",
        colTarget: "Zig Target",
        colOs: "OS",
        colArch: "Architecture",
        colNotes: "Notes",
        colDownload: "Download (CLI / SDK)",
        verifyTitle: "Manual integrity verification",
        targetNotes: {
          "x86_64-linux-musl": "Intel & AMD desktops / servers · 2.6 MB (static)",
          "aarch64-linux-musl": "AWS Graviton, Raspberry Pi 4/5, ARM64 · 2.4 MB (static)",
          "riscv64-linux-musl": "RISC-V 64 boards & servers · 2.6 MB (static)",
          "aarch64-macos": "Apple Silicon M1 / M2 / M3 / M4 · 2.4 MB",
          "x86_64-macos": "Intel Mac 64-bit · 2.5 MB",
          "x86_64-freebsd": "64-bit FreeBSD servers · 3.0 MB",
          "aarch64-freebsd": "ARM64 FreeBSD · 2.9 MB",
          "x86_64-windows-gnu": "Windows 10/11 64-bit (z-run.exe) · 3.3 MB",
          "aarch64-windows-gnu": "Windows ARM64 (z-run.exe) · 3.2 MB",
        },
      },
    },
  },

  targets: [
    { target: "x86_64-linux-musl", os: "Linux", arch: "x86_64 (64-bit)" },
    { target: "aarch64-linux-musl", os: "Linux", arch: "ARM64" },
    { target: "riscv64-linux-musl", os: "Linux", arch: "RISC-V 64" },
    { target: "aarch64-macos", os: "macOS", arch: "Apple Silicon" },
    { target: "x86_64-macos", os: "macOS", arch: "x86_64" },
    { target: "x86_64-freebsd", os: "FreeBSD", arch: "x86_64" },
    { target: "aarch64-freebsd", os: "FreeBSD", arch: "ARM64" },
    { target: "x86_64-windows-gnu", os: "Windows", arch: "x86_64 (.exe)" },
    { target: "aarch64-windows-gnu", os: "Windows", arch: "ARM64 (.exe)" },
  ],
};
