# Z-Run

[![Zig Version](https://img.shields.io/badge/zig-0.17-orange.svg)](https://ziglang.org/)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

A **minimal script runtime** for the [z-*](https://github.com/carlos-sweb) ECMAScript engine — the first repo that makes the engine usable *outside* its own test suites. Runs a script file with real stdout, script arguments, and synchronous file I/O:

```bash
z-run script.js data.json --verbose
```

## Design: the QuickJS cut

The split copies QuickJS's engine/runtime boundary deliberately: [z-interpreter](https://github.com/carlos-sweb/z-interpreter) (the engine) knows nothing about files, processes, or event loops — its one concession to hosts is `Interpreter.defineGlobal`. Everything OS-flavored lives here, installed as an `os` global (like `console`/`Math`; these become ES modules when the engine grows `import`, roadmap item 14):

- **`os.readFile(path)`** → string. Failures are *catchable JS errors* naming the path (`try { os.readFile(p) } catch (e) { ... }`).
- **`os.writeFile(path, contents)`** — create/truncate + write.
- **`os.args`** — script arguments (everything after the script path) as an array of strings.
- **`os.exit(code)`**.

File I/O is **synchronous**, exactly like quickjs-libc's `os` module — for the scripts a runtime like this exists to run, that's the 90% case, and it needs nothing from the async machinery. The CLI: reads the script, installs `os`, runs, flushes stdout **before** reporting any error (output emitted before a crash lands in order), and exits 0 on success / 1 on usage, parse errors, or uncaught exceptions (`Uncaught TypeError: ...` on stderr, Node-style).

All file access goes through this Zig's `std.Io` interface (the `main(init: std.process.Init)` convention supplies the blocking `Threaded` implementation) — so when the event loop arrives, the same seam can host an evented backend without touching the bindings' shape.

## What deliberately isn't here (yet)

Per the project's async/runtime design (agreed 2026-07-18):

- **Event loop, `setTimeout`, promises, async fs** — Etapa C of the roadmap. The loop will live *here* (drain-jobs-then-poll, like `qjs`'s `js_std_loop`), driving the engine's public job-queue API; promise-fs arrives as blocking syscalls on a thread pool resolving promises via macrotasks.
- **`setReadHandler`-style fd callbacks** (stdin/pipes/sockets) — same phase.
- ~~Modules~~ — implemented: every script now runs as an ES module (`interp.runModule`), with this repo's loader resolving **relative** specifiers (`./x.js`, `../y.js`) against each file's directory and reading through `std.Io`. Bare specifiers (`'lodash'`) are not resolved — no node_modules algorithm. `os` stays a global (it may become an importable module later).
- ~~REPL, node-style flags (`-e`, `-p`)~~ — implemented, see Usage below. Still missing: smart multi-line continuation (an unterminated statement is just a SyntaxError on that line, not a `...` continuation prompt), Ctrl+C handling, and line editing/history (raw stdin, no readline).
- **Windows** — POSIX only, like the rest of the ecosystem.

## Usage

Requires **Zig 0.17.0** (`mise install` uses the included toolchain pin).
Dependencies are downloaded automatically from pinned GitHub releases with
verified package hashes; sibling checkouts are not required. `z-interpreter`
uses release `v0.2.1` with z-temporal `v0.2.0`; `z-value`, `z-yaml`, `z-toml`, `z-crypto`, and `z-args`
use release `v0.1.0`.
`z-uuid` uses release `1.0.0`, also compatible with Zig 0.17.

```bash
zig build install          # produces zig-out/bin/z-run
zig build test             # library-level tests (real files on a tmp dir)
```

```bash
z-run count-words.js notes.txt      # run a script file
z-run                                # REPL (bindings persist line to line)
z-run -e "1 + 1" -p                  # eval a code string and print the result
z-run -e "console.log('hi')"        # eval without printing (Node's -e behavior)
z-run -v                             # print the version
z-run -h                             # usage/help
z-run script.js -- --foo             # `--` ends flag parsing; --foo lands in os.args
z-run compile script.js -o app       # bake script.js into a standalone binary -- see "Standalone binaries" below
```

The whole engine is available to scripts: classes, destructuring, getters/setters, closures, exceptions, `JSON`, `Math`, `Date`, hoisting/TDZ — everything z-interpreter's 663-test suite covers.

## Release notes

### v0.1.2

- Update z-interpreter to v0.2.1, incorporating z-temporal v0.2.0.
- Fix four PlainTime calendar-annotation and three Instant rounding-increment
  Test262 failures through the updated dependency.
- The full Test262 baseline below remains the recorded v0.2.0 interpreter sweep;
  it has not been replaced by a new full-suite measurement.

### v0.1.1

- Bump z-interpreter to v0.2.0 (Zig 0.17, includes the Claude corrections:
  ownership, GC, yield/await, prototypes, wrappers).

Known regression:

- Test262: `test/built-ins/RegExp/named-groups/lookbehind.js` now fails with
  `SyntaxError`. Cause: v0.2.0 correctly passes the `u` flag to z-regex;
  z-regex v0.9.1 declares `/(?<=(?<a>\w){3})f/u` as `UnsupportedFeature`.
  Previously it passed only because the `u` flag was not propagated. This
  exposes a z-regex limitation; forwarding the flag is a correctness fix,
  while this test remains a reproducible PASS-to-FAIL outcome.
- Full Test262: **31,726 PASS / 13,803 FAIL / 108 TIMEOUT / 2 CRASH /
  1,742 SKIP**, an improvement over v0.1.0 (**29,856 PASS**). These are the
  historical runner's 47,381-case results with 8 workers and a 5-second
  timeout, not an ECMA-262 certification. Of the timeouts, 103 passed in
  isolated 60-second rechecks. Both crashes also reproduced with v0.1.0.


## Test262 baseline — 2026-10-14

Current baseline: **z-interpreter v0.2.0**, Zig **0.17.0**, ReleaseFast.
These are the raw full-sweep results from `results.jsonl`, before serial
rechecks; recovered timeouts are not substituted into the baseline.

| Result | Count |
|---|---:|
| PASS | 31,726 |
| FAIL | 13,803 |
| TIMEOUT | 108 |
| CRASH | 2 |
| SKIP | 1,742 |
| **Total** | **47,381** |

Known PASS-to-FAIL outcome:
`test/built-ins/RegExp/named-groups/lookbehind.js`. z-regex v0.9.1 does not
support lookbehind with captures under `u`; the interpreter now propagates
that flag and reports the unsupported pattern as `SyntaxError`.

Measurement: `/home/sweb/z-test262/runner.py`, scope `test/language test/built-ins`, 8 workers, 5-second timeout and a 2 GiB per-process limit.
Test262 checkout: `9e61c12835c5e4a3bdba93850427e6742c4f64c4`.
The runner has no separately selectable UTF-16/WTF-8 modes. Its historical
host limitations still apply; these figures are not ECMA-262 certification.

Source artifacts from this run:
`/tmp/zrun-v020-test262-20261014/{results.jsonl,report.md,transitions.md,rechecks.jsonl}`.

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

`os.crypto`/`os.argsParser`/`ParseArgs`/`Voca`/`YAML`/`TOML` are host extensions (not ECMA-262), so they can be compiled out — the disabled sibling dependency (`z-crypto`/`z-uuid`/`z-yaml`/`z-toml`/`z-args`/`z-voca`) is never fetched, built, or linked, and the corresponding global/property is simply never attached, all default `true`:

```bash
zig build install -Dyaml=false -Dtoml=false      # drop the YAML/TOML globals entirely
zig build install -Dargs=false                    # drop ParseArgs and os.argsParser.* entirely
zig build install -Dvoca=false                    # drop the Voca global entirely
zig build install -Dcrypto=false                  # drop os.crypto.* entirely
zig build install -Dcrypto-uuid=false              # keep os.crypto.* but forget os.crypto.uuid.*
```

Finer sub-namespace flags exist within `crypto`, each implicitly ANDed with the `-Dcrypto` master switch: `-Dcrypto-uuid`, `-Dcrypto-random`, `-Dcrypto-hash`, `-Dcrypto-hmac`, `-Dcrypto-aead`, `-Dcrypto-password`, `-Dcrypto-base32`, `-Dcrypto-totp`, `-Dcrypto-jws`. Run `zig build --help` for the full, self-documenting list.

## Library reference: YAML, TOML, os.crypto, ParseArgs, Voca

Every function below is runnable as-is against `z-run script.js`. Byte outputs (`Uint8Array`, from `hash`/`hmac`/`aead`/`random.bytes`/`base32.decode`) don't support `Array.from`/spread yet (a known engine gap — index/`.length` work fine), so the examples read them back with a plain index loop or round-trip them through `os.crypto.base32.encode` for a printable form.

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

### `os.crypto.uuid` — `v4()` / `v7()`

```js
os.crypto.uuid.v4(); // "0146e136-7239-4405-aabb-aaba0b01ace0" -- random
os.crypto.uuid.v7(); // "019fabc1-5fed-7869-9317-7b55556d3024" -- time-ordered (RFC 9562)
```

### `os.crypto.random` — `bytes(n)` / `int(min, max)` / `string(len[, alphabet])`

```js
os.crypto.random.bytes(8);                          // Uint8Array(8), CSPRNG
os.crypto.random.int(1, 6);                          // e.g. 5 -- dice roll, inclusive range
os.crypto.random.string(12);                         // e.g. "w10vaR6EDO0T" -- default alphanumeric alphabet
os.crypto.random.string(8, 'ABCDEF0123456789');      // e.g. "790451C1" -- custom alphabet
```

### `os.crypto.hash` — `sha256` / `sha512` / `blake3`

Same signature for all three (`(data) -> Uint8Array`), shown here via `base32.encode` for a printable digest:

```js
os.crypto.base32.encode(os.crypto.hash.sha256('hello'));
// PF3UBEAULQ7SMOLJ35SZWVYGXKQ5AMCF2P2VAAWPC7NFJZ4I7QRA====
os.crypto.base32.encode(os.crypto.hash.blake3('hello'));
```

### `os.crypto.hmac` — `sha256(key, data)` / `sha512(key, data)`

```js
os.crypto.base32.encode(os.crypto.hmac.sha256('secret-key', 'message to authenticate'));
```

### `os.crypto.aead` — `encrypt(key, plaintext[, aad])` / `decrypt(key, blob[, aad])`

XChaCha20-Poly1305, 32-byte key, `decrypt` throws a catchable error on tampering/wrong key:

```js
const key = os.crypto.random.bytes(32);
const blob = os.crypto.aead.encrypt(key, 'attack at dawn');
const plaintext = os.crypto.aead.decrypt(key, blob);   // Uint8Array back to "attack at dawn"
```

### `os.crypto.password` — `hash(password)` / `verify(hash, password)`

Argon2id, self-describing PHC string (no separate salt to manage):

```js
const phc = os.crypto.password.hash('correct horse battery staple');
// $argon2id$v=19$m=19456,t=2,p=1$...
os.crypto.password.verify(phc, 'correct horse battery staple'); // true
os.crypto.password.verify(phc, 'wrong password');               // false
```

### `os.crypto.base32` — `encode(data)` / `decode(encoded)`

```js
const encoded = os.crypto.base32.encode('hello world'); // "NBSWY3DPEB3W64TMMQ======"
os.crypto.base32.decode(encoded);                        // Uint8Array back to "hello world"
```

### `os.crypto.totp` — `hotp` / `totp` / `totpNow` / `verifyTotp`

RFC 4226/6238. `digits` must be 1–9; `window` on `verifyTotp` tolerates clock drift (in steps):

```js
const secret = 'my-shared-secret';
os.crypto.totp.hotp(secret, 0, 6);                  // "864426" -- counter-based (RFC 4226)
os.crypto.totp.totp(secret, 1700000000, 30, 6);     // "664446" -- fixed unixTime, 30s step
os.crypto.totp.totpNow(secret, 30, 6);              // code for the current time
os.crypto.totp.verifyTotp(secret, code, Math.floor(Date.now() / 1000), 30, 6, /* window */ 1);
```

### `os.crypto.jws` — `sign(headerJson, payloadJson, key)` / `verify(token, key)`

Compact JWS, HS256 only. Headers/payloads are caller-serialized JSON — `jws`, not `jwt`: no claim validation, just signature integrity:

```js
const header = JSON.stringify({ alg: 'HS256', typ: 'JWT' });
const payload = JSON.stringify({ sub: 'carlos', admin: true });
const token = os.crypto.jws.sign(header, payload, 'jws-signing-key');
// eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJzdWIiOiJjYXJsb3MiLCJhZG1pbiI6dHJ1ZX0....

const verified = os.crypto.jws.verify(token, 'jws-signing-key');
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

Enabled by default via `-Dvoca=true` (provided natively by `z-interpreter` on top of [z-voca](https://github.com/carlos-sweb/z-voca) v0.2.0). Exposes all 68 utilities across the 10 `voca.js` chapters (`Case`, `Chop`, `Count`, `Escape`, `Format`, `Index`, `Manipulate`, `Query`, `Split`, `Strip`), `Voca.version`, and fluent chaining via `Voca.chain(str)`:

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
