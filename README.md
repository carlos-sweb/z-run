# Z-Run

[![Zig Version](https://img.shields.io/badge/zig-0.17-orange.svg)](https://ziglang.org/)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)
[![Official Documentation](https://img.shields.io/badge/docs-official%20site-F5A623.svg)](https://carlos-sweb.github.io/z-run/#!/en/docs)

> **Official Documentation:** [carlos-sweb.github.io/z-run](https://carlos-sweb.github.io/z-run/#!/en/docs) — Quick install (`curl -fsSL https://carlos-sweb.github.io/z-run/install.sh | bash`), CLI & API reference, and prebuilt binaries.

A **minimal script runtime** for the [z-*](https://github.com/carlos-sweb) ECMAScript engine — the first repo that makes the engine usable *outside* its own test suites. Runs a script file with real stdout, script arguments, and synchronous file I/O:

```bash
z-run script.js data.json --verbose
```

## Design: the QuickJS cut

The split copies QuickJS's engine/runtime boundary deliberately: [z-interpreter](https://github.com/carlos-sweb/z-interpreter) (the engine) knows nothing about files or processes — its host boundary is `Interpreter.defineGlobal` and `Interpreter.setModuleLoader`. Everything OS-flavored lives here, installed as an `os` global (like `console`/`Math`), while user files can use standard relative ES Module `import`/`export`:

- **`os.readFile(path)`** → string. Failures are *catchable JS errors* naming the path (`try { os.readFile(p) } catch (e) { ... }`).
- **`os.writeFile(path, contents)`** — create/truncate + write.
- **`os.args`** — script arguments (everything after the script path) as an array of strings.
- **`os.exit(code)`**.

File I/O is **synchronous**, exactly like quickjs-libc's `os` module — for the scripts a runtime like this exists to run, that's the 90% case, and it needs nothing from the async machinery. The CLI: reads the script, installs `os`, runs, flushes stdout **before** reporting any error (output emitted before a crash lands in order), and exits 0 on success / 1 on usage, parse errors, or uncaught exceptions (`Uncaught TypeError: ...` on stderr, Node-style).

All file access goes through this Zig's `std.Io` interface (the `main(init: std.process.Init)` convention supplies the blocking `Threaded` implementation) — so when async file I/O arrives, the same seam can host an evented backend without touching the bindings' shape.

## What deliberately isn't here (yet)

Per the project's async/runtime design:

- **Async fs & `setReadHandler`-style fd callbacks** (non-blocking stdin/pipes/sockets, thread-pool file I/O). Promises, `async`/`await`, Top-Level `await`, microtask draining, and `setTimeout`/`clearTimeout` **are** implemented in the engine and run automatically via `interp.runEventLoop()`.
- **Bare specifier resolution** (`import 'lodash'` / `node_modules`). ES Modules **are** implemented (`interp.runModule` / `--module`), including dynamic `import()`, Top-Level `await`, import attributes (`with { type: 'json' | 'text' | 'bytes' }`), `import defer`, and `import source`, resolving **relative** specifiers (`./x.js`, `../y.js`) against each file's directory via `std.Io`. `os` stays a global.
- **Full readline REPL** — the REPL persists bindings line to line, but still lacks multi-line continuation (`...`), Ctrl+C handling, and line editing/history.
- **Windows** — POSIX only, like the rest of the ecosystem.

## Usage

Requires **Zig 0.17.0** (`mise install` uses the included toolchain pin).
Dependencies are downloaded automatically from pinned GitHub releases with
verified package hashes; sibling checkouts are not required. `z-run v0.1.31`
pins `z-interpreter v0.4.45` (with `z-temporal v0.2.9`, `z-regex v1.0.0`,
`z-yaml v0.3.3`, `z-toml v0.3.3`, `z-voca v0.2.3`, `z-crypto v0.1.0`,
`z-uuid 1.0.0`, `z-lexer v0.1.9`, `z-parser v0.1.16`, `z-statements v0.2.17`,
`z-functions v0.2.17`), `z-value v0.1.16`, `z-json v0.2.3`, `z-args v0.2.0`,
and `z-ts v0.5.0`.

```bash
zig build install          # produces zig-out/bin/z-run
zig build test             # library-level tests (real files on a tmp dir)
```

```bash
z-run count-words.js notes.txt       # run a file (auto-detects ES Module / Script)
z-run app.ts                         # run a TypeScript file directly (z-ts: strip + enum/param-props/namespace)
z-run --ts-strip-only app.ts         # strict Node strip-only mode (reject enum/namespace/param-props)
z-run --ts -e "const x: number = 42; console.log(x)" # eval TypeScript directly
z-run --script legacy.js             # force classic Script goal symbol
z-run --module app.js                # force strict ES Module goal symbol
z-run --preload setup.js app.js      # evaluate setup.js as a script before app.js
z-run --engine=bytecode app.js       # execution engine: bytecode (default), ast, or tree
z-run --disasm -e "1 + 2"            # print bytecode disassembly before execution
z-run                                # REPL (bindings persist line to line)
z-run -e "1 + 1" -p                  # eval a code string and print the result
z-run -e "console.log('hi')"         # eval without printing (Node's -e behavior)
z-run -v                             # print the version
z-run -h                             # usage/help
z-run script.js -- --foo             # `--` ends flag parsing; --foo lands in os.args
z-run compile app.ts -o app          # bake a .js or .ts script into a standalone binary -- see "Standalone binaries" below
```

The whole engine is available to scripts: ES2015–ES2025 core language (100% of Test262 `test/language/` including classes, private fields/methods, Stage 3 decorators, ES Modules, Top-Level `await`, dynamic `import()`, `import attributes`/`bytes`/`defer`/`source`, `using`/`await using`, Proper Tail Calls, generators/async generators), built-ins (`Temporal` 100%, `Atomics.waitAsync` + multi-threaded agents, `Proxy`, `ShadowRealm`, `ResizableArrayBuffer`/`ImmutableArrayBuffer`, `Iterator` helpers, `JSON.rawJSON`, `Uint8Array` Base64/Hex, `DisposableStack`), Bytecode VM + Baseline/OSR JIT.

## Release notes

### v0.1.23

- Bump `z-interpreter` to **v0.4.42** (`ee4ec8d`) with **`z-regex` v0.9.7**: full backward lookbehind under `u`/`v`, lookarounds nested inside variable-length lookbehinds, and `-` as a class range endpoint outside `v` (`[a--z]` is a `SyntaxError`).
- `z-run -v` now reports the real version (it was stuck at `0.1.12`).
- **Test262**: **45,639 / 45,639 PASS (100.000%)**, **0 FAIL**, **0 CRASH**, **0 TIMEOUT**, **1,742 SKIP** — **every one of the 92 Test262 areas at 100.0%**.

### v0.1.22

- Bump `z-interpreter` to **v0.4.41** (`074e9bd`): ES2015 Proper Tail Calls (TCO) in both the Bytecode VM (`.tail_call`/`.tail_call_global` in-place frame reuse) and the tree-walker trampoline.
- **Test262**: 45,636 / 45,639 PASS (99.993%), 3 FAIL (`z-regex v0.9.6`), 0 CRASH, 0 TIMEOUT — 100.0% across all 28/28 `test/language/` areas.

### v0.1.16 – v0.1.21

- **v0.1.21** (`z-interpreter v0.4.40`): TC39 Stage 3 Decorators (`@` class and element decorators) + `break`/`continue` support in top-level script Bytecode VM (`45,606 PASS / 99.93%`).
- **v0.1.20** (`z-interpreter v0.4.39`): Unicode 15.1.0 `Other_ID_Continue` (`U+30FB`, `U+FF65`), `UpdateExpression **`, ``new tag`tpl` ``, `async [no LT] function`, BigInt keys in object patterns, division after function/class expressions, `#x in <non-object>` `TypeError` (`45,592 PASS / 99.90%`).
- **v0.1.19** (`z-interpreter v0.4.38`): static import attributes (`json`/`text`/`bytes`), `import defer` / `import.defer()`, `import source` / `import.source()`, `%AbstractModuleSource%` (`45,580 PASS / 99.87%`).
- **v0.1.18** (`z-interpreter v0.4.37`): Top-Level `await` across cyclic async module graphs (`45,310 PASS / 99.28%`).
- **v0.1.17** (`z-interpreter v0.4.36`): dynamic `import(specifier, options)` + ES2025 `with` attributes (`45,059 PASS / 98.73%`).
- **v0.1.16** (`z-interpreter v0.4.35`): `--preload`, `--module`, `--script` CLI flags and ES Modules Core (`44,603 PASS / 97.73%`).

## Test262 measurement — 2026-12-09

Current measurement: **z-interpreter v0.4.42 (`ee4ec8d`)**, **z-run v0.1.23 (`66ea4ab`)**, **z-regex v0.9.7**, Zig **0.17.0**, ReleaseFast.

| Result | Count |
|---|---:|
| PASS | 45,639 |
| FAIL | 0 |
| TIMEOUT | 0 |
| CRASH | 0 |
| SKIP | 1,742 |
| **Total** | **47,381** |
| **Executed** | **45,639** |

Pass rate: **100.000% of executed tests** (see [z-test262/REPORT.md](https://github.com/carlos-sweb/z-test262/blob/master/REPORT.md)): **28/28 `test/language/` areas** and **64/64 `test/built-ins/` areas at 100.0%** (including `RegExp` 1,878/1,878 and `Temporal` 4,611/4,611). Zero FAIL, zero CRASH, zero TIMEOUT.

Measurement: `z-test262/runner.py`, scope `test/language test/built-ins`, 3 workers, 5-second timeout, and a 2 GiB per-process address-space limit.
Test262 checkout: `9e61c12835c5e4a3bdba93850427e6742c4f64c4`.
`noStrict` tests (1,742) are skipped because the engine is always-strict by design. Full breakdown and progression history live in [z-test262](https://github.com/carlos-sweb/z-test262).

## Examples

**REPL** — a persistent session; bindings from one line are visible on the next (same `Interpreter`, its `script_env` is created once and reused), and a thrown exception doesn't end the session:

```
$ z-run
> 1 + 1
2
> let x = 5; x * 2
10
> throw new Error('boom')
Uncaught Error: boom
> x + 1
6
> ^D
$
```

**One-off eval** (`-e`/`--eval`, `-p`/`--print`):

```bash
z-run -e "console.log('hi')"              # hi              (like Node, -e alone doesn't auto-print)
z-run -e "1 + 1" -p                       # 2
z-run -e "[1, 2, 3].map(x => x * 2)" -p   # [2, 4, 6]
```

**A script reading a file and writing another, run with an argument:**

```js
// count-words.js
const text = os.readFile(os.args[0]);
const words = text.split(' ').filter((w) => w.length > 0);
os.writeFile('out.txt', String(words.length));
console.log(words.length, 'words');
```

```bash
$ z-run count-words.js notes.txt
3 words
```

## Compile-time feature flags

`Crypto` (also aliased at `os.crypto`)/`os.argsParser`/`ParseArgs`/`Voca`/`YAML`/`TOML` and TypeScript type-stripping (`z-ts`) are host extensions (not ECMA-262), so they can be compiled out — the disabled sibling dependency (`z-crypto`/`z-uuid`/`z-yaml`/`z-toml`/`z-args`/`z-voca`/`z-ts`) is never fetched, built, or linked, and the corresponding global/property is simply never attached, all default `true`:

```bash
zig build install -Dyaml=false -Dtoml=false      # drop the YAML/TOML globals entirely
zig build install -Dargs=false                    # drop ParseArgs and os.argsParser.* entirely
zig build install -Dvoca=false                    # drop the Voca global entirely
zig build install -Dts=false                      # drop TypeScript stripping (z-ts) entirely
zig build install -Dcrypto=false                  # drop Crypto and os.crypto.* entirely
zig build install -Dcrypto-uuid=false              # keep Crypto.* but drop Crypto.uuid.*
```

Finer sub-namespace flags exist within `crypto`, each implicitly ANDed with the `-Dcrypto` master switch: `-Dcrypto-uuid`, `-Dcrypto-random`, `-Dcrypto-hash`, `-Dcrypto-hmac`, `-Dcrypto-aead`, `-Dcrypto-password`, `-Dcrypto-base32`, `-Dcrypto-totp`, `-Dcrypto-jws`. Run `zig build --help` for the full, self-documenting list.

## TypeScript support

`z-run` runs `.ts`, `.mts`, and `.cts` files directly via [`z-ts`](https://github.com/carlos-sweb/z-ts) (enabled by default; compile out completely for a JS-only binary with `-Dts=false`). Like Node.js, Bun, and Deno, `z-run` executes TypeScript without running a static type-checker — use `tsc --noEmit` in your editor or CI for type checking.

### What works

- **All erasable TypeScript syntax** (1:1 line preservation with zero source maps):
  - Type annotations on `const`/`let`/`var`/`using`/`await using` (including `!:` definite assignment, destructuring, `for`-loops, and `catch (e: unknown)`).
  - `interface`, `type` aliases (unions, intersections, generics, conditionals, mapped/tuple/function/template literal types), and `declare` statements.
  - Function, arrow function, method, and object-literal method parameters (`?`, `...rest`, `this: Ctx`, defaults), return types, type predicates (`x is T`, `asserts x`), and overload signatures.
  - Generic type parameters (`<T extends U = V>`) on functions, `async` arrows, classes, and methods; generic type arguments on calls, `new`, tagged templates, and instantiation expressions (`makeBox<string>`).
  - `as Type`, `as const`, `satisfies Type`, legacy `<Type>expr` assertions, and postfix non-null `!`.
  - Classes: `abstract`, `implements`, member modifiers (`public`/`private`/`protected`/`readonly`/`override`/`abstract`/`declare`), Stage 3 `accessor` fields, typed/optional/definite fields, and index signatures.
- **Non-erasable transforms (enabled by default, matching Bun/Deno):**
  - `enum` (numeric with constant-expression evaluation `1 << 2` / `A | B`, auto-increment, reverse mapping, string enums, `export enum`, `const enum`).
  - Constructor parameter properties (`constructor(public x: number, private readonly y = 0)`), respecting `super(...)` in subclasses.
  - `namespace` (simple, `export`, dotted `A.B`, and declaration merging with `function`/`class`/`enum`).
  - Automatic elision of `import` bindings only used as types (`import { MyInterface, myFn } from './mod'` without requiring the `type` keyword), while always preserving side-effect imports (`import './init'`).
- **Module resolution & CLI:**
  - Extensionless and directory index imports (`'./lib'` → `.ts`/`.mts`/`.js`/`.mjs`, `'./pkg'` → `/index.ts`..`/index.mjs`) plus TS ESM fallback (`'./lib.js'` → `'./lib.ts'`).
  - `.mts` files always execute as strict ES Modules.
  - `--ts` enables TypeScript for `-e`/`--eval`, `--preload`, and the interactive REPL.
  - `--ts-strip-only` enforces Node's strict erasable-only mode (rejecting `enum`, `namespace`, and parameter properties with `TypeScriptError` + `file:line:col`).
  - `z-run compile app.ts -o app` strips/transforms TypeScript at compile time so the standalone binary starts with zero runtime transform overhead.

### What is NOT supported

- **No static type-checking:** type mismatches are not reported at runtime (run `tsc --noEmit` in your editor/CI).
- **No `tsconfig.json` resolution:** `compilerOptions.paths`, `baseUrl`, and compiler flags in `tsconfig.json` are ignored.
- **No `node_modules` resolution:** imports must be relative (`./...`, `../...`) or absolute, matching `z-run`'s JS module loader.
- **No legacy `experimentalDecorators` / `emitDecoratorMetadata`:** only standard ES2025 (Stage 3) decorators are supported natively by `z-interpreter`.
- **No legacy CommonJS TS syntax:** `import x = require(...)` and `export = ...` are rejected (use standard ES `import`/`export`).
- **No cross-file `const enum` inlining:** `const enum` is emitted as a regular local enum object.

## Library reference: YAML, TOML, Crypto, ParseArgs, Voca

Every function below is runnable as-is against `z-run script.js`. `Crypto` is a top-level global provided natively by `z-interpreter` (`os.crypto` is kept as a direct compatibility alias: `os.crypto === Crypto`). Byte outputs (`Uint8Array`, from `hash`/`hmac`/`aead`/`random.bytes`/`base32.decode`) are full ECMA-262 `Uint8Array` instances — indexing, `.length`, `Array.from(...)`, `[...bytes]`, `.toHex()`, `.toBase64()`, and `Crypto.base32.encode(...)` all work natively.

### YAML — `YAML.parse` / `YAML.stringify`

Load a file, read and mutate it as a plain object, write it back:

```js
// yaml_demo.js
const config = YAML.parse(os.readFile('config.yaml'));
console.log(config.name, config.version, config.features.join(','));

config.features.push('crypto');
config.updated = true;
os.writeFile('config.yaml', YAML.stringify(config));
```

```bash
$ z-run yaml_demo.js
z-run 0.1.0 yaml,toml
```

### TOML — `TOML.parse` / `TOML.stringify`

```js
TOML.stringify({ name: 'z-run', version: '0.1.0', author: { name: 'carlos' } });
// name = "z-run"
// version = "0.1.0"
//
// [author]
// name = "carlos"

const parsed = TOML.parse(os.readFile('config.toml'));
console.log(parsed.name, parsed.author.name); // z-run carlos
```

### `Crypto.uuid` — `v4()` / `v7()`

```js
Crypto.uuid.v4(); // "0146e136-7239-4405-aabb-aaba0b01ace0" -- random
Crypto.uuid.v7(); // "019fabc1-5fed-7869-9317-7b55556d3024" -- time-ordered (RFC 9562)
```

### `Crypto.random` — `bytes(n)` / `int(min, max)` / `string(len[, alphabet])`

```js
Crypto.random.bytes(8);                          // Uint8Array(8), CSPRNG
Crypto.random.int(1, 6);                          // e.g. 5 -- dice roll, inclusive range
Crypto.random.string(12);                         // e.g. "w10vaR6EDO0T" -- default alphanumeric alphabet
Crypto.random.string(8, 'ABCDEF0123456789');      // e.g. "790451C1" -- custom alphabet
```

### `Crypto.hash` — `sha256` / `sha512` / `blake3`

Same signature for all three (`(data) -> Uint8Array`), shown here via `base32.encode` for a printable digest:

```js
Crypto.base32.encode(Crypto.hash.sha256('hello'));
// FTZE3OS7WCRQ4JXIHMVMLOPCTYNRMHS4D6TUEXTTAQZWFE4LTASA====
Crypto.hash.sha256('hello').toHex();
// 2cf24dba5fb0a30e26e83b2ac5b9e29e1b161e5c1fa7425e73043362938b9824
Crypto.base32.encode(Crypto.hash.blake3('hello'));
```

### `Crypto.hmac` — `sha256(key, data)` / `sha512(key, data)`

```js
Crypto.base32.encode(Crypto.hmac.sha256('secret-key', 'message to authenticate'));
```

### `Crypto.aead` — `encrypt(key, plaintext[, aad])` / `decrypt(key, blob[, aad])`

XChaCha20-Poly1305, 32-byte key, `decrypt` throws a catchable error on tampering/wrong key:

```js
const key = Crypto.random.bytes(32);
const blob = Crypto.aead.encrypt(key, 'attack at dawn');
const plaintext = Crypto.aead.decrypt(key, blob);   // Uint8Array back to "attack at dawn"
```

### `Crypto.password` — `hash(password)` / `verify(hash, password)`

Argon2id, self-describing PHC string (no separate salt to manage):

```js
const phc = Crypto.password.hash('correct horse battery staple');
// $argon2id$v=19$m=19456,t=2,p=1$...
Crypto.password.verify(phc, 'correct horse battery staple'); // true
Crypto.password.verify(phc, 'wrong password');               // false
```

### `Crypto.base32` — `encode(data)` / `decode(encoded)`

```js
const encoded = Crypto.base32.encode('hello world'); // "NBSWY3DPEB3W64TMMQ======"
Crypto.base32.decode(encoded);                        // Uint8Array back to "hello world"
```

### `Crypto.totp` — `hotp` / `totp` / `totpNow` / `verifyTotp`

RFC 4226/6238. `digits` must be 1–9; `window` on `verifyTotp` tolerates clock drift (in steps):

```js
const secret = 'my-shared-secret';
Crypto.totp.hotp(secret, 0, 6);                  // "864426" -- counter-based (RFC 4226)
Crypto.totp.totp(secret, 1700000000, 30, 6);     // "664446" -- fixed unixTime, 30s step
Crypto.totp.totpNow(secret, 30, 6);              // code for the current time
Crypto.totp.verifyTotp(secret, code, Math.floor(Date.now() / 1000), 30, 6, /* window */ 1);
```

### `Crypto.jws` — `sign(headerJson, payloadJson, key)` / `verify(token, key)`

Compact JWS, HS256 only. Headers/payloads are caller-serialized JSON — `jws`, not `jwt`: no claim validation, just signature integrity:

```js
const header = JSON.stringify({ alg: 'HS256', typ: 'JWT' });
const payload = JSON.stringify({ sub: 'carlos', admin: true });
const token = Crypto.jws.sign(header, payload, 'jws-signing-key');
// eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJzdWIiOiJjYXJsb3MiLCJhZG1pbiI6dHJ1ZX0....

const verified = Crypto.jws.verify(token, 'jws-signing-key');
JSON.parse(verified.payload).sub; // "carlos"
```

### `ParseArgs` — CLI argument parsing (Tiers 1–4)

Enabled by default via `-Dargs=true` (provided natively by `z-interpreter` on top of [z-args](https://github.com/carlos-sweb/z-args) v0.2.0). Supports all four tiers:

- **Tier 1 (`ParseArgs.simple(argv, specs)`)** — POSIX/GNU `getopt_long`-style pull tokenizer (`os.argsParser.simple` is kept as a backwards-compatible shim delegating here).
- **Tier 2 (`new ParseArgs(bannerOrOpts?)`)** — fluent builder (`.flag()`, `.option()`, `.requires()`, `.conflicts()`, `.parse(argv)`, `.usage()`).
- **Tier 3 (`ParseArgs.parse(argv, schema)` / `ParseArgs.usage(schema)`)** — typed declarative schema (`boolean`, `string`, `int`, `number`, `enum`, `--no-*` negation, kebab-case derivation, `multiple`, ordered positionals + `rest`).
- **Tier 4 (`ParseArgs.run(argv, tree)` / `resolve` / `commandUsage`)** — nested subcommand trees with aliases and automatic Tier 3 parsing per subcommand.

Pass `os.args` directly into any tier:

```js
// args_demo.js
const schema = {
  banner: 'Usage: args_demo [options] <file>',
  flags: {
    verbose: { type: 'boolean', short: 'v', default: false, help: 'Verbose output' },
    port:    { type: 'int', short: 'p', default: 8080, help: 'Server port' },
  },
  positionals: [
    { name: 'file', type: 'string', required: true, help: 'Input file' },
  ],
};

const { values, positionals } = ParseArgs.parse(os.args, schema);
console.log(values.verbose, values.port, positionals.file);
```

```bash
$ z-run args_demo.js -- -v -p 3000 app.js
true 3000 app.js
```

(the `--` is z-run's own flag terminator, not the script's — see Usage above; without it, `-v` would be parsed as z-run's `--version` instead of reaching `os.args`. Standalone binaries built with `z-run compile` pass every argument straight into `os.args` without needing `--`.)

For the full API reference, schema options, subcommand trees, and structured error codes (`e.code`), see [z-interpreter's `docs/PARSE_ARGS.md`](https://github.com/carlos-sweb/z-interpreter/blob/master/docs/PARSE_ARGS.md).

### `Voca` — `voca.js`-compatible string utilities

Enabled by default via `-Dvoca=true` (provided natively by `z-interpreter` on top of [z-voca](https://github.com/carlos-sweb/z-voca) v0.2.1). Exposes all 68 utilities across the 10 `voca.js` chapters (`Case`, `Chop`, `Count`, `Escape`, `Format`, `Index`, `Manipulate`, `Query`, `Split`, `Strip`), `Voca.version`, and fluent chaining via `Voca.chain(str)`:

```js
Voca.slugify('Café del Mar!');                       // "cafe-del-mar"
Voca.camelCase('bird flight');                       // "birdFlight"
Voca.sprintf('%s has %d apples (%.1f kg)', 'Alex', 3, 0.5);
// "Alex has 3 apples (0.5 kg)"
Voca.countWhere('hola!', (c) => Voca.isAlpha(c));    // 4
Voca.chain('  Hello World!  ').trim().kebabCase().value();
// "hello-world"
```

To add your own native Zig functions, objects, or classes (with full JS prototype support and zero FFI marshaling), see [z-interpreter's `docs/NATIVE_EXTENSIONS.md`](https://github.com/carlos-sweb/z-interpreter/blob/master/docs/NATIVE_EXTENSIONS.md).

### Case Study: Native Zig Functions vs. Pure JS (Fibonacci Benchmark)

Because `z-run` embeds `z-interpreter` in the same Zig binary, any compute-heavy function can be written in idiomatic Zig, registered via `interp.defineGlobal(...)`, and called from JavaScript with **zero C-ABI FFI marshaling** and **first-class JS return values** (`hello("carlos").split(":")` → `["hola", "carlos"]`).

Measured on Linux x86_64 (`ReleaseFast`, median of 7 runs after warmup, naive recursive `fib(n)` returning `832040` / `9227465`):

| Runtime / Implementation | `5 × fib(30)` | `fib(35)` | Relative to `pure-zig` (`fib(35)`) |
|---|---:|---:|---:|
| **`pure-zig`** (`ReleaseFast`, no JS) | `10.795 ms` | `24.074 ms` | `1.00×` (baseline) |
| **`z-run + fibZig()`** (JS calling native Zig global) | **`10.554 ms`** | **`24.004 ms`** | **`1.00×` (identical within CPU turbo noise)** |
| `bun` (pure JS) | `28.196 ms` | `63.630 ms` | `2.64×` slower |
| `z-run` (pure JS, bytecode VM) | `29.000 ms` | `65.000 ms` | `2.70×` slower |
| `node` v26.5 (pure JS, V8) | `43.884 ms` | `96.948 ms` | `4.03×` slower |

**Why this works so well:**
- Crossing JS → Zig happens **once per call** (~30–80 ns), and returning a number (`JSValue.fromNumber`) is a stack NaN-box with **zero heap allocation**. All 29.86 million recursive calls inside `fib(35)` run purely in LLVM-compiled Zig machine code — **2.65× faster than Bun** and **4.04× faster than Node**, indistinguishable from a standalone Zig binary.
- In the exact same binary (`examples/native_fib/main.zig`), `hello("carlos")` returns a GC-tracked `interp.gcNewString(...)`, so `hello("carlos").split(":")` executes `String.prototype.split` natively (`["hola", "carlos"]`).

Reproduce on your own machine:

```bash
zig build example-fib -Doptimize=ReleaseFast && bash examples/native_fib/run.sh
```

### Precompiled SDK (`libzrun.a` / `libzrun.so` + `zrun_sdk.zig` + `include/zrun.h`)

To build native Zig (or C/C++/Rust) extensions in **~2–3 seconds** instead of recompiling the entire interpreter from source (~45 s), build or download the precompiled SDK:

```bash
zig build lib -Doptimize=ReleaseFast                # zig-out/lib/libzrun.a (default, static, zero libc)
zig build lib -Dlinkage=both -Doptimize=ReleaseFast # builds both libzrun.a and libzrun.so
bash examples/sdk_fast_build/bench_build.sh both    # benchmark static (.a) vs dynamic (.so)
```

Precompiled `libzrun-<target>.tar.gz` archives (`lib/libzrun.a`, `sdk/zrun_sdk.zig`, `include/zrun.h`) are published for all 7 targets (Linux musl, macOS, FreeBSD) on GitHub Releases. Full guide: [Precompiled SDK docs](https://carlos-sweb.github.io/z-run/#!/en/docs/sdk).

## Standalone binaries

Two ways to bake a script into a self-contained executable (engine + script, no external `.js` needed at runtime) — `deno compile`-style. Both produce a binary with the same scope and the same runtime behavior; they differ only in *how* the script gets attached.

### Build-time: `-Dscript` (needs the Zig toolchain + this source tree)

```bash
zig build install -Dscript=myfile.js -Dname=app -Doptimize=ReleaseSafe
./zig-out/bin/app foo bar        # runs the baked-in script; foo/bar -> os.args
```

- `-Dscript=<path>` — the script to embed (relative to the build root, or absolute). Its presence builds an extra executable alongside the normal `z-run`.
- `-Dname=<name>` — output binary name (default `app`).
- Cross-compile like any Zig build: add `-Dtarget=aarch64-linux`, etc. musl libc targets (`-Dtarget=x86_64-linux-musl`, e.g. for Alpine) are verified: the result is a fully static ELF binary (no libc dependency at runtime at all), confirmed bit-for-bit test262-identical to the glibc build.

### `z-run compile`: no toolchain needed (works from an already-built `z-run`)

```bash
z-run compile myfile.js -o app
./app foo bar                    # runs the baked-in script; foo/bar -> os.args
```

Copies the currently-running `z-run` binary and appends the script plus a small footer (magic + length) — no `zig build` involved, so it works anywhere a plain `z-run` binary already sits (a CI image, a downloaded release, etc.), not just inside this source tree.

- `-o, --output <path>` — output binary path (required).
- `-f, --force` — overwrite `<path>` if it already exists (the default is to fail rather than silently overwrite).
- No cross-compile: the produced binary is for the same target/arch as the `z-run` that ran `compile`. Use `-Dscript` (above) to cross-compile. This does include libc, though: run `compile` from a musl-built `z-run` (see the `-Dtarget=x86_64-linux-musl` note above) and the output is just as statically self-contained — no glibc *or* musl install required to run it anywhere on that architecture.
- A binary produced by `compile` can't itself run `compile` again — once a binary carries a baked-in script, every invocation runs that script (that's the whole point); only a plain, unpainted `z-run` can compile. Chaining "compile from a binary I already compiled" isn't supported.

### Common to both

The binary is fully self-contained (Zig links statically) and still *interprets* at startup — it packages the interpreter, it doesn't compile the JS to machine code. Exit codes and error reporting match the CLI (`Uncaught …` on stderr, exit 1).

**Scope:** single-file scripts, run as a script (the engine is always-strict). `import`/`export` are **not** resolved in a baked-in binary — bundle the module graph first, or use the plain `z-run <file>` CLI (which does resolve relative imports).

## License

MIT
