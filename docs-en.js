window.ZRUN_DOCS = window.ZRUN_DOCS || {};

window.ZRUN_DOCS.en = {
  ui: {
    searchPlaceholder: "Search section, API or flag...",
    noResults: "No matching documentation sections.",
    menuLabel: "Documentation sections",
    prev: "Previous",
    next: "Next",
    flagLabel: "Feature flag:",
    copy: "Copy",
    copied: "Copied ✓",
  },
  groups: [
    { id: "start", label: "Getting Started" },
    { id: "runtime", label: "Runtime & I/O" },
    { id: "stdlib", label: "Native Libraries" },
    { id: "engine", label: "Engine & Advanced" },
  ],
  sections: [
    // 1. INTRO
    {
      id: "intro",
      group: "start",
      title: "Introduction & Architecture",
      short: "Introduction",
      badge: "v0.1.33",
      keywords: "architecture quickjs zig z-interpreter test262 bytecode",
      summary: "How z-run is designed, the clean split between engine and runtime, and ECMAScript compliance guarantees.",
      blocks: [
        {
          type: "prose",
          text: "z-run is a minimal JavaScript and TypeScript script runtime written from scratch in Zig 0.17. It deliberately follows QuickJS's clean boundary: the engine (`z-interpreter`) knows nothing about files or processes, while `z-run` provides OS capabilities (`os`, relative ES Module loader, CLI, REPL, and standalone binary compilation).",
        },
        {
          type: "cards",
          items: [
            { title: "Test262 100.00%", desc: "45,639 / 45,639 executed tests passing (0 FAIL, 0 CRASH, 0 TIMEOUT) across all 92 areas." },
            { title: "Bytecode VM + Tree-Walker", desc: "Compiles scripts to register bytecode with seamless fallback to the tree-walker for advanced syntax." },
            { title: "Zero-dependency static binary", desc: "On Linux musl it produces a 100% static ELF with zero glibc dependency — runs on any distro or minimal container." },
            { title: "Linker-level modularity", desc: "Every native extension (TypeScript, Crypto, YAML, TOML, Voca, ParseArgs) can be stripped at compile time with `-D` flags." },
          ],
        },
        {
          type: "heading",
          text: "Modular z-* Ecosystem",
        },
        {
          type: "table",
          headers: ["Package", "Pinned Version", "Role"],
          rows: [
            ["z-interpreter", "v0.4.48", "ECMAScript 2025 engine, Bytecode VM, GC, Temporal, RegExp, console, and native globals"],
            ["z-regex", "v1.0.0", "Unicode /u and /v RegExp engine (set notation, variable lookbehind, DFA + JIT)"],
            ["z-temporal", "v0.2.9", "Full TC39 Temporal implementation (4,611 / 4,611 Test262)"],
            ["z-ts", "v0.5.0", "TypeScript type-stripping and transforms (99.54% official conformance)"],
            ["z-crypto + z-uuid", "v0.1.0 / v1.0.0", "UUID v4/v7, CSPRNG, SHA/BLAKE3, HMAC, XChaCha20-Poly1305, Argon2id, Base32, TOTP, JWS"],
            ["z-yaml / z-toml / z-json", "v0.3.3 / v0.2.3", "Native Zig parsers and serializers"],
            ["z-args / z-voca", "v0.2.0 / v0.2.3", "4-tier CLI argument parsing and 68 voca.js-compatible string utilities"],
          ],
        },
      ],
    },

    // 2. CLI & REPL
    {
      id: "cli",
      group: "start",
      title: "CLI, REPL & Execution Modes",
      short: "CLI & REPL",
      badge: "CLI",
      keywords: "eval print repl engine bytecode disasm preload script module exit",
      summary: "All command-line options, quick evaluation with -e/-p, persistent REPL sessions, and exit codes.",
      blocks: [
        {
          type: "table",
          headers: ["Command / Flag", "Description"],
          rows: [
            ["z-run <file> [args...]", "Runs a .js, .mjs, .ts, .mts, or .cts file. Auto-detects ES Module vs Script and TypeScript."],
            ["-e, --eval <code>", "Evaluates a code string directly. Like Node, does not auto-print unless -p is passed."],
            ["-p, --print", "With -e, prints the resulting value using the colored formatter."],
            ["--ts", "Enables TypeScript mode for -e, --preload, REPL, or extensionless files."],
            ["--ts-strip-only", "Strict Node-compatible mode: rejects enum, namespace, and parameter properties."],
            ["--module / --script", "Forces strict ES Module or Classic Script goal symbol."],
            ["--preload <file>", "Evaluates a preload script before the main target (repeatable)."],
            ["--engine=bytecode|ast|tree", "Selects execution engine (bytecode by default)."],
            ["--disasm", "Prints bytecode disassembly and fallback diagnostics before running."],
            ["--", "Ends z-run flag parsing; every following argument goes to os.args."],
            ["z-run compile <in> -o <out>", "Packages a .js or .ts script into a standalone executable."],
            ["z-run update [--version <tag>] [-f]", "Updates z-run to the latest release (or a pinned tag)."],
            ["z-run uninstall [-y] [--keep-path]", "Uninstalls ~/.z-run and cleans the PATH block from shell rc files."],
            ["-v, --version / -h, --help", "Prints installed version or CLI usage."],
          ],
        },
        {
          type: "heading",
          text: "Quick evaluation & interactive REPL",
        },
        {
          type: "code",
          lang: "bash",
          code: `# Evaluate without printing (requires console.log)
z-run -e "console.log('Hello world')"

# Evaluate and print the formatted colored result
z-run -e "[1, 2, 3].map(x => x * 10)" -p

# Evaluate TypeScript inline
z-run --ts -e "const n: number = 21; n * 2" -p

# Pass flags to your script without z-run consuming them (using --)
z-run my_cli.js -- -v --port 3000

# Start REPL (bindings persist across lines; Ctrl+D exits)
z-run`,
        },
        {
          type: "callout",
          kind: "note",
          title: "Exit codes & deterministic flushing",
          text: "z-run always flushes stdout before reporting any error on stderr, so logs emitted prior to a failure land in order. Exits 0 on success and 1 on usage errors, syntax errors, or uncaught exceptions (`Uncaught TypeError: ...`).",
        },
      ],
    },

    // 3. ES MODULES
    {
      id: "modules",
      group: "start",
      title: "ES Modules & Imports",
      short: "ES Modules",
      badge: "ESM",
      keywords: "import export dynamic top-level await with json text bytes defer source",
      summary: "Relative ES Module resolution, Top-Level await, dynamic import(), and ES2025 import attributes.",
      blocks: [
        {
          type: "prose",
          text: "z-run implements the full ES Module graph over `std.Io`, including cyclic async modules, Top-Level `await`, dynamic `import()`, `with` import attributes for static data, and modern `import defer` / `import source`.",
        },
        {
          type: "code",
          lang: "js",
          code: `// Standard relative import
import { add } from "./utils/math.js";

// ES2025 import attributes: JSON, plain text, and raw bytes (Uint8Array)
import pkg from "./package.json" with { type: "json" };
import template from "./email.txt" with { type: "text" };
import sig from "./key.bin" with { type: "bytes" };

// Dynamic import
const mod = await import("./plugin.js");

// Top-Level await
const value = await Promise.resolve(add(20, 22));
console.log(pkg.name, value, sig.byteLength);`,
        },
        {
          type: "callout",
          kind: "warning",
          title: "Relative resolution only (no node_modules)",
          text: "Module specifiers must be relative (`./...`, `../...`) or absolute paths. z-run does not resolve bare package names from `node_modules` (such as `import 'lodash'`).",
        },
      ],
    },

    // 4. TYPESCRIPT
    {
      id: "typescript",
      group: "start",
      title: "TypeScript Support (z-ts)",
      short: "TypeScript (z-ts)",
      badge: "-Dts=true",
      keywords: "ts mts cts strip-only enum namespace interface type zod valibot radash",
      summary: "Run .ts, .mts, and .cts files directly with 1:1 line-preserving type stripping and native transforms.",
      blocks: [
        {
          type: "prose",
          text: "Like Bun, Deno, and Node, z-run executes TypeScript directly without running a static type-checker at runtime (use `tsc --noEmit` in your editor or CI). The built-in `z-ts` engine scores 99.54% on the official TypeScript conformance suite (`--ts-strip-only`) and 98.81% in full transform mode.",
        },
        {
          type: "heading",
          text: "What works",
        },
        {
          type: "table",
          headers: ["Category", "Supported features"],
          rows: [
            ["Erasable syntax (1:1 lines)", "Type annotations on variables, destructuring, parameters (`?`, `...rest`, `this: Ctx`), `catch (e: unknown)`, `interface`, `type`, `declare`, generics `<T extends U = V>`, `as`, `as const`, `satisfies`, `<Type>expr`, non-null `!`, `abstract`, `implements`, `override`, `accessor`, and overload signatures."],
            ["Transforms (enabled by default)", "`enum` (numeric with constant expressions `1 << 2`, auto-increment, reverse mapping, string enums, `export enum`, `const enum`), constructor parameter properties (`constructor(public x: number)` respecting `super()`), `namespace` (simple, `export`, `A.B`, declaration merging), and automatic elision of type-only import bindings."],
            ["TS module resolution", "Extensionless imports (`'./lib'` → `.ts`/`.mts`/`.js`/`.mjs`), directory index resolution (`'./pkg'` → `/index.ts`), and TS ESM fallback (`'./lib.js'` → `'./lib.ts'`)."],
            ["Real-world libraries verified", "Tested directly from `.ts` source with zero pre-transpilation: Zod v4, Valibot, Radash, Neverthrow, and Superstruct."],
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
          text: "Strict mode (--ts-strip-only) & scope limits",
        },
        {
          type: "code",
          lang: "bash",
          code: `# Standard execution (supports enum, namespace & parameter properties)
z-run app.ts

# Strict Node-compatible mode (rejects non-erasable syntax with file:line:col)
z-run --ts-strip-only app.ts`,
        },
        {
          type: "callout",
          kind: "warning",
          title: "What is deliberately NOT supported",
          text: "No static type-checking at runtime; `tsconfig.json` (`paths`, `baseUrl`) is ignored; no `node_modules` resolution; no legacy `experimentalDecorators` (standard ES2025 Stage 3 decorators are supported natively); no legacy CommonJS TS (`import x = require(...)` / `export =`); and `const enum` emits as a local enum object without cross-file inlining.",
        },
      ],
    },

    // 5. OS GLOBAL
    {
      id: "os",
      group: "runtime",
      title: "Global os (Files, Args & Process)",
      short: "Global os",
      badge: "Core",
      keywords: "readFile writeFile args exit fs files enoent",
      summary: "QuickJS-style synchronous file I/O, script arguments, and process exit.",
      blocks: [
        {
          type: "table",
          headers: ["Member", "Signature / Type", "Description"],
          rows: [
            ["os.readFile", "(path: string) => string", "Reads an entire file as UTF-8 (256 MiB limit). Throws a catchable JS Error naming the Zig error and path."],
            ["os.writeFile", "(path: string, contents: string) => void", "Creates or truncates a file and writes its contents synchronously."],
            ["os.args", "string[]", "Array of script arguments following the script path."],
            ["os.exit", "(code?: number) => never", "Terminates the process with exit code (0–255; defaults to 0)."],
            ["os.crypto", "typeof Crypto", "Direct compatibility alias: `os.crypto === Crypto`."],
            ["os.argsParser", "{ simple }", "Compatibility shim delegating to `ParseArgs.simple`."],
          ],
        },
        {
          type: "code",
          lang: "js",
          code: `// count-words.js
const inputPath = os.args[0];
if (!inputPath) {
  console.error("Usage: z-run count-words.js <file>");
  os.exit(1);
}

try {
  const text = os.readFile(inputPath);
  const words = text.trim().split(/\\s+/).filter(Boolean);
  os.writeFile("out.txt", \`\${words.length} words\\n\`);
  console.log("Words:", words.length);
} catch (err) {
  console.error("Failed to read file:", err.message);
  os.exit(1);
}`,
        },
      ],
    },

    // 6. CONSOLE
    {
      id: "console",
      group: "runtime",
      title: "Expressive Console & ANSI Colors",
      short: "Console & Colors",
      badge: "18 methods",
      keywords: "log warn error dir table assert time timeEnd timeLog count group clear trace ansi no_color force_color",
      summary: "Bun-style colored terminal output on TTY, Unicode tables, cycle safety, printf specifiers, and timers.",
      blocks: [
        {
          type: "prose",
          text: "On interactive terminals (TTY), `console` automatically enables a Bun-inspired ANSI palette: yellow for numbers/booleans/BigInt, green for quoted strings and Symbols, dim gray for `undefined`, bold for `null`, cyan for functions, magenta for `Date`/`Temporal`, and red for `RegExp`/`Error`. Pipes receive clean plain text. Respects `NO_COLOR` and `FORCE_COLOR`.",
        },
        {
          type: "table",
          headers: ["Method", "Stream", "Behavior"],
          rows: [
            ["log / info / debug", "stdout", "Expressive formatting + `%s`, `%d`, `%i`, `%f`, `%o`, `%O`, `%j`, `%%` specifiers."],
            ["warn / error", "stderr", "Same rich formatter directed to stderr with independent TTY detection."],
            ["dir(obj, opts?)", "stdout", "Configurable inspection with `{ depth: number | null, colors: boolean }`."],
            ["table(data, cols?)", "stdout", "Unicode box-drawing table (`┌─┬─┐`), ANSI-aware alignment, and optional column filter."],
            ["assert(cond, ...args)", "stderr", "When `cond` is falsy, prints `Assertion failed: ...` to stderr."],
            ["time / timeLog / timeEnd", "stdout", "High-resolution monotonic timers (`µs`, `ms`, `s`) per label."],
            ["count / countReset", "stdout", "Per-label counters (`default: 1`, `req: 2`)."],
            ["group / groupCollapsed / groupEnd", "stdout", "Indents subsequent logs by 2 spaces per nesting level."],
            ["clear()", "stdout", "Clears the terminal (`\\x1b[2J\\x1b[H`) only when stdout is a TTY."],
            ["trace(...args)", "stderr", "Prints `Trace:` prefix followed by formatted arguments."],
          ],
        },
        {
          type: "code",
          lang: "js",
          code: `// Multi-line objects, rich types, and safe circular references
const a = { ok: true, count: 42n };
a.self = a;
console.log(a);
console.log(new Map([["k", 1]]), new Set(["a", "b"]), new Uint8Array([1, 2, 255]));

// Compact Unicode table + column filter
console.table([
  { lang: "Zig", speed: 100, mem: "manual" },
  { lang: "JS",  speed: 85,  mem: "gc" },
], ["lang", "speed"]);

// Timers, counters, and groups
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
      title: "Standalone Binaries & Feature Flags",
      short: "Compile Binaries",
      badge: "Standalone",
      keywords: "compile standalone embedFile -Dscript -Dts -Dcrypto -Dyaml -Dtoml musl",
      summary: "Two ways to package scripts into zero-dependency executables and strip unused modules at compile time.",
      blocks: [
        {
          type: "heading",
          text: "Mode 1: z-run compile (no Zig required)",
        },
        {
          type: "prose",
          text: "Appends your `.js` or `.ts` script (pre-stripped to plain JS if TypeScript) to a copy of the `z-run` binary. Ideal for distributing CLI tools from any machine that already has `z-run`.",
        },
        {
          type: "code",
          lang: "bash",
          code: `z-run compile app.ts -o ./my-cli        # fails if output already exists
z-run compile app.ts -o ./my-cli -f     # overwrite with -f / --force
./my-cli --port 8080                    # all args go straight to os.args (no -- needed)`,
        },
        {
          type: "heading",
          text: "Mode 2: Build-time embed with Zig (-Dscript + cross-compile)",
        },
        {
          type: "code",
          lang: "bash",
          code: `# Embeds script via @embedFile and cross-compiles to static Linux musl
zig build install -Dscript=app.js -Dname=my-app \\
  -Dtarget=x86_64-linux-musl -Doptimize=ReleaseFast`,
        },
        {
          type: "heading",
          text: "Compile-time feature flags",
        },
        {
          type: "table",
          headers: ["Build flag", "Default", "What is removed from the binary"],
          rows: [
            ["-Dts=false", "true", "Removes z-ts (TypeScript support). JavaScript-only binary."],
            ["-Dcrypto=false", "true", "Removes Crypto and os.crypto (z-crypto + z-uuid)."],
            ["-Dcrypto-<submod>=false", "true", "Fine-grained: uuid, random, hash, hmac, aead, password, base32, totp, jws."],
            ["-Dyaml=false", "true", "Removes YAML global and z-yaml."],
            ["-Dtoml=false", "true", "Removes TOML global and z-toml."],
            ["-Dvoca=false", "true", "Removes Voca global and z-voca."],
            ["-Dargs=false", "true", "Removes ParseArgs and os.argsParser."],
          ],
        },
        {
          type: "callout",
          kind: "note",
          title: "Single-file scope",
          text: "Standalone binaries execute a single file as a strict Script. Multi-file `import`/`export` statements are not resolved inside baked binaries.",
        },
      ],
    },

    // 8. CRYPTO
    {
      id: "crypto",
      group: "stdlib",
      title: "Global Crypto (9 Sub-modules)",
      short: "Crypto",
      badge: "-Dcrypto=true",
      keywords: "uuid v4 v7 random bytes sha256 sha512 blake3 hmac aead xchacha20 argon2 password base32 totp hotp jws",
      summary: "Native Zig cryptography: UUID, CSPRNG, hashing, HMAC, AEAD encryption, Argon2id, Base32, TOTP, and JWS.",
      blocks: [
        {
          type: "prose",
          text: "`Crypto` is a top-level native global provided by `z-interpreter` (with compatibility alias `os.crypto === Crypto`). Byte outputs return full ECMA-262 `Uint8Array` instances, so `.toHex()`, `.toBase64()`, and `Crypto.base32.encode(...)` work natively.",
        },
        {
          type: "table",
          headers: ["Sub-module", "Methods (exact signatures)", "Algorithm / Standard"],
          rows: [
            ["Crypto.uuid", "v4(), v7()", "RFC 9562 (random v4, time-ordered v7)"],
            ["Crypto.random", "bytes(n), int(min, max), string(len[, alphabet])", "OS CSPRNG"],
            ["Crypto.hash", "sha256(data), sha512(data), blake3(data)", "Returns Uint8Array (32 / 64 / 32 bytes)"],
            ["Crypto.hmac", "sha256(key, data), sha512(key, data)", "Authenticated HMAC (returns Uint8Array)"],
            ["Crypto.aead", "encrypt(key, plaintext[, aad]), decrypt(key, blob[, aad])", "XChaCha20-Poly1305 (32-byte key, throws on tampering)"],
            ["Crypto.password", "hash(password), verify(phcHash, password)", "Argon2id self-describing PHC string"],
            ["Crypto.base32", "encode(data), decode(encoded)", "RFC 4648 Base32"],
            ["Crypto.totp", "hotp(secret, counter, digits), totp(secret, unixTime, step, digits), totpNow(secret, step, digits), verifyTotp(secret, code, unixTime, step, digits, window)", "RFC 4226 / RFC 6238 (1–9 digits)"],
            ["Crypto.jws", "sign(headerJson, payloadJson, key), verify(token, key)", "Compact JWS with HS256 signature integrity"],
          ],
        },
        {
          type: "code",
          lang: "js",
          code: `// UUID & CSPRNG
const id = Crypto.uuid.v7();
const token = Crypto.random.string(16);

// Hashing + hex/base32 encoding
const digestHex = Crypto.hash.sha256("hello").toHex();
const b3 = Crypto.base32.encode(Crypto.hash.blake3("hello"));

// Authenticated encryption with XChaCha20-Poly1305 (AEAD)
const key = Crypto.random.bytes(32);
const blob = Crypto.aead.encrypt(key, "secret message", "optional-aad");
const plainBytes = Crypto.aead.decrypt(key, blob, "optional-aad");

// Password hashing with Argon2id
const phc = Crypto.password.hash("correct horse battery staple");
const ok = Crypto.password.verify(phc, "correct horse battery staple"); // true

// TOTP (2FA) & JWS (HS256)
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
      title: "YAML, TOML & JSON",
      short: "YAML / TOML / JSON",
      badge: "-Dyaml / -Dtoml",
      keywords: "yaml parse parseAll stringify toml json rawJSON isRawJSON config",
      summary: "Native Zig parsers and serializers for YAML, TOML, and JSON (including ES2025 JSON.rawJSON).",
      blocks: [
        {
          type: "table",
          headers: ["Global", "Methods", "Notes"],
          rows: [
            ["YAML", "YAML.parse(str), YAML.parseAll(str), YAML.stringify(val)", "Supports multi-document streams with parseAll (`---`)."],
            ["TOML", "TOML.parse(str), TOML.stringify(obj)", "Tables, arrays of tables, multiline strings, and native types."],
            ["JSON", "JSON.parse, JSON.stringify, JSON.rawJSON, JSON.isRawJSON", "Includes ES2025 JSON.rawJSON for lossless raw values."],
          ],
        },
        {
          type: "code",
          lang: "js",
          code: `// Load, mutate, and write YAML
const cfg = YAML.parse(os.readFile("config.yaml"));
cfg.features.push("crypto");
os.writeFile("config.yaml", YAML.stringify(cfg));

// TOML round-trip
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
      title: "ParseArgs (4-Tier CLI Parser)",
      short: "ParseArgs",
      badge: "-Dargs=true",
      keywords: "parseargs cli flags subcommands schema builder getopt z-args simple parse run resolve usage choices requires conflicts",
      summary: "Native CLI argument parsing powered by z-args: from POSIX tokenizer up to nested typed subcommand trees with structured error codes.",
      blocks: [
        {
          type: "prose",
          text: "`ParseArgs` is a native class/namespace built into `z-interpreter` on top of `z-args`. It always takes an explicit JS array of strings (pass `os.args` in `z-run`) and exposes four progressive tiers.",
        },
        {
          type: "table",
          headers: ["Tier", "Entry Point", "Best For"],
          rows: [
            ["Tier 1 — Simple", "ParseArgs.simple(argv, specs)", "POSIX/GNU `getopt_long` pull tokenizer; emits tokens and never throws on CLI syntax errors."],
            ["Tier 2 — Builder", "new ParseArgs(banner?).flag(...).option(...).parse(argv)", "Fluent builder with `.requires()`, `.conflicts()`, `.stopAtPositional()`, and `.usage()`."],
            ["Tier 3 — Schema", "ParseArgs.parse(argv, schema) / ParseArgs.usage(schema)", "Typed declarative schema (`boolean`, `string`, `int`, `number`, `enum` with `choices`, `--no-*`, `multiple`, `rest`)."],
            ["Tier 4 — Commands", "ParseArgs.run(argv, tree) / resolve / commandUsage", "Nested subcommand trees (`git`/`docker` style), aliases, per-command Tier 3 auto-parsing, and hierarchical help."],
          ],
        },
        {
          type: "heading",
          text: "Tier 1 — POSIX Tokenizer (ParseArgs.simple)",
        },
        {
          type: "prose",
          text: "Drains `argv` into tagged token objects (`flag`, `option`, `positional`, `unknownOption`, `missingValue`, `unexpectedValue`). Supports short flag clustering (`-vo out.txt`), `--` option termination, and bare `'-'` as a positional.",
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
          text: "Tier 2 — Fluent Builder (new ParseArgs)",
        },
        {
          type: "prose",
          text: "Stateful chainable builder. When both `short` and `long` are omitted, `--kebab-case` is derived automatically from the name (`dryRun` → `--dry-run`). Supports `.requires()` and `.conflicts()` constraints.",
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
          text: "Tier 3 — Typed Declarative Schema (ParseArgs.parse)",
        },
        {
          type: "prose",
          text: "Validates and converts types (`boolean`, `string`, `int`, `number`, `enum` via `choices`), automatically supports `--no-<flag>` negation for booleans, repeatable options (`multiple: true`), and named positionals + `rest: true`.",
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
          text: "Tier 4 — Subcommand Trees (ParseArgs.run / resolve / commandUsage)",
        },
        {
          type: "prose",
          text: "Routes nested subcommands (up to 64 levels deep), supports aliases, automatically runs Tier 3 parsing for the matched node, and invokes `action(ctx)` with `ctx.path`, `ctx.values`, `ctx.positionals`, and `ctx.usage`.",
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
          text: "Structured Error Codes (e.code)",
        },
        {
          type: "table",
          headers: ["e.code", "Tiers", "When thrown"],
          rows: [
            ["UNKNOWN_OPTION", "2, 3, 4", "Unrecognized `-x` or `--foo` flag."],
            ["MISSING_VALUE", "2, 3, 4", "Value option at the end of `argv` with no argument."],
            ["UNEXPECTED_VALUE", "2, 3, 4", "`--flag=value` supplied to a boolean flag."],
            ["INVALID_VALUE", "3, 4", "Value failed `int`, `number`/`float`, or `enum` (`choices`) validation."],
            ["MISSING_REQUIRED_FLAG", "3, 4", "Flag with `required: true` was omitted."],
            ["MISSING_REQUIRED_POSITIONAL", "3, 4", "Positional with `required: true` was omitted."],
            ["TOO_MANY_POSITIONALS", "3, 4", "Extra positional supplied when schema has no `rest: true` tail."],
            ["MISSING_REQUIREMENT", "2, 3, 4", "Missing option required by `.requires()` / `requires`."],
            ["CONFLICTING_OPTIONS", "2, 3, 4", "Mutually exclusive options (`.conflicts()`) were both supplied."],
            ["MISSING_SUBCOMMAND", "4", "Resolved command node has no callable `action`."],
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
          title: "Using -- with z-run vs standalone binaries",
          text: "When running `z-run deploy.js -- -v -p 3000 prod`, `--` tells z-run that `-v` belongs to your script rather than `z-run --version`. In standalone binaries built with `z-run compile`, every argument passes straight into `os.args` without needing `--`.",
        },
      ],
    },

    // 11. VOCA
    {
      id: "voca",
      group: "stdlib",
      title: "Voca (68 String Utilities)",
      short: "Voca",
      badge: "-Dvoca=true",
      keywords: "voca string slugify camelCase kebabCase sprintf chain escape strip",
      summary: "voca.js-compatible string library written in Zig: 68 utilities across 10 chapters plus fluent chaining.",
      blocks: [
        {
          type: "prose",
          text: "`Voca` exposes all 68 utilities across the 10 `voca.js` chapters (`Case`, `Chop`, `Count`, `Escape`, `Format`, `Index`, `Manipulate`, `Query`, `Split`, `Strip`), plus `Voca.version` and fluent chaining via `Voca.chain(str)...value()`.",
        },
        {
          type: "code",
          lang: "js",
          code: `Voca.slugify("Café del Mar!");                           // "cafe-del-mar"
Voca.camelCase("bird flight");                           // "birdFlight"
Voca.kebabCase("HelloWorldJS");                          // "hello-world-js"
Voca.sprintf("%s has %d apples (%.1f kg)", "Ana", 3, 0.5);
// "Ana has 3 apples (0.5 kg)"

Voca.countWhere("hello123!", (c) => Voca.isAlpha(c));    // 5
Voca.escapeHtml("<b>Hello</b>");                         // "&lt;b&gt;Hello&lt;/b&gt;"

// Fluent chaining
const out = Voca.chain("  Hello World in Zig!  ")
  .trim()
  .slugify()
  .value(); // "hello-world-in-zig"`,
        },
      ],
    },

    // 12. ECMASCRIPT 2025 & TEMPORAL
    {
      id: "ecmascript",
      group: "engine",
      title: "ECMAScript 2025 & Temporal",
      short: "ES2025 & Temporal",
      badge: "100% Test262",
      keywords: "temporal regexp iterator using disposable uint8array base64 hex proxy shadowrealm decorators tco atomics",
      summary: "Full modern language coverage: 45,639 / 45,639 Test262 executed tests passing, including Temporal and RegExp /v.",
      blocks: [
        {
          type: "table",
          headers: ["Standard Area", "Status", "Highlights"],
          rows: [
            ["test/language (28/28 areas)", "100.0%", "Classes, private fields/methods, Stage 3 Decorators, `using`/`await using`, Proper Tail Calls (TCO), generators/async generators."],
            ["Temporal (4,611 / 4,611)", "100.0%", "`PlainDate`, `PlainTime`, `PlainDateTime`, `PlainYearMonth`, `PlainMonthDay`, `Instant`, `Duration`, `ZonedDateTime`."],
            ["RegExp (1,878 / 1,878)", "100.0%", "`z-regex v1.0.0` with `/u` and `/v` flags (set operations `--`/`&&`, `\\p{...}`, variable lookbehind, `iv` case-folding)."],
            ["ES2025 Built-ins", "100.0%", "Iterator helpers (`.map`, `.filter`, `.take`, `.toArray`), `DisposableStack`, `Uint8Array` Base64/Hex, `ResizableArrayBuffer`, `ImmutableArrayBuffer`, `ShadowRealm`, `Proxy`, `Atomics.waitAsync`."],
          ],
        },
        {
          type: "code",
          lang: "js",
          code: `// Native Temporal (100% Test262)
const today = Temporal.PlainDate.from("2026-12-10");
const due = today.add({ days: 14 });
console.log(due.toString()); // 2026-12-24

// RegExp /v (Unicode set notation)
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
      title: "Native Zig Extensions (Zero-FFI)",
      short: "Zig Extensions",
      badge: "Zero-FFI",
      keywords: "zig native extension defineGlobal ffi benchmark fibonacci bun node uint8array buffer gcNewString gcNewTypedArray hot path",
      summary: "Write your application in JavaScript or TypeScript, accelerate only the hot paths in Zig, and get 100% pure Zig speed with zero FFI or transpiler.",
      blocks: [
        {
          type: "prose",
          text: "The biggest differentiator of `z-run` + `z-interpreter` is its direct native boundary: instead of transpiling an entire JS codebase to Zig or paying C-ABI FFI marshaling, you write application logic in JavaScript/TypeScript and move only CPU-critical loops (*hot paths*) into LLVM-compiled Zig functions inside the exact same binary.",
        },
        {
          type: "cards",
          items: [
            { title: "Zero-FFI boundary (~30–80 ns)", desc: "No `dlopen`, no C-ABI wrappers, no struct copying. Returning a number (`JSValue.fromNumber`) is a stack NaN-box with 0 heap allocations." },
            { title: "First-class JS values", desc: "Strings, objects, arrays, and `Uint8Array`s created via `interp.gcNew*` inherit their full JS prototypes: `hello(\"john\").split(\":\")` works natively." },
            { title: "Idiomatic errors (try/catch)", desc: "`interp.throwError(.type_error, ...)` and `.range_error` throw real JS exceptions catchable with `try / catch`." },
            { title: "Better than a transpiler", desc: "Keep 100% dynamic ECMAScript 2025 semantics across your app while accelerating only the functions that crunch numbers or large buffers." },
          ],
        },
        {
          type: "heading",
          text: "Native function signature & GC-safe constructors",
        },
        {
          type: "prose",
          text: "Every native host function registered in `z-interpreter` uses the exact same Zig signature: `fn(ctx: *anyopaque, allocator: Allocator, this_value: JSValue, args: []const JSValue) anyerror!JSValue`.",
        },
        {
          type: "table",
          headers: ["Zig API", "JS Return Type", "Recommended use"],
          rows: [
            ["JSValue.fromNumber(f64)", "number", "Stack NaN-box (0 allocs). Ideal for numeric results."],
            ["JSValue.fromBool(bool)", "boolean", "Immediate value, no heap."],
            ["interp.gcNewString(slice)", "string", "GC-tracked string with full `String.prototype` methods."],
            ["interp.gcNewObject() / gcNewArray()", "Object / Array", "JS containers automatically traced by the GC."],
            ["interp.gcNewArrayBuffer(len)", "ArrayBuffer", "GC-owned binary buffer (`ab.asArrayBuffer().value.bytes`)."],
            ["interp.gcNewTypedArray(ab, off, len, .u8)", "Uint8Array", "Typed view with `.toHex()`, `.toBase64()`, and native indexing."],
            ["interp.throwError(.type_error, fmt, args)", "throw TypeError", "Throws catchable `TypeError`, `RangeError`, `SyntaxError`, or `Error`."],
          ],
        },
        {
          type: "heading",
          text: "Example 1: Global function returning a first-class JS string",
        },
        {
          type: "prose",
          text: "Validate arguments, use `allocator` strictly as temporary scratch memory freed with `defer`, and return a GC-tracked JS string via `interp.gcNewString`:",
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

    // GC-tracked JS string: .split(), .toUpperCase(), etc. work natively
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
          code: `// Behaves like any built-in function from JavaScript
const parts = hello("john").split(":"); // ["hello", "john"]
console.log(parts[0].toUpperCase(), parts[1]);`,
        },
        {
          type: "heading",
          text: "Example 2: Accelerating a numeric hot path (sumSquares)",
        },
        {
          type: "prose",
          text: "For tight numeric loops, all computation runs in LLVM-optimized Zig machine code (`ReleaseFast`) and returns across the boundary with zero heap allocation:",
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
          text: "Example 3 (Advanced): Zero-Copy binary processing with Uint8Array",
        },
        {
          type: "prose",
          text: "The real production pattern (hashing, compression, binary parsing, image/audio buffers): JavaScript prepares a `Uint8Array`, Zig reads the underlying `ArrayBuffer` slice directly with zero input copies, and optionally returns a fresh GC-tracked `Uint8Array`.",
        },
        {
          type: "code",
          lang: "zig",
          code: `/// Extracts the byte slice of a Uint8Array after checking detached/bounds state.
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

/// Allocates a new GC-tracked Uint8Array (official z-interpreter pattern).
fn bytesToUint8Array(interp: *Interpreter, bytes: []const u8) !JSValue {
    const buf_val = try interp.gcNewArrayBuffer(bytes.len);
    errdefer buf_val.deinit();
    @memcpy(buf_val.asArrayBuffer().value.bytes, bytes);
    return interp.gcNewTypedArray(buf_val, 0, bytes.len, .u8);
}

/// xorChecksum(u8array) -> number (zero-copy scan)
fn xorChecksumNative(ctx: *anyopaque, _: Allocator, _: JSValue, args: []const JSValue) anyerror!JSValue {
    const interp: *Interpreter = @ptrCast(@alignCast(ctx));
    const input = try bytesFromUint8Array(interp, if (args.len > 0) args[0] else JSValue.UNDEFINED);
    var acc: u8 = 0;
    for (input) |b| acc ^= b;
    return JSValue.fromNumber(@floatFromInt(acc));
}

/// reverseBytes(u8array) -> Uint8Array (writes straight into GC ArrayBuffer, 0 intermediate copies)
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
          code: `// Idiomatic usage from JavaScript
const payload = new Uint8Array([0xde, 0xad, 0xbe, 0xef]);
const sum = xorChecksum(payload);        // pure Zig scan speed
const rev = reverseBytes(payload);       // returns a real Uint8Array
console.log(sum, rev.toHex());           // 206 "efbeadde"`,
        },
        {
          type: "heading",
          text: "Measured Benchmarks (Linux x86_64, ReleaseFast)",
        },
        {
          type: "prose",
          text: "Binary & numeric workloads (`examples/native_advanced`, median of 7 runs): `sumSquares(10M)`, `xorChecksum(10 MB)`, and `reverseBytes(1 MB)`:",
        },
        {
          type: "table",
          headers: ["Runtime", "sumSq(10M)", "xor(10MB)", "rev(1MB)"],
          rows: [
            ["pure-zig (ReleaseFast)", "0.000 ms*", "2.750 ms", "0.277 ms"],
            ["z-run + native (Zig)", "0.000 ms*", "2.580 ms", "0.754 ms"],
            ["bun (pure JS)", "11.415 ms", "3.244 ms", "0.793 ms"],
            ["node (pure JS)", "19.027 ms", "6.422 ms", "1.212 ms"],
          ],
        },
        {
          type: "prose",
          text: "Recursive Fibonacci (`examples/native_fib`, 29,860,703 recursive calls in `fib(35)`):",
        },
        {
          type: "table",
          headers: ["Runtime / Implementation", "5 × fib(30)", "fib(35)", "Vs pure-zig"],
          rows: [
            ["pure-zig (ReleaseFast, no JS)", "10.795 ms", "24.074 ms", "1.00× (baseline)"],
            ["z-run + fibZig() (JS calling Zig global)", "10.554 ms", "24.004 ms", "1.00× (identical)"],
            ["bun (pure JS)", "28.196 ms", "63.630 ms", "2.64× slower"],
            ["z-run (pure JS, Bytecode VM)", "29.000 ms", "65.000 ms", "2.70× slower"],
            ["node v26.5 (pure JS, V8)", "43.884 ms", "96.948 ms", "4.03× slower"],
          ],
        },
        {
          type: "code",
          lang: "bash",
          code: `# Reproduce both official benchmarks on your own machine
cd ~/z-run
zig build example-advanced -Doptimize=ReleaseFast && bash examples/native_advanced/run.sh
zig build example-fib -Doptimize=ReleaseFast && bash examples/native_fib/run.sh`,
        },
        {
          type: "callout",
          kind: "tip",
          title: "Memory & GC checklist for native extensions",
          text: "1) Always create JS return values with `interp.gcNew*` (never raw `JSValue.newArrayBuffer`/`newString` on `allocator`, or the GC cannot trace them). 2) Use the `allocator` parameter only for temporary scratch buffers and free them with `defer`. 3) Always check `isDetached()` and `isOutOfBounds()` before reading a `TypedArray`. 4) For constructable native classes with `new` and private `\\x00` slots, see `z-interpreter/docs/NATIVE_EXTENSIONS.md`.",
        },
        {
          type: "callout",
          kind: "info",
          title: "Want ~2–3 s builds instead of recompiling the entire engine?",
          text: "See the **Precompiled SDK (`libzrun`)** section right below: link only your `main.zig` against `libzrun.a` (static, default) or `libzrun.so` (dynamic) with zero imports of `z-interpreter` internals and 0% runtime overhead.",
        },
      ],
    },

    {
      id: "sdk",
      group: "engine",
      title: "Precompiled SDK (libzrun)",
      short: "Precompiled SDK (libzrun)",
      badge: "C-ABI · 3 s",
      summary: "Build native Zig, C, C++, or Rust extensions in ~2–3 seconds by linking against precompiled libzrun.a (default, 7 targets) or libzrun.so with 0% performance loss.",
      blocks: [
        {
          type: "prose",
          text: "Compiling all of `z-run` from scratch in `ReleaseFast` takes ~45 seconds because LLVM optimizes the entire ECMAScript engine (`z-interpreter`, `z-regex`, `z-temporal`, `z-ts`, `z-crypto`). For fast iteration when writing native extensions, `z-run` ships the precompiled engine as **`libzrun.a`** (static, default) or **`libzrun.so`** (dynamic), paired with the idiomatic Zig wrapper **`sdk/zrun_sdk.zig`** and C11 header **`include/zrun.h`**.",
        },
        {
          type: "heading",
          text: "The 3 Linking Modes",
        },
        {
          type: "table",
          headers: ["Mode", "Artifact", "Cold ReleaseFast", "Dependencies", "Best For"],
          rows: [
            ["static (default)", "libzrun.a (7.6 MB)", "3.01 s", "None (zero libc)", "Production & distribution: standalone binary on Linux, macOS, and FreeBSD."],
            ["dynamic", "libzrun.so / .dylib (6.3 MB)", "2.41 s", "libc + rpath", "Ultra-fast local iteration or multiple binaries sharing one engine."],
            ["source", "zig build example-*", "~45 s", "Zig toolchain + source tree", "Modifying engine internals or bypassing the C-ABI boundary."],
          ],
        },
        {
          type: "callout",
          kind: "info",
          title: "Cross-platform static archives (including macOS)",
          text: "On **Linux, macOS, and FreeBSD**, static libraries all use the standard `.a` archive format (`libzrun.a`). Because the static `libzrun.a` build has zero `libc` dependency, every release ships precompiled `libzrun-<target>.tar.gz` bundles for all **7 architectures** (Linux musl x64/ARM64/RISC-V, macOS Apple Silicon/Intel, and FreeBSD x64/ARM64). Only dynamic libraries differ by OS (`.so` on Linux/FreeBSD, `.dylib` on macOS) and are built locally.",
        },
        {
          type: "heading",
          text: "Quickstart (Recommended): z-run sdk init & z-run sdk build run",
        },
        {
          type: "prose",
          text: "As of `v0.1.35`, you do not need to run `curl`, `tar`, or `zig build-exe` by hand. `z-run sdk init` auto-detects your OS/architecture, downloads `libzrun.a` with SHA256 verification, and scaffolds `zrun.toml`, `main.zig`, `app.js`, and `.gitignore` ready to build in ~3 seconds:",
        },
        {
          type: "code",
          lang: "bash",
          code: `mkdir my-zrun-app && cd my-zrun-app
z-run sdk init my-app       # pass --ts to scaffold app.ts instead
z-run sdk build run         # builds ./my-app (~3 s) and runs it`,
        },
        {
          type: "prose",
          text: "The generated **`zrun.toml`** controls the binary name, optimization mode, linkage (`static` or `dynamic`), and every toggleable JS feature:",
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
yaml = true              # Global YAML (set false to disable)
toml = true              # Global TOML
crypto = true            # Global Crypto & os.crypto
args = true              # Global ParseArgs & os.argsParser
voca = true              # Global Voca
os = true                # Global os (readFile, writeFile, args, exit)`,
        },
        {
          type: "callout",
          kind: "warning",
          title: "Design Note: [features] in zrun.toml vs. binary size",
          text: "The precompiled `libzrun.a` downloaded by `z-run sdk init` ships with **all** modules compiled in so your project links in ~3 s. By design, setting `yaml = false` or `voca = false` in `zrun.toml` **disables those globals at runtime** (`typeof YAML === \"undefined\"`, useful for sandboxing/restricting the JS surface), but **does not shrink the binary size (~6.4 MB)** because the code is already inside the prebuilt `.a`. If you also want to **reduce the physical binary size**, build a trimmed `libzrun.a` once from source (`zig build lib -Doptimize=ReleaseFast -Dyaml=false -Dvoca=false -Dtoml=false`) and replace `zrun-sdk/lib/libzrun.a`.",
        },
        {
          type: "table",
          headers: ["Command", "What it does"],
          rows: [
            ["z-run sdk init [name]", "Scaffolds `zrun.toml`, `main.zig`, `app.js` (or `app.ts` with `--ts`), `.gitignore`, and downloads `libzrun.a` with SHA256 verification."],
            ["z-run sdk build", "Reads `zrun.toml`, generates `zrun-sdk/config.zig`, auto-fetches `libzrun.a` if missing (great after `git clone`), and compiles `./<app.name>`."],
            ["z-run sdk build run", "Compiles `./<app.name>` and executes it immediately (alias: `z-run sdk run`)."],
            ["z-run sdk update", "Updates `zrun-sdk/` to the latest release (or `--version <tag>`)."],
          ],
        },
        {
          type: "heading",
          text: "Manual Step-by-Step Guide (without z-run sdk CLI)",
        },
        {
          type: "prose",
          text: "You do **not** need to clone `z-run` or `z-interpreter`. You only need **Zig 0.17.0** installed and these 4 literal steps. At the end, your project folder will look like this:",
        },
        {
          type: "code",
          lang: "bash",
          code: `my-zrun-app/
├── main.zig          # Your native Zig function (fibZig) + engine bootstrap
├── app.js            # Your JS (or app.ts) script calling fibZig(35)
├── build.zig         # Optional: to build & run with \`zig build run\`
└── zrun-sdk/         # Extracted from the official Release (2.4–2.8 MB)
    ├── lib/libzrun.a
    ├── sdk/zrun_sdk.zig
    └── include/zrun.h`,
        },
        {
          type: "prose",
          text: "**Step 1 — Create the folder and download the SDK for your OS/CPU:**",
        },
        {
          type: "code",
          lang: "bash",
          code: `mkdir my-zrun-app && cd my-zrun-app

# Pick the archive matching your machine:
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
          text: "**Step 2 — Create `app.js`** (or `app.ts`; `evalFile` auto-detects TypeScript by file extension):",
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
          text: "**Step 3 — Create `main.zig`** registering `fibZig` and running `app.js` via `engine.evalFile`:",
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

// IMPORTANT: every native SDK callback must use \`callconv(.c)\`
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
          text: "**Step 4 — Compile and run (~3 seconds in ReleaseFast):** use either a single `zig build-exe` command **or** a standard `build.zig`.",
        },
        {
          type: "code",
          lang: "bash",
          code: `# Option A: single command (no build.zig required)
zig build-exe -OReleaseFast -fstrip \\
  --dep zrun_sdk -Mroot=main.zig -Mzrun_sdk=zrun-sdk/sdk/zrun_sdk.zig \\
  zrun-sdk/lib/libzrun.a -femit-bin=./my-app

./my-app
# Expected output:
# {
#   result: 9227465,
#   elapsedMs: 24,
# }`,
        },
        {
          type: "code",
          lang: "zig",
          code: `// Option B (optional): build.zig to build & run with \`zig build run -Doptimize=ReleaseFast\`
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
          title: "Common gotchas when getting started",
          text: "1) **Path to `zrun_sdk.zig`**: extracting the tarball into `zrun-sdk/` places the wrapper at `zrun-sdk/sdk/zrun_sdk.zig` and the archive at `zrun-sdk/lib/libzrun.a`. 2) **`callconv(.c)` is required**: every callback passed to `engine.defineFn` must declare `callconv(.c)`. 3) **Match your target**: download the `libzrun-<target>.tar.gz` matching your OS and CPU (Linux uses `*-linux-musl`; Apple Silicon macOS uses `aarch64-macos`).",
        },
        {
          type: "heading",
          text: "Building the SDK Locally (.a and .so)",
        },
        {
          type: "code",
          lang: "bash",
          code: `cd ~/z-run
zig build lib -Doptimize=ReleaseFast                   # default: zig-out/lib/libzrun.a (7.6 MB, zero libc)
zig build lib -Dlinkage=dynamic -Doptimize=ReleaseFast # dynamic only: zig-out/lib/libzrun.so (6.3 MB)
zig build lib -Dlinkage=both -Doptimize=ReleaseFast    # both: .a + .so + sdk/ + include/`,
        },
        {
          type: "heading",
          text: "Zig Example Using sdk/zrun_sdk.zig",
        },
        {
          type: "prose",
          text: "Your extension imports only `std` and `zrun_sdk` (zero imports of `z-interpreter`, `z-value`, or `z-regex`). Every `zrun.Value` travels in a single 64-bit register (the raw `JSValue` NaN-box), so crossing the C-ABI boundary adds virtually zero overhead:",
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
          code: `# 1. Static link against libzrun.a (default, ~3.0 s, 100% standalone binary)
zig build-exe -OReleaseFast -fstrip \\
  --dep zrun_sdk -Mroot=main.zig -Mzrun_sdk=zrun-sdk/sdk/zrun_sdk.zig \\
  zrun-sdk/lib/libzrun.a -femit-bin=./my-app

# 2. Dynamic link against libzrun.so (~2.4 s, requires -lc and -rpath)
zig build-exe -OReleaseFast -fstrip -lc \\
  --dep zrun_sdk -Mroot=main.zig -Mzrun_sdk=zig-out/sdk/zrun_sdk.zig \\
  zig-out/lib/libzrun.so -rpath zig-out/lib -femit-bin=./my-app-dyn

# 3. Official benchmark included in the repo (static | dynamic | both | source | all)
bash examples/sdk_fast_build/bench_build.sh both`,
        },
        {
          type: "heading",
          text: "C-ABI Reference (include/zrun.h) — C, C++, and Rust",
        },
        {
          type: "prose",
          text: "The `include/zrun.h` header exposes the same 22 `extern \"C\"` functions so you can embed `z-run` from C, C++, or Rust (`bindgen` / `extern \"C\"`):",
        },
        {
          type: "table",
          headers: ["Group", "Functions in include/zrun.h"],
          rows: [
            ["Lifecycle", "`zrun_create`, `zrun_destroy`, `zrun_eval(engine, ptr, len, is_ts)`, `zrun_eval_file`"],
            ["Host functions", "`zrun_define_fn(engine, name, len, arity, fn_ptr, user_ctx)`"],
            ["Immediate values", "`zrun_val_undefined`, `zrun_val_null`, `zrun_val_bool`, `zrun_val_number`, `zrun_val_is_number`, `zrun_val_as_number`, `zrun_val_is_bool`, `zrun_val_as_bool`, `zrun_val_is_string`"],
            ["Strings & Uint8Array", "`zrun_string_slice`, `zrun_new_string`, `zrun_uint8array_slice` (zero-copy), `zrun_new_uint8array` (GC-safe)"],
            ["JS Exceptions", "`zrun_throw_type_error`, `zrun_throw_range_error`, `zrun_throw_error`"],
          ],
        },
        {
          type: "code",
          lang: "bash",
          code: `# Minimal C example linking against libzrun.a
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
          title: "SDK Roadmap: nested JS objects and arrays",
          text: "Today the C-ABI covers primitives (`number`, `bool`, `string`), zero-copy `Uint8Array`, and JS exceptions. If you need to return nested structures like `parseMyFormat()` (similar to `YAML.parse` or `TOML.parse`), you can currently return a JSON string and parse it in JS via `JSON.parse(...)`, or use direct Zig embedding (**Zig Extensions** section). **Planned for the SDK:** we intend to expose `zrun_new_object`, `zrun_set_prop`, `zrun_new_array`, and `zrun_array_push` in `include/zrun.h` and `zrun_sdk.zig` so extensions can build nested JS objects and arrays directly against `libzrun.a` with ~3 s builds.",
        },
        {
          type: "heading",
          text: "Measured Benchmarks (Linux x86_64, ReleaseFast)",
        },
        {
          type: "table",
          headers: ["Mode / Runtime", "Cold Compile", "sumSq(10M)", "xor(10MB)", "rev(1MB)"],
          rows: [
            ["pure-zig (baseline)", "—", "0.000 ms", "2.750 ms", "0.277 ms"],
            ["sdk + libzrun.a (static, 7.6 MB)", "3.01 s", "0.000 ms", "2.776 ms", "0.534 ms"],
            ["sdk + libzrun.so (dynamic, 6.3 MB)", "2.41 s", "0.001 ms", "2.760 ms", "0.550 ms"],
            ["z-run + native (from source)", "~45 s", "0.000 ms", "2.580 ms", "0.754 ms"],
            ["bun (pure JS)", "—", "11.415 ms", "3.244 ms", "0.793 ms"],
            ["node (pure JS)", "—", "19.027 ms", "6.422 ms", "1.212 ms"],
          ],
        },
      ],
    },
  ],
};
