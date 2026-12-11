window.ZRUN_DOCS = window.ZRUN_DOCS || {};

window.ZRUN_DOCS.es = {
  ui: {
    searchPlaceholder: "Buscar apartado, API o flag...",
    noResults: "Sin resultados para esa búsqueda.",
    menuLabel: "Apartados de documentación",
    prev: "Anterior",
    next: "Siguiente",
    flagLabel: "Feature flag:",
    copy: "Copiar",
    copied: "Copiado ✓",
  },
  groups: [
    { id: "start", label: "Primeros pasos" },
    { id: "runtime", label: "Runtime y E/S" },
    { id: "stdlib", label: "Librerías Nativas" },
    { id: "engine", label: "Motor y Avanzado" },
  ],
  sections: [
    // 1. INTRO
    {
      id: "intro",
      group: "start",
      title: "Introducción y Arquitectura",
      short: "Introducción",
      badge: "v0.1.33",
      keywords: "arquitectura quickjs zig z-interpreter test262 bytecode",
      summary: "Cómo está diseñado z-run, la separación entre motor y runtime, y las garantías de conformidad ECMAScript.",
      blocks: [
        {
          type: "prose",
          text: "z-run es un runtime de scripts JavaScript y TypeScript escrito desde cero en Zig 0.17. Sigue deliberadamente la separación arquitectónica de QuickJS: el motor (`z-interpreter`) no sabe nada de archivos ni procesos, mientras que `z-run` inyecta las capacidades del sistema operativo (`os`, cargador de módulos relativos, CLI, REPL y compilación a binarios standalone).",
        },
        {
          type: "cards",
          items: [
            { title: "Test262 100.00%", desc: "45,639 / 45,639 tests ejecutados en verde (0 FAIL, 0 CRASH, 0 TIMEOUT) en las 92 áreas del estándar." },
            { title: "Bytecode VM + Tree-Walker", desc: "Compila scripts a bytecode de registros con fallback transparente al tree-walker cuando se usan construcciones avanzadas." },
            { title: "Zero-dependency static binary", desc: "En Linux musl produce un ELF 100% estático sin dependencia de glibc. Funciona en cualquier distro o contenedor mínimo." },
            { title: "Modularidad por linker", desc: "Cada librería nativa (TypeScript, Crypto, YAML, TOML, Voca, ParseArgs) puede eliminarse en tiempo de compilación con flags `-D`." },
          ],
        },
        {
          type: "heading",
          text: "Ecosistema modular z-*",
        },
        {
          type: "table",
          headers: ["Paquete", "Versión fijada", "Responsabilidad"],
          rows: [
            ["z-interpreter", "v0.4.48", "Motor ECMAScript 2025, Bytecode VM, GC, Temporal, RegExp, console y globales nativos"],
            ["z-regex", "v1.0.0", "Motor RegExp Unicode /u y /v (set notation, lookbehind variable, DFA + JIT)"],
            ["z-temporal", "v0.2.9", "Implementación completa de TC39 Temporal (4,611 / 4,611 Test262)"],
            ["z-ts", "v0.5.0", "Type-stripping y transformaciones TypeScript (99.54% conformidad oficial)"],
            ["z-crypto + z-uuid", "v0.1.0 / v1.0.0", "UUID v4/v7, CSPRNG, SHA/BLAKE3, HMAC, XChaCha20-Poly1305, Argon2id, Base32, TOTP, JWS"],
            ["z-yaml / z-toml / z-json", "v0.3.3 / v0.2.3", "Parsers y serializadores nativos en Zig"],
            ["z-args / z-voca", "v0.2.0 / v0.2.3", "Parseo CLI en 4 tiers y 68 utilidades de strings compatibles con voca.js"],
          ],
        },
      ],
    },

    // 2. CLI & REPL
    {
      id: "cli",
      group: "start",
      title: "CLI, REPL y Modos de Ejecución",
      short: "CLI y REPL",
      badge: "CLI",
      keywords: "eval print repl engine bytecode disasm preload script module exit",
      summary: "Todas las opciones de línea de comandos, evaluación rápida con -e/-p, modo interactivo REPL y códigos de salida.",
      blocks: [
        {
          type: "table",
          headers: ["Comando / Flag", "Descripción"],
          rows: [
            ["z-run <archivo> [args...]", "Ejecuta un script .js, .mjs, .ts, .mts o .cts. Autodetecta ES Module vs Script y TypeScript."],
            ["-e, --eval <código>", "Evalúa una cadena de código directamente. Igual que Node, no imprime el resultado salvo con -p."],
            ["-p, --print", "Usado junto a -e: imprime el valor resultante usando el formateador con color."],
            ["--ts", "Activa soporte TypeScript para -e, --preload, REPL o archivos sin extensión .ts."],
            ["--ts-strip-only", "Modo estricto compatible con Node: rechaza enum, namespace y parameter properties."],
            ["--module / --script", "Fuerza el goal symbol como ES Module estricto o Classic Script."],
            ["--preload <archivo>", "Evalúa un archivo previo antes del script principal (puede repetirse)."],
            ["--engine=bytecode|ast|tree", "Selecciona el motor de ejecución (bytecode por defecto)."],
            ["--disasm", "Imprime el desensamblado de bytecode y avisos de fallback antes de ejecutar."],
            ["--", "Termina el parseo de flags de z-run; todo lo que sigue pasa a os.args."],
            ["z-run compile <in> -o <out>", "Empaqueta un script .js o .ts en un ejecutable standalone."],
            ["z-run update [--version <tag>] [-f]", "Actualiza z-run a la última versión (o a un tag específico)."],
            ["z-run uninstall [-y] [--keep-path]", "Desinstala ~/.z-run y limpia el bloque PATH de tus archivos rc."],
            ["-v, --version / -h, --help", "Muestra la versión instalada o el mensaje de ayuda."],
          ],
        },
        {
          type: "heading",
          text: "Evaluación rápida y REPL interactivo",
        },
        {
          type: "code",
          lang: "bash",
          code: `# Evaluar sin imprimir (requiere console.log)
z-run -e "console.log('Hola mundo')"

# Evaluar e imprimir el resultado formateado y con color
z-run -e "[1, 2, 3].map(x => x * 10)" -p

# Evaluar TypeScript al vuelo
z-run --ts -e "const n: number = 21; n * 2" -p

# Pasar flags al script sin que z-run los intercepte (usando --)
z-run my_cli.js -- -v --port 3000

# Iniciar REPL (las variables persisten entre líneas; Ctrl+D sale)
z-run`,
        },
        {
          type: "callout",
          kind: "note",
          title: "Códigos de salida y orden de buffers",
          text: "z-run vacía stdout antes de reportar cualquier error en stderr, de modo que los logs previos a una excepción siempre aparecen en orden. Sale con código 0 en éxito y 1 ante errores de uso, sintaxis o excepciones no capturadas (`Uncaught TypeError: ...`).",
        },
      ],
    },

    // 3. ES MODULES
    {
      id: "modules",
      group: "start",
      title: "ES Modules e Importación",
      short: "ES Modules",
      badge: "ESM",
      keywords: "import export dynamic top-level await with json text bytes defer source",
      summary: "Resolución relativa de módulos ES, Top-Level await, dynamic import() y atributos de importación ES2025.",
      blocks: [
        {
          type: "prose",
          text: "z-run implementa el grafo completo de ES Modules sobre `std.Io`, incluyendo módulos cíclicos asíncronos, Top-Level `await`, `import()` dinámico, atributos `with` para datos estáticos y las propuestas modernas `import defer` e `import source`.",
        },
        {
          type: "code",
          lang: "js",
          code: `// Importación relativa estándar
import { add } from "./utils/math.js";

// Import attributes (ES2025): JSON, texto plano y bytes (Uint8Array)
import pkg from "./package.json" with { type: "json" };
import template from "./email.txt" with { type: "text" };
import sig from "./key.bin" with { type: "bytes" };

// Importación dinámica
const mod = await import("./plugin.js");

// Top-Level await
const value = await Promise.resolve(add(20, 22));
console.log(pkg.name, value, sig.byteLength);`,
        },
        {
          type: "callout",
          kind: "warning",
          title: "Resolución relativa (sin node_modules)",
          text: "Los especificadores deben ser relativos (`./...`, `../...`) o rutas absolutas. z-run no resuelve paquetes bare desde `node_modules` (como `import 'lodash'`).",
        },
      ],
    },

    // 4. TYPESCRIPT
    {
      id: "typescript",
      group: "start",
      title: "Soporte TypeScript (z-ts)",
      short: "TypeScript (z-ts)",
      badge: "-Dts=true",
      keywords: "ts mts cts strip-only enum namespace interface type zod valibot radash",
      summary: "Ejecución directa de archivos .ts, .mts y .cts con type-stripping 1:1 y transformaciones nativas sin paso de build.",
      blocks: [
        {
          type: "prose",
          text: "Al igual que Bun, Deno y Node, z-run ejecuta TypeScript directamente sin correr un type-checker estático en tiempo de ejecución (usa `tsc --noEmit` en tu editor o CI para validación de tipos). El motor `z-ts` alcanza 99.54% en la suite oficial de conformidad TypeScript (`--ts-strip-only`) y 98.81% en modo completo.",
        },
        {
          type: "heading",
          text: "Qué soporta",
        },
        {
          type: "table",
          headers: ["Categoría", "Características soportadas"],
          rows: [
            ["Sintaxis borrable (1:1)", "Anotaciones de tipo en variables, destructuring, parámetros (`?`, `...rest`, `this: Ctx`), `catch (e: unknown)`, `interface`, `type`, `declare`, generics `<T extends U = V>`, `as`, `as const`, `satisfies`, `<Type>expr`, non-null `!`, `abstract`, `implements`, `override`, `accessor`, overloads."],
            ["Transformaciones (por defecto)", "`enum` (numéricos con expresiones constantes `1 << 2`, auto-incremento, reverse mapping, string enums, `export enum`, `const enum`), parameter properties en constructores (`constructor(public x: number)` respetando `super()`), `namespace` (simple, `export`, `A.B` y declaration merging) y elisión automática de imports usados solo como tipo."],
            ["Resolución de módulos TS", "Imports sin extensión (`'./lib'` → `.ts`/`.mts`/`.js`/`.mjs`), índices de directorio (`'./pkg'` → `/index.ts`), y fallback ESM (`'./lib.js'` → `'./lib.ts'`)."],
            ["Librerías reales verificadas", "Probado directo desde código fuente `.ts` sin transpilación previa con Zod v4, Valibot, Radash, Neverthrow y Superstruct."],
          ],
        },
        {
          type: "code",
          lang: "ts",
          code: `interface Config {
  host: string;
  port: number;
}

enum Perm {
  Read = 1 << 0,
  Write = 1 << 1,
  RW = Read | Write,
}

class Server {
  constructor(public readonly cfg: Config, private retries = 3) {}
  label(): string {
    return \`\${this.cfg.host}:\${this.cfg.port} (perm=\${Perm[Perm.RW]})\`;
  }
}

console.log(new Server({ host: "127.0.0.1", port: 8080 }).label());`,
        },
        {
          type: "heading",
          text: "Modo estricto (--ts-strip-only) y límites",
        },
        {
          type: "code",
          lang: "bash",
          code: `# Ejecución normal (permite enum, namespace y parameter properties)
z-run app.ts

# Modo estricto compatible con Node (rechaza sintaxis no borrable con línea/columna)
z-run --ts-strip-only app.ts`,
        },
        {
          type: "callout",
          kind: "warning",
          title: "Lo que NO soporta deliberadamente",
          text: "No hace type-checking estático; ignora `tsconfig.json` (`paths`, `baseUrl`); no resuelve `node_modules`; no soporta `experimentalDecorators` legacy (sí soporta Decorators estándar ES2025 Stage 3); no soporta CommonJS TS (`import x = require(...)` / `export =`); y `const enum` se emite como enum local sin inlining entre archivos.",
        },
      ],
    },

    // 5. OS GLOBAL
    {
      id: "os",
      group: "runtime",
      title: "Global os (Archivos, Args y Proceso)",
      short: "Global os",
      badge: "Core",
      keywords: "readFile writeFile args exit fs archivos enoent",
      summary: "E/S de archivos síncrona estilo QuickJS, argumentos del script y terminación del proceso.",
      blocks: [
        {
          type: "table",
          headers: ["Miembro", "Firma / Tipo", "Descripción"],
          rows: [
            ["os.readFile", "(path: string) => string", "Lee un archivo completo como UTF-8 (límite 256 MiB). Lanza Error capturable con código Zig (ej. FileNotFound) si falla."],
            ["os.writeFile", "(path: string, contents: string) => void", "Crea o trunca un archivo y escribe el contenido de forma síncrona."],
            ["os.args", "string[]", "Arreglo de argumentos pasados después de la ruta del script."],
            ["os.exit", "(code?: number) => never", "Termina el proceso con el código indicado (0–255; por defecto 0)."],
            ["os.crypto", "typeof Crypto", "Alias de compatibilidad directa: `os.crypto === Crypto`."],
            ["os.argsParser", "{ simple }", "Shim de compatibilidad que delega a `ParseArgs.simple`."],
          ],
        },
        {
          type: "code",
          lang: "js",
          code: `// count-words.js
const inputPath = os.args[0];
if (!inputPath) {
  console.error("Uso: z-run count-words.js <archivo>");
  os.exit(1);
}

try {
  const text = os.readFile(inputPath);
  const words = text.trim().split(/\\s+/).filter(Boolean);
  os.writeFile("out.txt", \`\${words.length} palabras\\n\`);
  console.log("Palabras:", words.length);
} catch (err) {
  console.error("Error leyendo archivo:", err.message);
  os.exit(1);
}`,
        },
      ],
    },

    // 6. CONSOLE
    {
      id: "console",
      group: "runtime",
      title: "Console Expresivo y Colores ANSI",
      short: "Console y Colores",
      badge: "18 métodos",
      keywords: "log warn error dir table assert time timeEnd timeLog count group clear trace ansi no_color force_color",
      summary: "Renderizado estilo Bun con colores automáticos en TTY, tablas Unicode, protección contra ciclos, printf y cronómetros.",
      blocks: [
        {
          type: "prose",
          text: "En terminal interactiva (TTY), `console` activa automáticamente la paleta ANSI estilo Bun: amarillo para números/booleans/BigInt, verde para strings citados y Symbols, gris dim para `undefined`, negrita para `null`, cyan para funciones, magenta para `Date`/`Temporal` y rojo para `RegExp`/`Error`. En pipes o redirecciones emite texto plano automáticamente. Respeta las variables de entorno estándar `NO_COLOR` y `FORCE_COLOR`.",
        },
        {
          type: "table",
          headers: ["Método", "Destino", "Comportamiento"],
          rows: [
            ["log / info / debug", "stdout", "Formateo expresivo + especificadores `%s`, `%d`, `%i`, `%f`, `%o`, `%O`, `%j`, `%%`."],
            ["warn / error", "stderr", "Mismo formateo expresivo dirigido a stderr con detección TTY independiente."],
            ["dir(obj, opts?)", "stdout", "Inspección configurable con `{ depth: number | null, colors: boolean }`."],
            ["table(data, cols?)", "stdout", "Tabla con bordes Unicode (`┌─┬─┐`), alineación respetando ANSI y filtro opcional de columnas."],
            ["assert(cond, ...args)", "stderr", "Si `cond` es falsy, imprime `Assertion failed: ...` en stderr."],
            ["time / timeLog / timeEnd", "stdout", "Cronómetros monotónicos de alta resolución (`µs`, `ms`, `s`) por etiqueta."],
            ["count / countReset", "stdout", "Contadores persistentes por etiqueta (`default: 1`, `req: 2`)."],
            ["group / groupCollapsed / groupEnd", "stdout", "Acumula sangría de 2 espacios por nivel en todas las salidas posteriores."],
            ["clear()", "stdout", "Limpia la terminal (`\\x1b[2J\\x1b[H`) solo cuando stdout es TTY."],
            ["trace(...args)", "stderr", "Imprime prefijo `Trace:` seguido de los argumentos formateados."],
          ],
        },
        {
          type: "code",
          lang: "js",
          code: `// Objetos multi-línea, tipos ricos y referencias circulares seguras
const a = { ok: true, count: 42n };
a.self = a;
console.log(a);
console.log(new Map([["k", 1]]), new Set(["a", "b"]), new Uint8Array([1, 2, 255]));

// Tabla Unicode compacta + filtro de columnas
console.table([
  { lang: "Zig", speed: 100, mem: "manual" },
  { lang: "JS",  speed: 85,  mem: "gc" },
], ["lang", "speed"]);

// Cronómetros, contadores y grupos
console.time("job");
console.group("step 1");
console.count("item");
console.log("user=%s age=%d json=%j", "John", 30, { role: "dev" });
console.groupEnd();
console.timeEnd("job");`,
        },
      ],
    },

    // 7. COMPILE
    {
      id: "compile",
      group: "runtime",
      title: "Binarios Standalone y Feature Flags",
      short: "Compilar Binarios",
      badge: "Standalone",
      keywords: "compile standalone embedFile -Dscript -Dts -Dcrypto -Dyaml -Dtoml musl",
      summary: "Dos formas de empaquetar un script en un ejecutable único sin dependencias y cómo recortar módulos con flags -D.",
      blocks: [
        {
          type: "heading",
          text: "Modo 1: z-run compile (sin instalar Zig)",
        },
        {
          type: "prose",
          text: "Anexa tu script `.js` o `.ts` (ya transformado a JS limpio si era TypeScript) al propio binario de `z-run`. Ideal para distribuir herramientas CLI desde cualquier máquina donde ya tengas `z-run`.",
        },
        {
          type: "code",
          lang: "bash",
          code: `z-run compile app.ts -o ./my-cli        # falla si ya existe
z-run compile app.ts -o ./my-cli -f     # sobrescribe con -f / --force
./my-cli --port 8080                    # todos los args pasan directo a os.args (sin --)`,
        },
        {
          type: "heading",
          text: "Modo 2: Build-time con Zig (-Dscript + cross-compile)",
        },
        {
          type: "code",
          lang: "bash",
          code: `# Embebe el script con @embedFile y cross-compila a Linux musl estático
zig build install -Dscript=app.js -Dname=my-app \\
  -Dtarget=x86_64-linux-musl -Doptimize=ReleaseFast`,
        },
        {
          type: "heading",
          text: "Recorte modular en tiempo de compilación",
        },
        {
          type: "table",
          headers: ["Flag de compilación", "Default", "Qué elimina del binario"],
          rows: [
            ["-Dts=false", "true", "Elimina z-ts (soporte TypeScript). Binario solo JavaScript."],
            ["-Dcrypto=false", "true", "Elimina todo Crypto y os.crypto (z-crypto + z-uuid)."],
            ["-Dcrypto-<submod>=false", "true", "Granular: uuid, random, hash, hmac, aead, password, base32, totp, jws."],
            ["-Dyaml=false", "true", "Elimina el global YAML y z-yaml."],
            ["-Dtoml=false", "true", "Elimina el global TOML y z-toml."],
            ["-Dvoca=false", "true", "Elimina el global Voca y z-voca."],
            ["-Dargs=false", "true", "Elimina ParseArgs y os.argsParser."],
          ],
        },
        {
          type: "callout",
          kind: "note",
          title: "Alcance de archivo único",
          text: "Los binarios standalone ejecutan un único archivo como Script (siempre en modo estricto). Los `import`/`export` entre múltiples archivos no se resuelven dentro de un binario empaquetado.",
        },
      ],
    },

    // 8. CRYPTO
    {
      id: "crypto",
      group: "stdlib",
      title: "Global Crypto (9 Sub-módulos)",
      short: "Crypto",
      badge: "-Dcrypto=true",
      keywords: "uuid v4 v7 random bytes sha256 sha512 blake3 hmac aead xchacha20 argon2 password base32 totp hotp jws",
      summary: "Criptografía moderna nativa en Zig: UUID, CSPRNG, hashing, HMAC, cifrado autenticado AEAD, Argon2id, Base32, TOTP y JWS.",
      blocks: [
        {
          type: "prose",
          text: "`Crypto` es un global nativo de `z-interpreter` (con alias `os.crypto === Crypto`). Las salidas binarias devuelven instancias reales de `Uint8Array`, por lo que puedes llamar `.toHex()`, `.toBase64()` o `Crypto.base32.encode(...)` directamente.",
        },
        {
          type: "table",
          headers: ["Sub-módulo", "Métodos (firmas exactas)", "Algoritmo / Estándar"],
          rows: [
            ["Crypto.uuid", "v4(), v7()", "RFC 9562 (v4 aleatorio, v7 ordenable por tiempo)"],
            ["Crypto.random", "bytes(n), int(min, max), string(len[, alphabet])", "CSPRNG del sistema operativo"],
            ["Crypto.hash", "sha256(data), sha512(data), blake3(data)", "Retorna Uint8Array (32 / 64 / 32 bytes)"],
            ["Crypto.hmac", "sha256(key, data), sha512(key, data)", "HMAC autenticado (retorna Uint8Array)"],
            ["Crypto.aead", "encrypt(key, plaintext[, aad]), decrypt(key, blob[, aad])", "XChaCha20-Poly1305 (clave 32 bytes, lanza error si hay manipulación)"],
            ["Crypto.password", "hash(password), verify(phcHash, password)", "Argon2id en formato PHC autodescriptivo"],
            ["Crypto.base32", "encode(data), decode(encoded)", "RFC 4648 Base32"],
            ["Crypto.totp", "hotp(secret, counter, digits), totp(secret, unixTime, step, digits), totpNow(secret, step, digits), verifyTotp(secret, code, unixTime, step, digits, window)", "RFC 4226 / RFC 6238 (1–9 dígitos)"],
            ["Crypto.jws", "sign(headerJson, payloadJson, key), verify(token, key)", "Compact JWS con HS256 (integridad de firma)"],
          ],
        },
        {
          type: "code",
          lang: "js",
          code: `// UUID y aleatoriedad
const id = Crypto.uuid.v7();
const token = Crypto.random.string(16);

// Hashing y representación hex/base32
const digestHex = Crypto.hash.sha256("hello").toHex();
const b3 = Crypto.base32.encode(Crypto.hash.blake3("hello"));

// Cifrado autenticado XChaCha20-Poly1305 (AEAD)
const key = Crypto.random.bytes(32);
const blob = Crypto.aead.encrypt(key, "secret message", "optional-aad");
const plainBytes = Crypto.aead.decrypt(key, blob, "optional-aad");

// Contraseñas con Argon2id
const phc = Crypto.password.hash("correct horse battery staple");
const ok = Crypto.password.verify(phc, "correct horse battery staple"); // true

// TOTP (2FA) y JWS (HS256)
const code = Crypto.totp.totpNow("my-shared-secret", 30, 6);
const valid = Crypto.totp.verifyTotp(
  "my-shared-secret", code, Math.floor(Date.now() / 1000), 30, 6, 1
);

const header = JSON.stringify({ alg: "HS256", typ: "JWT" });
const payload = JSON.stringify({ sub: "john", admin: true });
const jws = Crypto.jws.sign(header, payload, "signing-key");
const verified = Crypto.jws.verify(jws, "signing-key");
console.log(JSON.parse(verified.payload).sub); // "john"`,
        },
      ],
    },

    // 9. FORMATS
    {
      id: "formats",
      group: "stdlib",
      title: "YAML, TOML y JSON",
      short: "YAML / TOML / JSON",
      badge: "-Dyaml / -Dtoml",
      keywords: "yaml parse parseAll stringify toml json rawJSON isRawJSON config",
      summary: "Lectura y serialización nativa de archivos de configuración YAML, TOML y JSON (incluyendo JSON.rawJSON ES2025).",
      blocks: [
        {
          type: "table",
          headers: ["Global", "Métodos", "Notas"],
          rows: [
            ["YAML", "YAML.parse(str), YAML.parseAll(str), YAML.stringify(val)", "Soporta documentos múltiples con parseAll (`---`)."],
            ["TOML", "TOML.parse(str), TOML.stringify(obj)", "Tablas, arrays de tablas, strings multilínea y tipos nativos."],
            ["JSON", "JSON.parse, JSON.stringify, JSON.rawJSON, JSON.isRawJSON", "Incluye propuesta ES2025 JSON.rawJSON para precisión exacta."],
          ],
        },
        {
          type: "code",
          lang: "js",
          code: `// Leer, modificar y guardar YAML
const cfg = YAML.parse(os.readFile("config.yaml"));
cfg.features.push("crypto");
os.writeFile("config.yaml", YAML.stringify(cfg));

// TOML ida y vuelta
const tomlStr = TOML.stringify({
  name: "z-run",
  server: { host: "0.0.0.0", port: 8080 },
});
const parsed = TOML.parse(tomlStr);
console.log(parsed.server.port); // 8080`,
        },
      ],
    },

    // 10. PARSEARGS
    {
      id: "parseargs",
      group: "stdlib",
      title: "ParseArgs (CLI en 4 Tiers)",
      short: "ParseArgs",
      badge: "-Dargs=true",
      keywords: "parseargs cli flags subcommands schema builder getopt z-args simple parse run resolve usage choices requires conflicts",
      summary: "Parseo nativo de argumentos CLI basado en z-args: desde tokenizer POSIX hasta árboles de subcomandos tipados con errores estructurados.",
      blocks: [
        {
          type: "prose",
          text: "`ParseArgs` es una clase/namespace nativa en `z-interpreter` impulsada por `z-args`. Recibe siempre un arreglo explícito de strings (en `z-run` pasas `os.args` directamente) y ofrece 4 niveles progresivos de abstracción.",
        },
        {
          type: "table",
          headers: ["Tier", "Punto de entrada", "Cuándo usarlo"],
          rows: [
            ["Tier 1 — Simple", "ParseArgs.simple(argv, specs)", "Tokenizer POSIX/GNU `getopt_long`; emite tokens y nunca lanza error de sintaxis CLI."],
            ["Tier 2 — Builder", "new ParseArgs(banner?).flag(...).option(...).parse(argv)", "Builder fluido con `.requires()`, `.conflicts()`, `.stopAtPositional()` y `.usage()`."],
            ["Tier 3 — Schema", "ParseArgs.parse(argv, schema) / ParseArgs.usage(schema)", "Esquema declarativo tipado (`boolean`, `string`, `int`, `number`, `enum` con `choices`, `--no-*`, `multiple`, `rest`)."],
            ["Tier 4 — Commands", "ParseArgs.run(argv, tree) / resolve / commandUsage", "Árboles de subcomandos anidados (estilo `git`/`docker`), alias, auto-parseo Tier 3 y ayuda jerárquica."],
          ],
        },
        {
          type: "heading",
          text: "Tier 1 — Tokenizer POSIX (ParseArgs.simple)",
        },
        {
          type: "prose",
          text: "Convierte `argv` en un arreglo de tokens etiquetados (`flag`, `option`, `positional`, `unknownOption`, `missingValue`, `unexpectedValue`). Soporta agrupación corta (`-vo out.txt`), `--` para cortar opciones y `'-'` como posicional.",
        },
        {
          type: "code",
          lang: "js",
          code: `const tokens = ParseArgs.simple(
  ["-vo", "out.txt", "--", "-not-a-flag"],
  [
    { short: "v", long: "verbose" },
    { short: "o", long: "output", kind: "value" },
  ]
);
// [
//   { type: "flag", short: "v", long: "verbose" },
//   { type: "option", short: "o", long: "output", value: "out.txt" },
//   { type: "positional", value: "-not-a-flag" }
// ]`,
        },
        {
          type: "heading",
          text: "Tier 2 — Builder Fluido (new ParseArgs)",
        },
        {
          type: "prose",
          text: "Constructor encadenable con estado reutilizable. Si omites `short` y `long`, deriva automáticamente `--kebab-case` desde el nombre (`dryRun` → `--dry-run`). Valida dependencias (`.requires`) y exclusiones mutuas (`.conflicts`).",
        },
        {
          type: "code",
          lang: "js",
          code: `const cli = new ParseArgs("Usage: deploy [options] <target>")
  .flag("dryRun", { short: "n", help: "Preview without executing" })
  .flag("force",  { short: "f", help: "Skip confirmation prompt" })
  .option("env",  { short: "e", valueName: "ENV", help: "Target environment" })
  .requires("force", "env")
  .conflicts("dryRun", "force");

const parsed = cli.parse(["-e", "staging", "-f", "web-01"]);
// parsed.flags       -> { dryRun: false, force: true }
// parsed.options     -> { env: "staging" }
// parsed.positionals -> ["web-01"]
console.log(cli.usage());`,
        },
        {
          type: "heading",
          text: "Tier 3 — Esquema Declarativo Tipado (ParseArgs.parse)",
        },
        {
          type: "prose",
          text: "Convierte y valida tipos (`boolean`, `string`, `int`, `number`, `enum` vía `choices`), soporta negación automática `--no-<flag>` para booleanos, opciones repetibles (`multiple: true`) y posicionales nombrados + cola `rest: true`.",
        },
        {
          type: "code",
          lang: "js",
          code: `const schema = {
  banner: "Usage: build [options] <entry> [files...]",
  flags: {
    port:   { type: "int", short: "p", default: 8080, help: "Dev server port" },
    minify: { type: "boolean", default: true, help: "Minify output" },
    format: { type: "enum", choices: ["esm", "cjs"], default: "esm" },
    define: { type: "string", short: "D", multiple: true, valueName: "K=V" },
  },
  positionals: [
    { name: "entry", type: "string", required: true, help: "Entry file" },
    { name: "files", type: "string", rest: true, help: "Extra input files" },
  ],
};

const { values, positionals, rest } = ParseArgs.parse(
  ["-p", "3000", "--no-minify", "-D", "A=1", "-D", "B=2", "main.js", "a.js", "b.js"],
  schema
);
// values      -> { port: 3000, minify: false, format: "esm", define: ["A=1", "B=2"] }
// positionals -> { entry: "main.js", files: ["a.js", "b.js"] }
// rest        -> ["a.js", "b.js"]`,
        },
        {
          type: "heading",
          text: "Tier 4 — Árboles de Subcomandos (ParseArgs.run / resolve / commandUsage)",
        },
        {
          type: "prose",
          text: "Enruta subcomandos anidados (hasta 64 niveles), soporta alias cortos, ejecuta automáticamente el esquema Tier 3 del nodo coincidente y llama a `action(ctx)` con `ctx.path`, `ctx.values`, `ctx.positionals` y `ctx.usage`.",
        },
        {
          type: "code",
          lang: "js",
          code: `const tree = {
  name: "git",
  commands: [
    {
      name: "remote",
      help: "Manage tracked repositories",
      commands: [
        {
          name: "add",
          alias: "a",
          help: "Add a new remote",
          flags: {
            fetch: { type: "boolean", short: "f", default: false },
          },
          positionals: [
            { name: "name", type: "string", required: true },
            { name: "url",  type: "string", required: true },
          ],
          action(ctx) {
            return {
              path: ctx.path,
              fetch: ctx.values.fetch,
              name: ctx.positionals.name,
              url: ctx.positionals.url,
            };
          },
        },
      ],
    },
  ],
};

const result = ParseArgs.run(
  ["remote", "a", "-f", "origin", "https://example.com/repo.git"],
  tree
);
// { path: ["remote", "add"], fetch: true, name: "origin", url: "https://example.com/repo.git" }
console.log(ParseArgs.commandUsage(tree, ["remote", "add"]));`,
        },
        {
          type: "heading",
          text: "Errores estructurados (e.code)",
        },
        {
          type: "table",
          headers: ["e.code", "Tiers", "Cuándo se lanza"],
          rows: [
            ["UNKNOWN_OPTION", "2, 3, 4", "Flag `-x` o `--foo` no reconocido."],
            ["MISSING_VALUE", "2, 3, 4", "Opción de valor al final de `argv` sin argumento."],
            ["UNEXPECTED_VALUE", "2, 3, 4", "`--flag=value` pasado a un flag booleano."],
            ["INVALID_VALUE", "3, 4", "Valor inválido para `int`, `number`/`float` o `enum` (`choices`)."],
            ["MISSING_REQUIRED_FLAG", "3, 4", "Falta un flag con `required: true`."],
            ["MISSING_REQUIRED_POSITIONAL", "3, 4", "Falta un posicional con `required: true`."],
            ["TOO_MANY_POSITIONALS", "3, 4", "Posicional extra cuando el esquema no termina en `rest: true`."],
            ["MISSING_REQUIREMENT", "2, 3, 4", "Falta la opción requerida por `.requires()` / `requires`."],
            ["CONFLICTING_OPTIONS", "2, 3, 4", "Se pasaron dos opciones mutuamente excluyentes (`.conflicts()`)."],
            ["MISSING_SUBCOMMAND", "4", "El nodo resuelto no tiene un handler `action` invocable."],
          ],
        },
        {
          type: "code",
          lang: "js",
          code: `try {
  const { values, positionals } = ParseArgs.parse(os.args, schema);
  console.log(values, positionals);
} catch (e) {
  if (e.code) {
    console.error(\`Error [\${e.code}]: \${e.message}\\n\`);
    console.log(ParseArgs.usage(schema));
    os.exit(1);
  }
  throw e;
}`,
        },
        {
          type: "callout",
          kind: "tip",
          title: "Uso de -- con z-run vs binarios compilados",
          text: "Al correr un script con `z-run deploy.js -- -v -p 3000 prod`, el `--` separa los flags de `z-run` de los de tu script (`-v` llegaría a `z-run --version` sin `--`). En un binario generado con `z-run compile`, todos los argumentos pasan directo a `os.args` sin necesitar `--`.",
        },
      ],
    },

    // 11. VOCA
    {
      id: "voca",
      group: "stdlib",
      title: "Voca (68 Utilidades de Strings)",
      short: "Voca",
      badge: "-Dvoca=true",
      keywords: "voca string slugify camelCase kebabCase sprintf chain escape strip",
      summary: "API compatible con voca.js implementada en Zig: 68 funciones en 10 capítulos más encadenamiento fluido.",
      blocks: [
        {
          type: "prose",
          text: "`Voca` expone las 68 funciones de los 10 capítulos de `voca.js` (`Case`, `Chop`, `Count`, `Escape`, `Format`, `Index`, `Manipulate`, `Query`, `Split`, `Strip`), además de `Voca.version` y el envoltorio encadenable `Voca.chain(str)...value()`.",
        },
        {
          type: "code",
          lang: "js",
          code: `Voca.slugify("Café del Mar!");                           // "cafe-del-mar"
Voca.camelCase("bird flight");                           // "birdFlight"
Voca.kebabCase("HelloWorldJS");                          // "hello-world-js"
Voca.sprintf("%s tiene %d items (%.1f kg)", "Ana", 3, 0.5);
// "Ana tiene 3 items (0.5 kg)"

Voca.countWhere("hola123!", (c) => Voca.isAlpha(c));     // 4
Voca.escapeHtml("<b>Hola</b>");                          // "&lt;b&gt;Hola&lt;/b&gt;"

// Encadenamiento fluido
const out = Voca.chain("  Hola Mundo en Zig!  ")
  .trim()
  .slugify()
  .value(); // "hola-mundo-en-zig"`,
        },
      ],
    },

    // 12. ECMASCRIPT 2025 & TEMPORAL
    {
      id: "ecmascript",
      group: "engine",
      title: "ECMAScript 2025 y Temporal",
      short: "ES2025 y Temporal",
      badge: "100% Test262",
      keywords: "temporal regexp iterator using disposable uint8array base64 hex proxy shadowrealm decorators tco atomics",
      summary: "Cobertura completa del lenguaje moderno: 45,639 / 45,639 tests de Test262 al 100% incluyendo Temporal y RegExp /v.",
      blocks: [
        {
          type: "table",
          headers: ["Área del estándar", "Estado", "Destacados"],
          rows: [
            ["test/language (28/28 áreas)", "100.0%", "Clases, campos/métodos privados, Decorators Stage 3, `using`/`await using`, TCO (Proper Tail Calls), generators/async generators."],
            ["Temporal (4,611 / 4,611)", "100.0%", "`PlainDate`, `PlainTime`, `PlainDateTime`, `PlainYearMonth`, `PlainMonthDay`, `Instant`, `Duration`, `ZonedDateTime`."],
            ["RegExp (1,878 / 1,878)", "100.0%", "`z-regex v1.0.0` con flags `/u` y `/v` (operaciones de conjuntos `--`/`&&`, `\\p{...}`, lookbehind variable, case-folding `iv`)."],
            ["Built-ins ES2025", "100.0%", "Iterator helpers (`.map`, `.filter`, `.take`, `.toArray`), `DisposableStack`, `Uint8Array` Base64/Hex, `ResizableArrayBuffer`, `ImmutableArrayBuffer`, `ShadowRealm`, `Proxy`, `Atomics.waitAsync`."],
          ],
        },
        {
          type: "code",
          lang: "js",
          code: `// Temporal nativo (100% Test262)
const today = Temporal.PlainDate.from("2026-12-10");
const due = today.add({ days: 14 });
console.log(due.toString()); // 2026-12-24

// RegExp /v (set notation Unicode)
const lowerOnly = /^[\\p{L}--\\p{Lu}]+$/v;
console.log(lowerOnly.test("hello"), lowerOnly.test("Hello")); // true false

// Iterator helpers + Uint8Array Base64/Hex (ES2025)
const evens = [1, 2, 3, 4, 5].values().filter(x => x % 2 === 0).map(x => x * 10).toArray();
const bytes = Uint8Array.fromHex("deadbeef");
console.log(evens, bytes.toBase64());`,
        },
      ],
    },

    // 13. NATIVE ZIG EXTENSIONS
    {
      id: "native-zig",
      group: "engine",
      title: "Extensiones Nativas en Zig (Zero-FFI)",
      short: "Extensiones Zig",
      badge: "Zero-FFI",
      keywords: "zig native extension defineGlobal ffi benchmark fibonacci bun node uint8array buffer gcNewString gcNewTypedArray hot path",
      summary: "Escribe tu aplicación en JavaScript o TypeScript, acelera solo los hot paths en Zig y obtén el 100% del rendimiento de Zig puro sin FFI ni transpilador.",
      blocks: [
        {
          type: "prose",
          text: "El mayor diferenciador de `z-run` + `z-interpreter` es su frontera nativa directa: en lugar de transpilar todo un programa JS a Zig o pagar serialización C-ABI FFI, escribes tu lógica de negocio en JavaScript/TypeScript y mueves únicamente los bucles críticos (*hot paths*) a funciones Zig compiladas con LLVM dentro del mismo binario.",
        },
        {
          type: "cards",
          items: [
            { title: "Cruce Zero-FFI (~30–80 ns)", desc: "Sin `dlopen`, sin wrappers C-ABI y sin copiar estructuras. Retornar un número (`JSValue.fromNumber`) es un NaN-box en stack con 0 asignaciones en heap." },
            { title: "Valores JS de primera clase", desc: "Strings, objetos, arrays y `Uint8Array` creados con `interp.gcNew*` heredan sus prototipos completos: `hello(\"john\").split(\":\")` funciona nativamente." },
            { title: "Errores idiomáticos (try/catch)", desc: "`interp.throwError(.type_error, ...)` y `.range_error` lanzan excepciones JS reales que tu código captura con `try / catch`." },
            { title: "Mejor que un transpilador", desc: "Mantienes el 100% de la semántica dinámica de ECMAScript 2025 en tu app y aceleras solo las funciones que consumen CPU o procesan buffers grandes." },
          ],
        },
        {
          type: "heading",
          text: "Firma nativa y constructores GC-safe",
        },
        {
          type: "prose",
          text: "Toda función nativa registrada en `z-interpreter` comparte exactamente la misma firma Zig: `fn(ctx: *anyopaque, allocator: Allocator, this_value: JSValue, args: []const JSValue) anyerror!JSValue`.",
        },
        {
          type: "table",
          headers: ["API Zig", "Retorno JS", "Uso recomendado"],
          rows: [
            ["JSValue.fromNumber(f64)", "number", "NaN-box en stack (0 allocs). Ideal para retornos numéricos."],
            ["JSValue.fromBool(bool)", "boolean", "Valor inmediato sin heap."],
            ["interp.gcNewString(slice)", "string", "String trazado por el GC con `String.prototype` completo."],
            ["interp.gcNewObject() / gcNewArray()", "Object / Array", "Contenedores JS rastreados automáticamente por el GC."],
            ["interp.gcNewArrayBuffer(len)", "ArrayBuffer", "Buffer binario propiedad del GC (`ab.asArrayBuffer().value.bytes`)."],
            ["interp.gcNewTypedArray(ab, off, len, .u8)", "Uint8Array", "Vista tipada con `.toHex()`, `.toBase64()` e indexación nativa."],
            ["interp.throwError(.type_error, fmt, args)", "throw TypeError", "Lanza `TypeError`, `RangeError`, `SyntaxError` o `Error` capturable."],
          ],
        },
        {
          type: "heading",
          text: "Ejemplo 1: Función global con strings reales y registro",
        },
        {
          type: "prose",
          text: "Valida argumentos, usa `allocator` únicamente como memoria temporal (*scratch*) liberada con `defer`, y devuelve un string JS real con `interp.gcNewString`:",
        },
        {
          type: "code",
          lang: "zig",
          code: `const std = @import("std");
const Allocator = std.mem.Allocator;
const zinterpreter = @import("zinterpreter");
const zvalue = @import("zvalue");
const Interpreter = zinterpreter.Interpreter;
const JSValue = zvalue.JSValue;

fn helloNative(
    ctx: *anyopaque,
    allocator: Allocator,
    _: JSValue,
    args: []const JSValue,
) anyerror!JSValue {
    const interp: *Interpreter = @ptrCast(@alignCast(ctx));
    const v = if (args.len > 0) args[0] else JSValue.UNDEFINED;
    if (!v.isString()) {
        return interp.throwError(.type_error, "hello(name): expected string", .{});
    }

    const name = v.asString().value.data;
    const out = try std.fmt.allocPrint(allocator, "hello:{s}", .{name});
    defer allocator.free(out);

    // String gestionado por el GC: soporta .split(), .toUpperCase(), etc.
    return interp.gcNewString(out);
}

pub fn installExtensions(interp: *Interpreter) !void {
    const arena = interp.arena_state.allocator();
    const fn_val = try JSValue.newFunction(arena, .{
        .ctx = interp,
        .name = "hello",
        .arity = 1,
        .call = helloNative,
    });
    try interp.defineGlobal("hello", fn_val);
}`,
        },
        {
          type: "code",
          lang: "js",
          code: `// Desde JavaScript se comporta como cualquier función built-in
const parts = hello("john").split(":"); // ["hello", "john"]
console.log(parts[0].toUpperCase(), parts[1]);`,
        },
        {
          type: "heading",
          text: "Ejemplo 2: Acelerar un hot path numérico (sumSquares)",
        },
        {
          type: "prose",
          text: "Para bucles numéricos pesados, el trabajo se ejecuta 100% en código máquina generado por Zig (`ReleaseFast`) y el resultado cruza de vuelta a JS sin tocar el heap:",
        },
        {
          type: "code",
          lang: "zig",
          code: `fn sumSquaresImpl(n: u64) u64 {
    var sum: u64 = 0;
    var i: u64 = 1;
    while (i <= n) : (i += 1) {
        sum +%= i * i;
    }
    return sum;
}

fn sumSquaresNative(
    ctx: *anyopaque,
    _: Allocator,
    _: JSValue,
    args: []const JSValue,
) anyerror!JSValue {
    const interp: *Interpreter = @ptrCast(@alignCast(ctx));
    const v = if (args.len > 0) args[0] else JSValue.UNDEFINED;
    if (!v.isNumber()) {
        return interp.throwError(.type_error, "sumSquares(n): expected number", .{});
    }
    const f = v.asNumber();
    if (f < 0 or !std.math.isFinite(f) or f > 100_000_000) {
        return interp.throwError(.range_error, "sumSquares(n): n must be in [0, 1e8]", .{});
    }
    return JSValue.fromNumber(@floatFromInt(sumSquaresImpl(@intFromFloat(f))));
}`,
        },
        {
          type: "heading",
          text: "Ejemplo 3 (Avanzado): Procesamiento binario Zero-Copy con Uint8Array",
        },
        {
          type: "prose",
          text: "El patrón más potente en producción (hashing, compresión, parsing binario, imágenes o audio): JavaScript prepara un `Uint8Array`, Zig lee el slice de bytes directamente desde el `ArrayBuffer` subyacente sin copiar la entrada, y opcionalmente devuelve un nuevo `Uint8Array` gestionado por el GC.",
        },
        {
          type: "code",
          lang: "zig",
          code: `/// Extrae el slice de bytes de un Uint8Array validando detach y límites.
fn bytesFromUint8Array(interp: *Interpreter, v: JSValue) anyerror![]const u8 {
    return switch (v.unpack()) {
        .typed_array => |box| blk: {
            const ta = &box.value;
            if (ta.kind != .u8 and ta.kind != .u8_clamped) {
                return interp.throwError(.type_error, "expected Uint8Array", .{});
            }
            const buf = &ta.owner.asArrayBuffer().value;
            if (buf.isDetached()) {
                return interp.throwError(.type_error, "TypedArray buffer is detached", .{});
            }
            if (ta.isOutOfBounds()) {
                return interp.throwError(.type_error, "TypedArray view is out of bounds", .{});
            }
            break :blk buf.bytes[ta.byte_offset..][0..ta.byteLength()];
        },
        else => interp.throwError(.type_error, "expected Uint8Array", .{}),
    };
}

/// Crea un nuevo Uint8Array rastreado por el GC (patrón oficial de z-interpreter).
fn bytesToUint8Array(interp: *Interpreter, bytes: []const u8) !JSValue {
    const buf_val = try interp.gcNewArrayBuffer(bytes.len);
    errdefer buf_val.deinit();
    @memcpy(buf_val.asArrayBuffer().value.bytes, bytes);
    return interp.gcNewTypedArray(buf_val, 0, bytes.len, .u8);
}

/// xorChecksum(u8array) -> number (escaneo directo sin copias)
fn xorChecksumNative(ctx: *anyopaque, _: Allocator, _: JSValue, args: []const JSValue) anyerror!JSValue {
    const interp: *Interpreter = @ptrCast(@alignCast(ctx));
    const input = try bytesFromUint8Array(interp, if (args.len > 0) args[0] else JSValue.UNDEFINED);
    var acc: u8 = 0;
    for (input) |b| acc ^= b;
    return JSValue.fromNumber(@floatFromInt(acc));
}

/// reverseBytes(u8array) -> Uint8Array (escribe directo al ArrayBuffer del GC, 0 copias intermedias)
fn reverseBytesNative(ctx: *anyopaque, _: Allocator, _: JSValue, args: []const JSValue) anyerror!JSValue {
    const interp: *Interpreter = @ptrCast(@alignCast(ctx));
    const input = try bytesFromUint8Array(interp, if (args.len > 0) args[0] else JSValue.UNDEFINED);
    const buf_val = try interp.gcNewArrayBuffer(input.len);
    errdefer buf_val.deinit();
    const out = buf_val.asArrayBuffer().value.bytes;
    for (input, 0..) |b, i| out[input.len - 1 - i] = b;
    return interp.gcNewTypedArray(buf_val, 0, input.len, .u8);
}`,
        },
        {
          type: "code",
          lang: "js",
          code: `// Uso idiomático desde JavaScript
const payload = new Uint8Array([0xde, 0xad, 0xbe, 0xef]);
const sum = xorChecksum(payload);        // escaneo a velocidad Zig puro
const rev = reverseBytes(payload);       // retorna un Uint8Array real
console.log(sum, rev.toHex());           // 206 "efbeadde"`,
        },
        {
          type: "heading",
          text: "Benchmarks reales medidos (Linux x86_64, ReleaseFast)",
        },
        {
          type: "prose",
          text: "Workloads binarios y numéricos (`examples/native_advanced`, mediana de 7 corridas): `sumSquares(10M)`, `xorChecksum(10 MB)` y `reverseBytes(1 MB)`:",
        },
        {
          type: "table",
          headers: ["Runtime", "sumSq(10M)", "xor(10MB)", "rev(1MB)"],
          rows: [
            ["pure-zig (ReleaseFast)", "0.000 ms*", "2.750 ms", "0.277 ms"],
            ["z-run + native (Zig)", "0.000 ms*", "2.580 ms", "0.754 ms"],
            ["bun (JS puro)", "11.415 ms", "3.244 ms", "0.793 ms"],
            ["node (JS puro)", "19.027 ms", "6.422 ms", "1.212 ms"],
          ],
        },
        {
          type: "prose",
          text: "Fibonacci recursivo (`examples/native_fib`, 29.860.703 llamadas recursivas en `fib(35)`):",
        },
        {
          type: "table",
          headers: ["Runtime / Implementación", "5 × fib(30)", "fib(35)", "Vs pure-zig"],
          rows: [
            ["pure-zig (ReleaseFast, sin JS)", "10.795 ms", "24.074 ms", "1.00× (base)"],
            ["z-run + fibZig() (JS llamando global Zig)", "10.554 ms", "24.004 ms", "1.00× (idéntico)"],
            ["bun (JS puro)", "28.196 ms", "63.630 ms", "2.64× más lento"],
            ["z-run (JS puro, Bytecode VM)", "29.000 ms", "65.000 ms", "2.70× más lento"],
            ["node v26.5 (JS puro, V8)", "43.884 ms", "96.948 ms", "4.03× más lento"],
          ],
        },
        {
          type: "code",
          lang: "bash",
          code: `# Reproduce ambos benchmarks oficiales en tu máquina
cd ~/z-run
zig build example-advanced -Doptimize=ReleaseFast && bash examples/native_advanced/run.sh
zig build example-fib -Doptimize=ReleaseFast && bash examples/native_fib/run.sh`,
        },
        {
          type: "callout",
          kind: "tip",
          title: "Checklist de memoria y GC al escribir extensiones",
          text: "1) Crea siempre cualquier valor que devuelvas a JS con `interp.gcNew*` (nunca `JSValue.newArrayBuffer`/`newString` directo con `allocator`, o el GC no podrá rastrearlo). 2) Usa el parámetro `allocator` solo para buffers temporales y libéralo con `defer`. 3) Valida `isDetached()` e `isOutOfBounds()` antes de leer un `TypedArray`. 4) Para construir clases nativas con `new` y estado privado (`\\x00` slots), consulta `z-interpreter/docs/NATIVE_EXTENSIONS.md`.",
        },
        {
          type: "callout",
          kind: "info",
          title: "¿Quieres compilar extensiones en ~2–3 s en lugar de recompilar todo el motor?",
          text: "Usa el apartado **SDK Precompilado (`libzrun`)** justo debajo: enlazas solo tu `main.zig` contra `libzrun.a` (estático, default) o `libzrun.so` (dinámico) sin importar el grafo interno de `z-interpreter`, manteniendo 0% pérdida de rendimiento.",
        },
      ],
    },

    {
      id: "sdk",
      group: "engine",
      title: "SDK Precompilado (libzrun)",
      short: "SDK Precompilado (libzrun)",
      badge: "C-ABI · 3 s",
      summary: "Compila extensiones nativas Zig, C, C++ o Rust en ~2–3 segundos enlazando contra libzrun.a (default, 7 targets) o libzrun.so con 0% pérdida de rendimiento.",
      blocks: [
        {
          type: "prose",
          text: "Compilar todo `z-run` desde cero en `ReleaseFast` toma ~45 segundos porque optimiza el motor ECMAScript completo (`z-interpreter`, `z-regex`, `z-temporal`, `z-ts`, `z-crypto`). Para iterar rápido al escribir tus propias extensiones nativas, `z-run` ofrece el motor precompilado como librería **`libzrun.a`** (estática, por defecto) o **`libzrun.so`** (dinámica), junto con el wrapper **`sdk/zrun_sdk.zig`** y el header C11 **`include/zrun.h`**.",
        },
        {
          type: "heading",
          text: "Los 3 modos de enlace",
        },
        {
          type: "table",
          headers: ["Modo", "Artefacto", "Tiempo ReleaseFast", "Dependencias", "Cuándo usarlo"],
          rows: [
            ["static (default)", "libzrun.a (7.6 MB)", "3.01 s", "Ninguna (0 libc)", "Producción y distribución: binario standalone en Linux, macOS y FreeBSD."],
            ["dynamic", "libzrun.so / .dylib (6.3 MB)", "2.41 s", "libc + rpath", "Iteración local ultrarrápida o múltiples binarios compartiendo el motor."],
            ["source", "zig build example-*", "~45 s", "Toolchain Zig + árbol fuente", "Cuando necesitas modificar el motor interno o acceder a internals sin C-ABI."],
          ],
        },
        {
          type: "callout",
          kind: "info",
          title: "Compatibilidad multi-arquitectura (incluyendo macOS)",
          text: "En **Linux, macOS y FreeBSD**, las librerías estáticas comparten el formato estándar `.a` (`libzrun.a`). Como el build estático de `libzrun.a` no enlaza `libc`, cada release publica paquetes `libzrun-<target>.tar.gz` precompilados para las **7 arquitecturas** (Linux musl x64/ARM64/RISC-V, macOS Apple Silicon/Intel y FreeBSD x64/ARM64). Solo la versión dinámica cambia de extensión (`.so` en Linux/FreeBSD, `.dylib` en macOS) y se compila localmente.",
        },
        {
          type: "heading",
          text: "Inicio rápido (recomendado): z-run sdk init y z-run sdk build run",
        },
        {
          type: "prose",
          text: "Desde `v0.1.35`, no necesitas ejecutar `curl`, `tar` ni `zig build-exe` manualmente. Con `z-run sdk init` se detecta tu OS/arquitectura, se descarga `libzrun.a` verificando su SHA256 y se crean `zrun.toml`, `main.zig`, `app.js` y `.gitignore` listos para compilar en ~3 segundos:",
        },
        {
          type: "code",
          lang: "bash",
          code: `mkdir my-zrun-app && cd my-zrun-app
z-run sdk init my-app       # usa --ts para iniciar con app.ts
z-run sdk build run         # compila ./my-app (~3 s) y lo ejecuta`,
        },
        {
          type: "prose",
          text: "El archivo **`zrun.toml`** generado controla el nombre del binario, optimización, enlace (`static` o `dynamic`) y qué globales JS se activan o desactivan:",
        },
        {
          type: "code",
          lang: "bash",
          code: `[app]
name = "my-app"
entry = "main.zig"
script = "app.js"
optimize = "ReleaseFast" # Debug | ReleaseSafe | ReleaseFast | ReleaseSmall
strip = true

[sdk]
version = "0.1.35"
dir = "zrun-sdk"
linkage = "static"       # static (.a, default) | dynamic (.so / .dylib)

[features]
ts = true                # TypeScript (.ts/.mts/.cts via z-ts)
yaml = true              # Global YAML (pon false para desactivar)
toml = true              # Global TOML
crypto = true            # Global Crypto y os.crypto
args = true              # Global ParseArgs y os.argsParser
voca = true              # Global Voca
os = true                # Global os (readFile, writeFile, args, exit)`,
        },
        {
          type: "callout",
          kind: "warning",
          title: "Decisión de diseño: [features] en zrun.toml vs. tamaño del binario",
          text: "El `libzrun.a` precompilado que descarga `z-run sdk init` incluye **todos** los módulos compilados para que tu proyecto enlace en ~3 s. Por diseño, poner `yaml = false` o `voca = false` en `zrun.toml` **desactiva esos globales en tiempo de ejecución** (`typeof YAML === \"undefined\"`, útil para restringir/sandboxear la API JS), pero **no reduce el peso del binario (~6.4 MB)** porque ese código ya estaba dentro del `.a`. Si tu objetivo es **achicar el tamaño físico del ejecutable**, compila un `libzrun.a` recortado una sola vez desde el repo (`zig build lib -Doptimize=ReleaseFast -Dyaml=false -Dvoca=false -Dtoml=false`) y reemplaza `zrun-sdk/lib/libzrun.a`.",
        },
        {
          type: "table",
          headers: ["Comando", "Qué hace"],
          rows: [
            ["z-run sdk init [name]", "Crea `zrun.toml`, `main.zig`, `app.js` (o `app.ts` con `--ts`), `.gitignore` y descarga `libzrun.a` con verificación SHA256."],
            ["z-run sdk build", "Lee `zrun.toml`, genera `zrun-sdk/config.zig`, descarga `libzrun.a` automáticamente si falta (ideal tras `git clone`) y compila `./<app.name>`."],
            ["z-run sdk build run", "Compila `./<app.name>` y lo ejecuta de inmediato (alias: `z-run sdk run`)."],
            ["z-run sdk update", "Actualiza `zrun-sdk/` a la última versión (o `--version <tag>`)."],
          ],
        },
        {
          type: "heading",
          text: "Guía manual paso a paso (sin z-run sdk CLI)",
        },
        {
          type: "prose",
          text: "No necesitas clonar `z-run` ni `z-interpreter`. Solo necesitas **Zig 0.17.0** instalado y seguir estos 4 pasos literales. Al terminar, tu carpeta tendrá esta estructura exacta:",
        },
        {
          type: "code",
          lang: "bash",
          code: `my-zrun-app/
├── main.zig          # Tu función nativa en Zig (fibZig) + arranque del motor
├── app.js            # Tu script JS (o app.ts) que llama a fibZig(35)
├── build.zig         # Opcional: para compilar con \`zig build run\`
└── zrun-sdk/         # Extraído del Release oficial (2.4–2.8 MB)
    ├── lib/libzrun.a
    ├── sdk/zrun_sdk.zig
    └── include/zrun.h`,
        },
        {
          type: "prose",
          text: "**Paso 1 — Crea el directorio y descarga el SDK para tu sistema operativo:**",
        },
        {
          type: "code",
          lang: "bash",
          code: `mkdir my-zrun-app && cd my-zrun-app

# Elige el paquete que corresponde a tu máquina:
#   Linux x86_64:        libzrun-x86_64-linux-musl.tar.gz
#   Linux ARM64:         libzrun-aarch64-linux-musl.tar.gz
#   macOS Apple Silicon: libzrun-aarch64-macos.tar.gz
#   macOS Intel:         libzrun-x86_64-macos.tar.gz
#   FreeBSD x86_64:      libzrun-x86_64-freebsd.tar.gz
curl -fsSLO https://github.com/carlos-sweb/z-run/releases/latest/download/libzrun-x86_64-linux-musl.tar.gz
mkdir -p zrun-sdk && tar -xzf libzrun-x86_64-linux-musl.tar.gz -C zrun-sdk`,
        },
        {
          type: "prose",
          text: "**Paso 2 — Crea `app.js`** (también puede ser `app.ts`; `evalFile` detecta TypeScript automáticamente por extensión):",
        },
        {
          type: "code",
          lang: "js",
          code: `const start = Date.now();
const result = fibZig(35);
const elapsedMs = Date.now() - start;

console.log({ result, elapsedMs });`,
        },
        {
          type: "prose",
          text: "**Paso 3 — Crea `main.zig`** registrando `fibZig` y ejecutando `app.js` con `engine.evalFile`:",
        },
        {
          type: "code",
          lang: "zig",
          code: `const std = @import("std");
const zrun = @import("zrun_sdk");

fn fibImpl(n: u64) u64 {
    if (n <= 1) return n;
    return fibImpl(n - 1) + fibImpl(n - 2);
}

// IMPORTANTE: toda función nativa del SDK debe llevar \`callconv(.c)\`
fn fibNative(
    engine: *zrun.Engine,
    _: ?*anyopaque,
    _: zrun.Value,
    args: [*]const zrun.Value,
    argc: usize,
) callconv(.c) zrun.Value {
    if (argc == 0) return engine.throwTypeError("fibZig(n): expected number");
    const f = args[0].asNumber() orelse return engine.throwTypeError("fibZig(n): expected number");
    if (f < 0 or !std.math.isFinite(f) or f > 45) {
        return engine.throwRangeError("fibZig(n): n must be in [0, 45]");
    }
    return zrun.Value.fromNumber(@floatFromInt(fibImpl(@intFromFloat(f))));
}

pub fn main() !void {
    const engine = try zrun.Engine.init();
    defer engine.deinit();

    try engine.defineFn("fibZig", 1, fibNative, null);
    try engine.evalFile("app.js");
}`,
        },
        {
          type: "prose",
          text: "**Paso 4 — Compila y ejecuta (~3 segundos en ReleaseFast):** puedes hacerlo con un solo comando `zig build-exe` **o** usando un `build.zig` estándar.",
        },
        {
          type: "code",
          lang: "bash",
          code: `# Forma A: un solo comando directo (sin build.zig)
zig build-exe -OReleaseFast -fstrip \\
  --dep zrun_sdk -Mroot=main.zig -Mzrun_sdk=zrun-sdk/sdk/zrun_sdk.zig \\
  zrun-sdk/lib/libzrun.a -femit-bin=./my-app

./my-app
# Salida esperada:
# {
#   result: 9227465,
#   elapsedMs: 24,
# }`,
        },
        {
          type: "code",
          lang: "zig",
          code: `// Forma B (opcional): build.zig para compilar y correr con \`zig build run -Doptimize=ReleaseFast\`
const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    const sdk_mod = b.createModule(.{
        .root_source_file = b.path("zrun-sdk/sdk/zrun_sdk.zig"),
        .target = target,
        .optimize = optimize,
    });

    const root_mod = b.createModule(.{
        .root_source_file = b.path("main.zig"),
        .target = target,
        .optimize = optimize,
    });
    root_mod.addImport("zrun_sdk", sdk_mod);
    root_mod.addObjectFile(b.path("zrun-sdk/lib/libzrun.a"));

    const exe = b.addExecutable(.{
        .name = "my-app",
        .root_module = root_mod,
    });
    b.installArtifact(exe);

    const run_cmd = b.addRunArtifact(exe);
    const run_step = b.step("run", "Run the app");
    run_step.dependOn(&run_cmd.step);
}`,
        },
        {
          type: "callout",
          kind: "tip",
          title: "Errores comunes al empezar",
          text: "1) **Ruta de `zrun_sdk.zig`**: al descomprimir el tar en `zrun-sdk/`, el archivo queda en `zrun-sdk/sdk/zrun_sdk.zig` y la librería en `zrun-sdk/lib/libzrun.a`. 2) **`callconv(.c)` obligatorio**: todas las funciones pasadas a `engine.defineFn` deben declarar `callconv(.c)`. 3) **Misma arquitectura**: descarga el `libzrun-<target>.tar.gz` que coincida con tu OS y CPU (en Linux usa `*-linux-musl`; en Mac M1–M4 usa `aarch64-macos`).",
        },
        {
          type: "heading",
          text: "Compilar el SDK localmente (.a y .so)",
        },
        {
          type: "code",
          lang: "bash",
          code: `cd ~/z-run
zig build lib -Doptimize=ReleaseFast                 # default: zig-out/lib/libzrun.a (7.6 MB, sin libc)
zig build lib -Dlinkage=dynamic -Doptimize=ReleaseFast # solo dinámica: zig-out/lib/libzrun.so (6.3 MB)
zig build lib -Dlinkage=both -Doptimize=ReleaseFast    # ambas: .a + .so + sdk/ + include/`,
        },
        {
          type: "heading",
          text: "Ejemplo en Zig con sdk/zrun_sdk.zig",
        },
        {
          type: "prose",
          text: "Tu código importa únicamente `std` y `zrun_sdk` (cero imports de `z-interpreter`, `z-value` o `z-regex`). Cada valor `zrun.Value` viaja en un único registro de 64 bits (el NaN-box directo de `JSValue`), por lo que cruzar la frontera C-ABI tiene sobrecoste prácticamente cero:",
        },
        {
          type: "code",
          lang: "zig",
          code: `const std = @import("std");
const zrun = @import("zrun_sdk");

fn xorChecksumFn(
    engine: *zrun.Engine,
    _: ?*anyopaque,
    _: zrun.Value,
    args: [*]const zrun.Value,
    argc: usize,
) callconv(.c) zrun.Value {
    if (argc == 0) return engine.throwTypeError("xorChecksum: expected Uint8Array");
    const input = engine.uint8ArraySlice(args[0]) orelse return zrun.Value.undefinedVal();
    var acc: u8 = 0;
    for (input) |b| acc ^= b;
    return zrun.Value.fromNumber(@floatFromInt(acc));
}

fn reverseBytesFn(
    engine: *zrun.Engine,
    _: ?*anyopaque,
    _: zrun.Value,
    args: [*]const zrun.Value,
    argc: usize,
) callconv(.c) zrun.Value {
    if (argc == 0) return engine.throwTypeError("reverseBytes: expected Uint8Array");
    const input = engine.uint8ArraySlice(args[0]) orelse return zrun.Value.undefinedVal();
    const out = engine.allocUint8Array(input.len) orelse return zrun.Value.undefinedVal();
    for (input, 0..) |b, i| out.bytes[input.len - 1 - i] = b;
    return out.value;
}

pub fn main() !void {
    const engine = try zrun.Engine.init();
    defer engine.deinit();

    try engine.defineFn("xorChecksum", 1, xorChecksumFn, null);
    try engine.defineFn("reverseBytes", 1, reverseBytesFn, null);

    try engine.eval(
        \\\\const payload = new Uint8Array([0xde, 0xad, 0xbe, 0xef]);
        \\\\console.log(xorChecksum(payload), reverseBytes(payload).toHex());
    );
}`,
        },
        {
          type: "code",
          lang: "bash",
          code: `# 1. Enlace estático con libzrun.a (default, ~3.0 s, binario 100% standalone)
zig build-exe -OReleaseFast -fstrip \\
  --dep zrun_sdk -Mroot=main.zig -Mzrun_sdk=zrun-sdk/sdk/zrun_sdk.zig \\
  zrun-sdk/lib/libzrun.a -femit-bin=./my-app

# 2. Enlace dinámico con libzrun.so (~2.4 s, requiere -lc y -rpath)
zig build-exe -OReleaseFast -fstrip -lc \\
  --dep zrun_sdk -Mroot=main.zig -Mzrun_sdk=zig-out/sdk/zrun_sdk.zig \\
  zig-out/lib/libzrun.so -rpath zig-out/lib -femit-bin=./my-app-dyn

# 3. Benchmark oficial incluido en el repo (static | dynamic | both | source | all)
bash examples/sdk_fast_build/bench_build.sh both`,
        },
        {
          type: "heading",
          text: "Referencia C-ABI (include/zrun.h) — C, C++ y Rust",
        },
        {
          type: "prose",
          text: "El header `include/zrun.h` expone las mismas 22 funciones `extern \"C\"` para embeber `z-run` desde C, C++ o Rust (`bindgen` / `extern \"C\"`):",
        },
        {
          type: "table",
          headers: ["Grupo", "Funciones en include/zrun.h"],
          rows: [
            ["Ciclo de vida", "`zrun_create`, `zrun_destroy`, `zrun_eval(engine, ptr, len, is_ts)`, `zrun_eval_file`"],
            ["Funciones host", "`zrun_define_fn(engine, name, len, arity, fn_ptr, user_ctx)`"],
            ["Valores inmediatos", "`zrun_val_undefined`, `zrun_val_null`, `zrun_val_bool`, `zrun_val_number`, `zrun_val_is_number`, `zrun_val_as_number`, `zrun_val_is_bool`, `zrun_val_as_bool`, `zrun_val_is_string`"],
            ["Strings y Uint8Array", "`zrun_string_slice`, `zrun_new_string`, `zrun_uint8array_slice` (zero-copy), `zrun_new_uint8array` (GC-safe)"],
            ["Excepciones JS", "`zrun_throw_type_error`, `zrun_throw_range_error`, `zrun_throw_error`"],
          ],
        },
        {
          type: "code",
          lang: "bash",
          code: `# Ejemplo mínimo en C enlazando contra libzrun.a
cat << 'EOF' > demo.c
#include "zrun.h"
#include <string.h>

int main(void) {
    ZRunEngine *engine = zrun_create();
    const char *code = "const x: number = 21 * 2; console.log({ answer: x });";
    int rc = zrun_eval(engine, (const uint8_t *)code, strlen(code), true);
    zrun_destroy(engine);
    return rc;
}
EOF
cc -O2 -I zrun-sdk/include demo.c zrun-sdk/lib/libzrun.a -o demo && ./demo`,
        },
        {
          type: "callout",
          kind: "info",
          title: "Roadmap del SDK: objetos y arrays JS anidados",
          text: "Actualmente el C-ABI cubre primitivos (`number`, `bool`, `string`), `Uint8Array` zero-copy y excepciones JS. Si hoy necesitas devolver estructuras anidadas tipo `parseMyFormat()` (al estilo de `YAML.parse` o `TOML.parse`), puedes devolver un string JSON y parsearlo en JS con `JSON.parse(...)`, o usar la integración directa en Zig (sección **Extensiones Zig**). **Próximamente en el SDK:** agregaremos `zrun_new_object`, `zrun_set_prop`, `zrun_new_array` y `zrun_array_push` en `include/zrun.h` y `zrun_sdk.zig` para construir objetos y arrays complejos directamente desde `libzrun.a` en compilaciones de ~3 s.",
        },
        {
          type: "heading",
          text: "Benchmarks reales medidos (Linux x86_64, ReleaseFast)",
        },
        {
          type: "table",
          headers: ["Modo / Runtime", "Compilación fría", "sumSq(10M)", "xor(10MB)", "rev(1MB)"],
          rows: [
            ["pure-zig (base)", "—", "0.000 ms", "2.750 ms", "0.277 ms"],
            ["sdk + libzrun.a (estático, 7.6 MB)", "3.01 s", "0.000 ms", "2.776 ms", "0.534 ms"],
            ["sdk + libzrun.so (dinámico, 6.3 MB)", "2.41 s", "0.001 ms", "2.760 ms", "0.550 ms"],
            ["z-run + native (desde fuente)", "~45 s", "0.000 ms", "2.580 ms", "0.754 ms"],
            ["bun (JS puro)", "—", "11.415 ms", "3.244 ms", "0.793 ms"],
            ["node (JS puro)", "—", "19.027 ms", "6.422 ms", "1.212 ms"],
          ],
        },
      ],
    },
  ],
};
