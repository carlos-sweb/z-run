/* global ZRUN_DATA */
(function () {
  "use strict";

  const GROUP_IDS = ["start", "runtime", "stdlib", "engine"];

  // Single source of truth for all 14 documentation sections, shared tables,
  // benchmarks, and code blocks. Only translatable strings & inline comments
  // use {{key}} placeholders resolved from ./datadoc-{lang}.json.
  const SECTIONS_SCHEMA = [
    // 1. INTRO
    {
      id: "intro",
      group: "start",
      badge: "v0.1.60",
      blocks: [
        { type: "prose", text: "{{p1}}" },
        {
          type: "cards",
          items: [
            { title: "Test262 100.00%", desc: "{{card1_desc}}" },
            { title: "Bytecode VM + Tree-Walker", desc: "{{card2_desc}}" },
            { title: "Zero-dependency static binary", desc: "{{card3_desc}}" },
            { title: "{{card4_title}}", desc: "{{card4_desc}}" },
          ],
        },
        { type: "heading", text: "{{h_eco}}" },
        {
          type: "table",
          headers: ["{{t_h0}}", "{{t_h1}}", "{{t_h2}}"],
          rows: [
            ["[z-interpreter](https://github.com/carlos-sweb/z-interpreter)", "v0.4.51", "{{t_r0}}"],
            ["[z-regex](https://github.com/carlos-sweb/z-regex)", "v1.0.1", "{{t_r1}}"],
            ["[z-temporal](https://github.com/carlos-sweb/z-temporal)", "v0.2.9", "{{t_r2}}"],
            ["[z-ts](https://github.com/carlos-sweb/z-ts)", "v0.5.0", "{{t_r3}}"],
            ["[z-dom](https://github.com/carlos-sweb/z-dom)", "v1.0.0", "{{t_r7}}"],
            ["[z-html](https://github.com/carlos-sweb/z-html)", "v0.1.2", "{{t_r8}}"],
            ["[z-css](https://github.com/carlos-sweb/z-css)", "v1.0.1", "{{t_r9}}"],
            ["[z-fetch](https://github.com/carlos-sweb/z-fetch)", "v0.1.0", "{{t_r10}}"],
            ["[z-libqr](https://github.com/carlos-sweb/z-libqr)", "v1.7.0", "{{t_r11}}"],
            ["[z-png](https://github.com/carlos-sweb/z-png)", "v0.1.0", "{{t_r12}}"],
            ["[z-crypto](https://github.com/carlos-sweb/z-crypto)", "v0.3.0", "{{t_r4}}"],
            ["[z-json](https://github.com/carlos-sweb/z-json)", "v1.0.1", "{{t_r5_json}}"],
            ["[z-yaml](https://github.com/carlos-sweb/z-yaml)", "v1.0.1", "{{t_r5_yaml}}"],
            ["[z-toml](https://github.com/carlos-sweb/z-toml)", "v1.0.1", "{{t_r5_toml}}"],
            ["[z-kdl](https://github.com/carlos-sweb/z-kdl)", "v0.1.3", "{{t_r13}}"],
            ["[z-md](https://github.com/carlos-sweb/z-md)", "v1.0.1", "{{t_r14}}"],
            ["[z-xml](https://github.com/carlos-sweb/z-xml)", "v0.1.3", "{{t_r15}}"],
            ["[z-shell](https://github.com/carlos-sweb/z-shell)", "v0.1.1", "{{t_r16}}"],
            ["[z-args](https://github.com/carlos-sweb/z-args) / [z-voca](https://github.com/carlos-sweb/z-voca)", "v0.4.0 / v0.4.0", "{{t_r6}}"],
          ],
        },
      ],
    },

    // 2. CLI & REPL
    {
      id: "cli",
      group: "start",
      badge: "CLI",
      blocks: [
        {
          type: "table",
          headers: ["{{t_h0}}", "{{t_h1}}"],
          rows: [
            ["{{t_f0}}", "{{t_r0}}"],
            ["{{t_f1}}", "{{t_r1}}"],
            ["-p, --print", "{{t_r2}}"],
            ["--ts", "{{t_r3}}"],
            ["--ts-strip-only", "{{t_r4}}"],
            ["--module / --script", "{{t_r5}}"],
            ["{{t_f6}}", "{{t_r6}}"],
            ["--engine=bytecode|ast|tree", "{{t_r7}}"],
            ["--disasm", "{{t_r8}}"],
            ["--", "{{t_r9}}"],
            ["z-run compile <in> -o <out>", "{{t_r10}}"],
            ["z-run update [--version <tag>] [-f]", "{{t_r11}}"],
            ["z-run uninstall [-y] [--keep-path]", "{{t_r12}}"],
            ["-v, --version / -h, --help", "{{t_r13}}"],
          ],
        },
        { type: "heading", text: "{{h_eval}}" },
        {
          type: "code",
          lang: "bash",
          code: `# {{c_eval}}
z-run -e "console.log('{{s_hello}}')"

# {{c_print}}
z-run -e "[1, 2, 3].map(x => x * 10)" -p

# {{c_ts}}
z-run --ts -e "const n: number = 21; n * 2" -p

# {{c_sep}}
z-run my_cli.js -- -v --port 3000

# {{c_repl}}
z-run`,
        },
        { type: "callout", kind: "note", title: "{{n_title}}", text: "{{n_text}}" },
      ],
    },

    // 3. ES MODULES
    {
      id: "modules",
      group: "start",
      badge: "ESM",
      blocks: [
        { type: "prose", text: "{{p1}}" },
        {
          type: "code",
          lang: "js",
          code: `// {{c_rel}}
import { add } from "./utils/math.js";

// {{c_attr}}
import pkg from "./package.json" with { type: "json" };
import template from "./email.txt" with { type: "text" };
import sig from "./key.bin" with { type: "bytes" };

// {{c_dyn}}
const mod = await import("./plugin.js");

// {{c_tla}}
const value = await Promise.resolve(add(20, 22));
console.log(pkg.name, value, sig.byteLength);`,
        },
        { type: "heading", text: "{{h_url}}" },
        { type: "prose", text: "{{p_url}}" },
        {
          type: "code",
          lang: "js",
          code: `// {{c_url1}}
import ppIs from "https://cdn.jsdelivr.net/npm/pp-is@2.1.0/+esm";

// {{c_url2}}
console.log(ppIs.isArray([1, 2]), ppIs.isObject({ ok: true }));`,
        },
        {
          type: "table",
          headers: ["{{tu_h0}}", "{{tu_h1}}", "{{tu_h2}}"],
          rows: [
            ["{{tu_m0}}", "`.zrun-cache/`", "{{tu_d0}}"],
            ["{{tu_m1}}", "`~/.z-run/cache/`", "{{tu_d1}}"],
            ["`ZRUN_CACHE_DIR`", "{{tu_m2}}", "{{tu_d2}}"],
          ],
        },
        { type: "callout", kind: "tip", title: "{{tip_url_title}}", text: "{{tip_url_text}}" },
        { type: "callout", kind: "warning", title: "{{w_title}}", text: "{{w_text}}" },
      ],
    },

    // 4. TYPESCRIPT
    {
      id: "typescript",
      group: "start",
      badge: "-Dts=true",
      blocks: [
        { type: "prose", text: "{{p1}}" },
        { type: "heading", text: "{{h_works}}" },
        {
          type: "table",
          headers: ["{{t_h0}}", "{{t_h1}}"],
          rows: [
            ["{{t_k0}}", "{{t_v0}}"],
            ["{{t_k1}}", "{{t_v1}}"],
            ["{{t_k2}}", "{{t_v2}}"],
            ["{{t_k3}}", "{{t_v3}}"],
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
        { type: "heading", text: "{{h_strict}}" },
        {
          type: "code",
          lang: "bash",
          code: `# {{c_norm}}
z-run app.ts

# {{c_strip}}
z-run --ts-strip-only app.ts`,
        },
        { type: "callout", kind: "warning", title: "{{w_title}}", text: "{{w_text}}" },
      ],
    },

    // 5. OS GLOBAL
    {
      id: "os",
      group: "runtime",
      badge: "Core",
      blocks: [
        {
          type: "table",
          headers: ["{{t_h0}}", "{{t_h1}}", "{{t_h2}}"],
          rows: [
            ["os.readFile", "(path: string) => string", "{{t_r0}}"],
            ["os.writeFile", "(path: string, contents: string | Uint8Array | ArrayBuffer) => void", "{{t_r1}}"],
            ["os.which", "(name: string) => string | null", "{{t_r_which}}"],
            ["os.args", "string[]", "{{t_r2}}"],
            ["os.exit", "(code?: number) => never", "{{t_r3}}"],
            ["os.crypto", "typeof Crypto", "{{t_r4}}"],
            ["os.argsParser", "{ simple }", "{{t_r5}}"],
          ],
        },
        { type: "heading", text: "{{h_fs}}" },
        {
          type: "code",
          lang: "js",
          code: `// {{c_read_write}}
const text = os.readFile("notes.txt");
os.writeFile("copy.txt", text.toUpperCase());

// {{c_write_bin}}
const bytes = new Uint8Array([0x5a, 0x2d, 0x52, 0x55, 0x4e]);
os.writeFile("magic.bin", bytes);`,
        },
        { type: "heading", text: "{{h_which}}" },
        {
          type: "code",
          lang: "js",
          code: `// {{c_which_path}}
const gitPath = os.which("git");       // "/usr/bin/git" | null
const missing = os.which("no-existe"); // null

if (!gitPath) {
  console.error("{{s_git_missing}}");
  os.exit(1);
}
console.log("git:", gitPath);`,
        },
        { type: "heading", text: "{{h_args_exit}}" },
        {
          type: "code",
          lang: "js",
          code: `// z-run script.js input.txt --verbose
const inputPath = os.args[0];
if (!inputPath) {
  console.error("{{s_usage}}");
  os.exit(1);
}

try {
  const text = os.readFile(inputPath);
  const words = text.trim().split(/\\s+/).filter(Boolean);
  os.writeFile("out.txt", \`\${words.length} {{s_words_unit}}\\n\`);
  console.log("{{s_words_label}}", words.length);
} catch (err) {
  console.error("{{s_err}}", err.message);
  os.exit(1);
}`,
        },
        { type: "heading", text: "{{h_aliases}}" },
        {
          type: "code",
          lang: "js",
          code: `// {{c_os_crypto}}
const id = os.crypto.uuid.v7();
const digest = os.crypto.hash.sha256("z-run");
console.log({ id, digest });

// {{c_os_parser}}
const parsed = os.argsParser.simple(os.args);
console.log(parsed.flags, parsed.positionals);`,
        },
      ],
    },

    // 6. CONSOLE
    {
      id: "console",
      group: "runtime",
      badge: "{{badge}}",
      blocks: [
        { type: "prose", text: "{{p1}}" },
        {
          type: "table",
          headers: ["{{t_h0}}", "{{t_h1}}", "{{t_h2}}"],
          rows: [
            ["log / info / debug", "stdout", "{{t_r0}}"],
            ["warn / error", "stderr", "{{t_r1}}"],
            ["dir(obj, opts?)", "stdout", "{{t_r2}}"],
            ["table(data, cols?)", "stdout", "{{t_r3}}"],
            ["assert(cond, ...args)", "stderr", "{{t_r4}}"],
            ["time / timeLog / timeEnd", "stdout", "{{t_r5}}"],
            ["count / countReset", "stdout", "{{t_r6}}"],
            ["group / groupCollapsed / groupEnd", "stdout", "{{t_r7}}"],
            ["clear()", "stdout", "{{t_r8}}"],
            ["trace(...args)", "stderr", "{{t_r9}}"],
          ],
        },
        {
          type: "code",
          lang: "js",
          code: `// {{c_obj}}
const a = { ok: true, count: 42n };
a.self = a;
console.log(a);
console.log(new Map([["k", 1]]), new Set(["a", "b"]), new Uint8Array([1, 2, 255]));

// {{c_tbl}}
console.table([
  { lang: "Zig", speed: 100, mem: "manual" },
  { lang: "JS",  speed: 85,  mem: "gc" },
], ["lang", "speed"]);

// {{c_tmr}}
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
      badge: "Standalone",
      blocks: [
        { type: "heading", text: "{{h_m1}}" },
        { type: "prose", text: "{{p_m1}}" },
        {
          type: "code",
          lang: "bash",
          code: `z-run compile app.ts -o ./my-cli        # {{c_fail}}
z-run compile app.ts -o ./my-cli -f     # {{c_force}}
./my-cli --port 8080                    # {{c_args}}`,
        },
        { type: "heading", text: "{{h_m2}}" },
        {
          type: "code",
          lang: "bash",
          code: `# {{c_embed}}
zig build install -Dscript=app.js -Dname=my-app \\
  -Dtarget=x86_64-linux-musl -Doptimize=ReleaseFast`,
        },
        { type: "heading", text: "{{h_flags}}" },
        {
          type: "table",
          headers: ["{{t_h0}}", "{{t_h1}}", "{{t_h2}}"],
          rows: [
            ["-Dts=false", "true", "{{t_r0}}"],
            ["-Dregex=false", "true", "{{t_r7}}"],
            ["-Dtemporal=false", "true", "{{t_r8}}"],
            ["-Dcrypto=false", "true", "{{t_r1}}"],
            ["-Dcrypto-<submod>=false", "true", "{{t_r2}}"],
            ["-Dyaml=false", "true", "{{t_r3}}"],
            ["-Dtoml=false", "true", "{{t_r4}}"],
            ["-Dvoca=false", "true", "{{t_r5}}"],
            ["-Dargs=false", "true", "{{t_r6}}"],
            ["qr = true (zrun.toml)", "false", "{{t_r9}}"],
            ["fetch = true (zrun.toml)", "false", "{{t_r10}}"],
            ["dom = true (zrun.toml)", "false", "{{t_r11}}"],
            ["kdl = true (zrun.toml)", "false", "{{t_r12}}"],
            ["md = true (zrun.toml)", "false", "{{t_r13}}"],
            ["xml = true (zrun.toml)", "false", "{{t_r14}}"],
            ["shell = true (zrun.toml)", "false", "{{t_r15}}"],
          ],
        },
        { type: "callout", kind: "note", title: "{{n_title}}", text: "{{n_text}}" },
      ],
    },

    // 8. CRYPTO
    {
      id: "crypto",
      group: "stdlib",
      badge: "-Dcrypto=true",
      blocks: [
        { type: "prose", text: "{{p1}}" },
        {
          type: "table",
          headers: ["{{t_h0}}", "{{t_h1}}", "{{t_h2}}"],
          rows: [
            ["Crypto.uuid", "v4(), v7()", "{{t_r0}}"],
            ["Crypto.random", "bytes(n), int(min, max), string(len[, alphabet])", "{{t_r1}}"],
            ["Crypto.hash", "sha256(data), sha512(data), blake3(data)", "{{t_r2}}"],
            ["Crypto.hmac", "sha256(key, data), sha512(key, data)", "{{t_r3}}"],
            ["Crypto.aead", "encrypt(key, plaintext[, aad]), decrypt(key, blob[, aad])", "{{t_r4}}"],
            ["Crypto.password", "hash(password), verify(phcHash, password)", "{{t_r5}}"],
            ["Crypto.base32", "encode(data), decode(encoded)", "{{t_r6}}"],
            ["Crypto.totp", "hotp(secret, counter, digits), totp(secret, unixTime, step, digits), totpNow(secret, step, digits), verifyTotp(secret, code, unixTime, step, digits, window)", "{{t_r7}}"],
            ["Crypto.jws", "sign(headerJson, payloadJson, key), verify(token, key)", "{{t_r8}}"],
          ],
        },
        {
          type: "code",
          lang: "js",
          code: `// {{c_uuid}}
const id = Crypto.uuid.v7();
const token = Crypto.random.string(16);

// {{c_hash}}
const digestHex = Crypto.hash.sha256("hello").toHex();
const b3 = Crypto.base32.encode(Crypto.hash.blake3("hello"));

// {{c_aead}}
const key = Crypto.random.bytes(32);
const blob = Crypto.aead.encrypt(key, "secret message", "optional-aad");
const plainBytes = Crypto.aead.decrypt(key, blob, "optional-aad");

// {{c_pw}}
const phc = Crypto.password.hash("correct horse battery staple");
const ok = Crypto.password.verify(phc, "correct horse battery staple"); // true

// {{c_totp}}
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

    // 9. DATA & DOCUMENT FORMATS (JSON, YAML, TOML, KDL, Markdown, XML)
    {
      id: "formats",
      group: "stdlib",
      badge: "JSON · YAML · TOML · KDL · MD · XML",
      blocks: [
        { type: "prose", text: "{{p1}}" },
        {
          type: "table",
          headers: ["{{t_h0}}", "{{t_h1}}", "{{t_h2}}", "{{t_h3}}"],
          rows: [
            ["JSON", "JSON.parse, JSON.stringify, JSON.rawJSON, JSON.isRawJSON", "json = true", "{{t_r2}}"],
            ["YAML", "YAML.parse(str), YAML.parseAll(str), YAML.stringify(val), YAML.validate(str)", "yaml = true", "{{t_r0}}"],
            ["TOML", "TOML.parse(str), TOML.stringify(obj), TOML.validate(str)", "toml = true", "{{t_r1}}"],
            ["KDL", "KDL.parse(str), KDL.validate(str), KDL.format(str, opts?), KDL.stringify(str, opts?), KDL.version()", "kdl = true", "{{t_r3}}"],
            ["Markdown", "Markdown.toHtml(str, opts?), Markdown.render(str, opts?), Markdown.parse(str), Markdown.version()", "md = true", "{{t_r4}}"],
            ["XML", "XML.parse(str), XML.validate(str), XML.format(str, opts?), XML.stringify(str, opts?), XML.version()", "xml = true", "{{t_r5}}"],
          ],
        },
        { type: "callout", kind: "info", title: "{{i_sdk_title}}", text: "{{i_sdk_text}}" },

        { type: "heading", text: "{{h_yaml_toml}}" },
        {
          type: "code",
          lang: "js",
          code: `// {{c_yaml}}
import rawYaml from "./config.yaml" with { type: "text" };
if (YAML.validate(rawYaml)) {
  const cfg = YAML.parse(rawYaml);
  cfg.features.push("crypto");
  os.writeFile("config.yaml", YAML.stringify(cfg));
}

// {{c_yaml_multi}}
const docs = YAML.parseAll("---\\nenv: dev\\n---\\nenv: prod\\n");
console.log(docs.length, docs[1].env); // 2 "prod"

// {{c_toml}}
import rawToml from "./config.toml" with { type: "text" };
console.log(TOML.validate(rawToml)); // true
const tomlStr = TOML.stringify({
  name: "z-run",
  server: { host: "0.0.0.0", port: 8080 },
});
const parsed = TOML.parse(tomlStr);
console.log(parsed.server.port); // 8080`,
        },

        { type: "heading", text: "{{h_kdl}}" },
        { type: "prose", text: "{{p_kdl}}" },
        {
          type: "code",
          lang: "js",
          code: `// {{c_kdl_parse}}
const nodes = KDL.parse(\`
  server "127.0.0.1" port=8080 tls=#true {
    route "/api" timeout=30.5
  }
\`);
console.log(nodes[0].name, nodes[0].args[0], nodes[0].props.port);
// "server" "127.0.0.1" 8080

// {{c_kdl_fmt}}
const formatted = KDL.format('node "hello" b=1 { child 42 }', { indent: 2 });
console.log(formatted);`,
        },

        { type: "heading", text: "{{h_md}}" },
        { type: "prose", text: "{{p_md}}" },
        {
          type: "code",
          lang: "js",
          code: `// {{c_md_html}}
const html = Markdown.toHtml("# Hello **z-run**\\n\\nVisit [docs](https://carlos-sweb.github.io/z-run/).");
console.log(html);

// {{c_md_safe}}
const safeHtml = Markdown.toHtml(
  "<script>alert(1)</script>\\n\\n[click](javascript:alert(1))",
  { safe: true }
);

// {{c_md_ast}}
const ast = Markdown.parse("# Title\\n\\nParagraph with *emphasis*.");
console.log(ast.type, ast.children[0].type, ast.children[0].level);
// "document" "heading" 1`,
        },
        { type: "callout", kind: "tip", title: "{{tip_md_title}}", text: "{{tip_md_text}}" },

        { type: "heading", text: "{{h_xml}}" },
        { type: "prose", text: "{{p_xml}}" },
        {
          type: "code",
          lang: "js",
          code: `// {{c_xml_parse}}
const feed = XML.parse(
  '<?xml version="1.0"?><feed v="2"><item id="42">Zig &amp; XML</item></feed>'
);
console.log(feed.name, feed.attrs.v, feed.children[0].children[0].data);
// "feed" "2" "Zig & XML"

// {{c_xml_fmt}}
const pretty = XML.format('<root><a id="1">hi</a></root>', {
  indent: 2,
  declaration: true,
});
console.log(pretty);`,
        },
        { type: "callout", kind: "note", title: "{{n_xml_title}}", text: "{{n_xml_text}}" },

        { type: "heading", text: "{{h_errors}}" },
        { type: "prose", text: "{{p_errors}}" },
        {
          type: "table",
          headers: ["{{te_h0}}", "{{te_h1}}", "{{te_h2}}", "{{te_h3}}"],
          rows: [
            ["JSON", "`SyntaxError`", "`TypeError`", "{{te_r0}}"],
            ["YAML", "`SyntaxError` / `RangeError`", "`TypeError` / `RangeError`", "{{te_r1}}"],
            ["TOML", "`SyntaxError` / `RangeError`", "`TypeError` / `RangeError`", "{{te_r2}}"],
            ["KDL", "`SyntaxError` / `RangeError`", "`TypeError`", "{{te_r3}}"],
            ["Markdown", "`RangeError`", "`TypeError`", "{{te_r4}}"],
            ["XML", "`SyntaxError` / `RangeError`", "`TypeError`", "{{te_r5}}"],
          ],
        },
        { type: "heading", text: "{{h_err_props}}" },
        { type: "prose", text: "{{p_err_props}}" },
        {
          type: "table",
          headers: ["{{tep_h0}}", "{{tep_h1}}", "{{tep_h2}}"],
          rows: [
            ["`err.name`", "`string`", "{{tep_r0}}"],
            ["`err.code`", "`string`", "{{tep_r1}}"],
            ["`err.format`", "`string`", "{{tep_r2}}"],
            ["`err.line`", "`number | undefined`", "{{tep_r3}}"],
            ["`err.column`", "`number | undefined`", "{{tep_r4}}"],
            ["`err.offset`", "`number | undefined`", "{{tep_r5}}"],
            ["`err.message`", "`string`", "{{tep_r6}}"],
          ],
        },
        { type: "heading", text: "{{h_err_codes}}" },
        {
          type: "table",
          headers: ["{{tec_h0}}", "{{tec_h1}}", "{{tec_h2}}"],
          rows: [
            [
              "YAML (`yaml`)",
              "`TAB_INDENTATION`, `UNSUPPORTED_BLOCK_SCALAR`, `UNSUPPORTED_FEATURE`, `UNEXPECTED_TOKEN`, `UNEXPECTED_END`, `UNTERMINATED_STRING`, `INVALID_ESCAPE`, `BAD_INDENTATION`, `UNKNOWN_ALIAS`, `INVALID_UTF8`",
              "`DEPTH_EXCEEDED`, `ALIAS_LIMIT_EXCEEDED`, `OUT_OF_MEMORY` (`RangeError`); `CIRCULAR_STRUCTURE`, `BIGINT_OUT_OF_RANGE`, `REVOKED_PROXY`, `INVALID_ARGUMENT` (`TypeError`)",
            ],
            [
              "TOML (`toml`)",
              "`UNEXPECTED_TOKEN`, `UNEXPECTED_END`, `UNTERMINATED_STRING`, `INVALID_ESCAPE`, `INVALID_NUMBER`, `INVALID_DATETIME`, `INVALID_UTF8`, `DUPLICATE_KEY`, `UNSUPPORTED_FEATURE`",
              "`DEPTH_EXCEEDED`, `OUT_OF_MEMORY` (`RangeError`); `TOP_LEVEL_NOT_OBJECT`, `UNSERIALIZABLE`, `CIRCULAR_STRUCTURE`, `BIGINT_OUT_OF_RANGE`, `REVOKED_PROXY`, `INVALID_ARGUMENT` (`TypeError`)",
            ],
            [
              "KDL (`kdl`)",
              "`INVALID_UTF8`, `DISALLOWED_CODE_POINT`, `UNEXPECTED_EOF`, `UNEXPECTED_TOKEN`, `INVALID_STRING`, `INVALID_ESCAPE`, `INVALID_NUMBER`, `INVALID_IDENTIFIER`, `INVALID_KEYWORD`, `INVALID_TYPE_ANNOTATION`, `UNCLOSED_COMMENT`, `UNCLOSED_BLOCK`",
              "`INPUT_TOO_LARGE`, `DEPTH_LIMIT_EXCEEDED`, `NODE_LIMIT_EXCEEDED`, `OUT_OF_MEMORY` (`RangeError`); `INVALID_ARGUMENT` (`TypeError`)",
            ],
            [
              "XML (`xml`)",
              "`INVALID_UTF8`, `INVALID_XML_CHAR`, `UNEXPECTED_EOF`, `UNEXPECTED_TOKEN`, `INVALID_XML_DECL`, `INVALID_NAME`, `INVALID_COMMENT`, `INVALID_PI`, `INVALID_CDATA`, `INVALID_DOCTYPE`, `INVALID_ENTITY_REF`, `INVALID_CHAR_REF`, `DUPLICATE_ATTRIBUTE`, `MISMATCHED_TAG`, `ILLEGAL_CDATA_END_IN_TEXT`, `UNESCAPED_LESS_THAN_IN_ATTR`, `MISSING_ROOT_ELEMENT`, `TRAILING_CONTENT`, `RECURSIVE_ENTITY`",
              "`INPUT_TOO_LARGE`, `DEPTH_LIMIT_EXCEEDED`, `NODE_LIMIT_EXCEEDED`, `ENTITY_EXPANSION_LIMIT_EXCEEDED`, `OUT_OF_MEMORY` (`RangeError`); `INVALID_ARGUMENT` (`TypeError`)",
            ],
            [
              "Markdown (`markdown`)",
              "—",
              "`INPUT_TOO_LARGE`, `NODE_LIMIT_EXCEEDED`, `DEPTH_LIMIT_EXCEEDED`, `OUT_OF_MEMORY` (`RangeError`); `INVALID_ARGUMENT` (`TypeError`)",
            ],
          ],
        },
        {
          type: "code",
          lang: "js",
          code: `// {{c_err_parse}}
try {
  YAML.parse("a:\\n\\tb: 1");
} catch (err) {
  console.error(err.name, err.code, err.format, err.line, err.column, err.offset);
  // SyntaxError TAB_INDENTATION yaml 2 1 3
}

try {
  TOML.parse("port = 80\\nport = 90\\n");
} catch (err) {
  console.error(err instanceof SyntaxError, err.code, err.line, err.message);
  // true DUPLICATE_KEY 2 "TOML [DUPLICATE_KEY] at 2:5: duplicate key or redefined table"
}

// {{c_err_stringify}}
try {
  TOML.stringify("not-an-object");
} catch (err) {
  console.error(err.name, err.code, err.format);
  // TypeError TOP_LEVEL_NOT_OBJECT toml
}

// {{c_err_plugins}}
try {
  XML.parse("<root>\\n  <a>\\n  </b>\\n</root>");
} catch (err) {
  console.error(err instanceof SyntaxError, err.code, err.format, err.line, err.column);
  // true MISMATCHED_TAG xml 3 6
}

try {
  KDL.parse("parent {\\n  child 1\\n");
} catch (err) {
  console.error(err instanceof SyntaxError, err.code, err.format, err.line);
  // true UNCLOSED_BLOCK kdl 3
}

try {
  Markdown.toHtml("ok\\n" + "> ".repeat(280) + "x");
} catch (err) {
  console.error(err instanceof RangeError, err.code, err.format, err.line);
  // true DEPTH_LIMIT_EXCEEDED markdown 2
}

// {{c_err_validate}}
if (!YAML.validate(rawYaml) || !TOML.validate(rawToml) || !KDL.validate(rawKdl) || !XML.validate(rawXml)) {
  console.warn("Invalid payload");
}`,
        },
        { type: "heading", text: "{{h_convert}}" },
        { type: "prose", text: "{{p_convert}}" },
        {
          type: "code",
          lang: "yaml",
          code: `# data.yaml
app:
  name: z-run
  version: "0.1.60"
  enabled: true
  retries: 3
  features:
    - yaml
    - toml`,
        },
        {
          type: "code",
          lang: "js",
          code: `// {{c_conv_js_title}}
const inputPath = os.args[0] || "data.yaml";
const outputPath = os.args[1] || "data.toml";

try {
  const rawYaml = os.readFile(inputPath);
  const data = YAML.parse(rawYaml);
  const toml = TOML.stringify(data);

  if (!TOML.validate(toml)) {
    throw new Error("Generated TOML failed TOML 1.0.0 validation");
  }

  os.writeFile(outputPath, toml);
  console.log(\`OK: \${inputPath} -> \${outputPath}\`);
} catch (err) {
  const loc = err.line ? \` at \${err.line}:\${err.column}\` : "";
  const code = err.code ? \` [\${err.code}]\` : "";
  console.error(\`\${err.name}\${code}\${loc}: \${err.message}\`);
  throw err;
}`,
        },
        {
          type: "code",
          lang: "toml",
          code: `# data.toml ({{c_conv_output}})
[app]
name = "z-run"
version = "0.1.60"
enabled = true
retries = 3
features = ["yaml", "toml"]`,
        },
        {
          type: "code",
          lang: "bash",
          code: `# {{c_conv_init}}
z-run sdk init yaml2toml
cd yaml2toml
# {{c_conv_run}}
z-run sdk check build run -- data.yaml data.toml`,
        },
        { type: "callout", kind: "tip", title: "{{t_conv_title}}", text: "{{t_conv_text}}" },
      ],
    },

    // 10. PARSEARGS
    {
      id: "parseargs",
      group: "stdlib",
      badge: "args = true",
      blocks: [
        { type: "prose", text: "{{p1}}" },
        {
          type: "table",
          headers: ["{{t1_h0}}", "{{t1_h1}}", "{{t1_h2}}"],
          rows: [
            ["Tier 1 — Simple", "ParseArgs.simple(argv, specs)", "{{t1_r0}}"],
            ["Tier 2 — Builder", "new ParseArgs(banner?).banner(...).flag(...).option(...).stopAtPositional(...).parse(argv)", "{{t1_r1}}"],
            ["Tier 3 — Schema", "ParseArgs.parse(argv, schema) / ParseArgs.usage(schema)", "{{t1_r2}}"],
            ["Tier 4 — Commands", "ParseArgs.run(argv, tree) / resolve(argv, tree) / commandUsage(tree, path?)", "{{t1_r3}}"],
          ],
        },
        { type: "heading", text: "{{h_t1}}" },
        { type: "prose", text: "{{p_t1}}" },
        {
          type: "code",
          lang: "js",
          code: `// copy-cli.js — {{c_t1_title}}
const tokens = ParseArgs.simple(os.args, [
  { short: "v", long: "verbose" },
  { short: "o", long: "output", kind: "value" },
]);

let verbose = false;
let output = null;
const files = [];

for (const tok of tokens) {
  switch (tok.type) {
    case "flag":
      if (tok.long === "verbose") verbose = true;
      break;
    case "option":
      if (tok.long === "output") output = tok.value;
      break;
    case "positional":
      files.push(tok.value);
      break;
    case "unknownOption":
    case "missingValue":
    case "unexpectedValue":
      console.error(\`Parse issue (\${tok.type}):\`, JSON.stringify(tok));
      throw new Error(\`Invalid CLI token: \${tok.type}\`);
  }
}

console.log(JSON.stringify({ verbose, output, files }));`,
        },
        {
          type: "code",
          lang: "bash",
          code: `# {{c_t1_run1}}
z-run copy-cli.js -- -vo out.txt -- -archivo.txt
# {"verbose":true,"output":"out.txt","files":["-archivo.txt"]}

# {{c_t1_run2}}
z-run copy-cli.js -- -o
# Parse issue (missingValue): {"type":"missingValue","short":"o","long":"output"}`,
        },
        { type: "heading", text: "{{h_t2}}" },
        { type: "prose", text: "{{p_t2}}" },
        {
          type: "code",
          lang: "js",
          code: `// deploy.js — {{c_t2_title}}
const cli = new ParseArgs()
  .banner("Usage: deploy [options] <target>")
  .flag("dryRun", { short: "n", help: "Preview without executing" })
  .flag("force",  { short: "f", help: "Skip confirmation prompt" })
  .option("env",  { short: "e", valueName: "ENV", help: "Target environment" })
  .stopAtPositional(false)
  .requires("force", "env")
  .conflicts("dryRun", "force");

try {
  const parsed = cli.parse(os.args);
  if (parsed.positionals.length === 0) {
    console.log(cli.usage());
    throw new Error("Missing <target> positional");
  }
  console.log(JSON.stringify({
    flags: parsed.flags,
    options: parsed.options,
    positionals: parsed.positionals,
  }));
} catch (e) {
  if (e.code) {
    console.error(\`Error [\${e.code}]: \${e.message}\`);
    console.error(cli.usage());
  }
  throw e;
}`,
        },
        {
          type: "code",
          lang: "bash",
          code: `z-run deploy.js -- -e staging -f web-01
# {"flags":{"dryRun":false,"force":true},"options":{"env":"staging"},"positionals":["web-01"]}

z-run deploy.js -- -e staging -n -f web-01
# Error [CONFLICTING_OPTIONS]: Option 'dryRun' conflicts with 'force'

z-run deploy.js -- -f web-01
# Error [MISSING_REQUIREMENT]: Option 'force' requires 'env'`,
        },
        { type: "heading", text: "{{h_t3}}" },
        { type: "prose", text: "{{p_t3}}" },
        {
          type: "code",
          lang: "js",
          code: `// build.js — {{c_t3_title}}
const schema = {
  banner: "Usage: build [options] <entry> [files...]",
  flags: {
    port:    { type: "int", short: "p", default: 8080, help: "Dev server port" },
    timeout: { type: "number", default: 30.0, help: "Timeout in seconds" },
    minify:  { type: "boolean", default: true, help: "Minify output (--no-minify)" },
    watch:   { type: "bool", short: "w", default: false, help: "Watch mode" },
    format:  { type: "enum", choices: ["esm", "cjs"], default: "esm" },
    define:  { type: "string", short: "D", multiple: true, valueName: "K=V" },
  },
  positionals: [
    { name: "entry", type: "string", required: true, help: "Entry file" },
    { name: "files", type: "string", rest: true, help: "Extra input files" },
  ],
  conflicts: [["watch", "minify"]],
};

try {
  const { values, positionals, rest, rawPositionals } = ParseArgs.parse(os.args, schema);
  console.log(JSON.stringify({ values, positionals, rest, rawPositionals }));
} catch (e) {
  if (e.code) {
    console.error(\`Error [\${e.code}]: \${e.message}\`);
    console.error(ParseArgs.usage(schema));
  }
  throw e;
}`,
        },
        {
          type: "code",
          lang: "bash",
          code: `z-run build.js -- -p 3000 --no-minify -D A=1 -D B=2 main.js a.js b.js
# {"values":{"port":3000,"timeout":30,"minify":false,"watch":false,"format":"esm","define":["A=1","B=2"]},"positionals":{"entry":"main.js","files":["a.js","b.js"]},"rest":["a.js","b.js"],"rawPositionals":["main.js","a.js","b.js"]}

z-run build.js -- --format=xml main.js
# Error [INVALID_VALUE]: Invalid value 'xml' for 'format'`,
        },
        { type: "heading", text: "{{h_t4}}" },
        { type: "prose", text: "{{p_t4}}" },
        {
          type: "table",
          headers: ["{{tctx_h0}}", "{{tctx_h1}}", "{{tctx_h2}}"],
          rows: [
            ["`ctx.command`", "`string`", "{{tctx_r0}}"],
            ["`ctx.path`", "`string[]`", "{{tctx_r1}}"],
            ["`ctx.args`", "`string[]`", "{{tctx_r2}}"],
            ["`ctx.usage`", "`string`", "{{tctx_r3}}"],
            ["`ctx.values`", "`object`", "{{tctx_r4}}"],
            ["`ctx.positionals`", "`object`", "{{tctx_r5}}"],
            ["`ctx.rest`", "`string[]`", "{{tctx_r6}}"],
            ["`ctx.rawPositionals`", "`string[]`", "{{tctx_r7}}"],
          ],
        },
        {
          type: "code",
          lang: "js",
          code: `// repo-cli.js — {{c_t4_title}}
const tree = {
  name: "repo",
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
            fetch: { type: "boolean", short: "f", default: false, help: "Fetch immediately" },
          },
          positionals: [
            { name: "name", type: "string", required: true },
            { name: "url",  type: "string", required: true },
          ],
          action(ctx) {
            return {
              command: ctx.command,
              path: ctx.path,
              fetch: ctx.values.fetch,
              name: ctx.positionals.name,
              url: ctx.positionals.url,
            };
          },
        },
      ],
    },
    {
      name: "status",
      alias: "st",
      help: "Show working tree status",
      action(ctx) {
        return { command: ctx.command, path: ctx.path, args: ctx.args };
      },
    },
  ],
};

if (os.args.length === 0 || os.args[0] === "--help" || os.args[0] === "-h") {
  console.log(ParseArgs.commandUsage(tree));
} else if (os.args[0] === "--inspect") {
  // {{c_t4_inspect}}
  const info = ParseArgs.resolve(os.args.slice(1), tree);
  console.log(JSON.stringify(info));
} else {
  try {
    const result = ParseArgs.run(os.args, tree);
    console.log(JSON.stringify(result));
  } catch (e) {
    if (e.code) {
      console.error(\`Error [\${e.code}]: \${e.message}\`);
      console.error(ParseArgs.commandUsage(tree, e.field ? [e.field] : undefined));
    }
    throw e;
  }
}`,
        },
        {
          type: "code",
          lang: "bash",
          code: `z-run repo-cli.js -- remote a -f origin https://example.com/repo.git
# {"command":"add","path":["remote","add"],"fetch":true,"name":"origin","url":"https://example.com/repo.git"}

z-run repo-cli.js -- --inspect remote a -f origin https://example.com/repo.git
# {"command":"add","path":["remote","add"],"args":["-f","origin",...],"node":{...},"usage":"..."}

z-run repo-cli.js -- --help
# Usage: repo <command> ...

z-run repo-cli.js -- remote
# Error [MISSING_SUBCOMMAND]: Missing subcommand for 'remote'`,
        },
        { type: "heading", text: "{{h_err}}" },
        { type: "prose", text: "{{p_err}}" },
        {
          type: "table",
          headers: ["e.code", "Tiers", "{{t2_h2}}"],
          rows: [
            ["UNKNOWN_OPTION", "2, 3, 4", "{{t2_r0}}"],
            ["MISSING_VALUE", "2, 3, 4", "{{t2_r1}}"],
            ["UNEXPECTED_VALUE", "2, 3, 4", "{{t2_r2}}"],
            ["INVALID_VALUE", "3, 4", "{{t2_r3}}"],
            ["MISSING_REQUIRED_FLAG", "3, 4", "{{t2_r4}}"],
            ["MISSING_REQUIRED_POSITIONAL", "3, 4", "{{t2_r5}}"],
            ["TOO_MANY_POSITIONALS", "3, 4", "{{t2_r6}}"],
            ["MISSING_REQUIREMENT", "2, 3, 4", "{{t2_r7}}"],
            ["CONFLICTING_OPTIONS", "2, 3, 4", "{{t2_r8}}"],
            ["MISSING_SUBCOMMAND", "4", "{{t2_r9}}"],
            ["TypeError (INVALID_SCHEMA)", "2, 3, 4", "{{t2_r10}}"],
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
    console.error(\`Error [\${e.code}]: \${e.message}\`);
    console.error({ field: e.field, option: e.option, raw: e.raw, related: e.related });
    console.error(ParseArgs.usage(schema));
  }
  throw e;
}`,
        },
        { type: "callout", kind: "tip", title: "{{tip_title}}", text: "{{tip_text}}" },
      ],
    },

    // 11. VOCA
    {
      id: "voca",
      group: "stdlib",
      badge: "-Dvoca=true",
      blocks: [
        { type: "prose", text: "{{p1}}" },
        {
          type: "code",
          lang: "js",
          code: `Voca.slugify("Café del Mar!");                           // "cafe-del-mar"
Voca.camelCase("bird flight");                           // "birdFlight"
Voca.kebabCase("HelloWorldJS");                          // "hello-world-js"
Voca.sprintf("{{s_fmt}}", "Ana", 3, 0.5);
// "{{s_fmt_out}}"

Voca.countWhere("{{s_count_in}}", (c) => Voca.isAlpha(c));    // {{s_count_out}}
Voca.escapeHtml("{{s_html_in}}");                         // "{{s_html_out}}"

// {{c_chain}}
const out = Voca.chain("{{s_chain_in}}")
  .trim()
  .slugify()
  .value(); // "{{s_chain_out}}"`,
        },
      ],
    },

    // 11b. QR CODE (z-libqr, optional plugin)
    {
      id: "qr",
      group: "stdlib",
      badge: "Tiers 1–3 · SVG & PNG",
      blocks: [
        { type: "prose", text: "{{p1}}" },
        { type: "callout", kind: "info", title: "{{i_enable_title}}", text: "{{i_enable_text}}" },
        {
          type: "image",
          src: "./assets/qr-website.png",
          alt: "QR code generated by z-run linking to https://carlos-sweb.github.io/z-run/",
          width: 200,
          height: 200,
          title: "{{img_title}}",
          caption: "{{img_caption}}",
        },
        {
          type: "code",
          lang: "javascript",
          code: `// {{c_png_demo}}
const png = Qr.toPng("https://carlos-sweb.github.io/z-run/", {
  ecc: "M",
  quietZone: 4,
  scale: 8,
  dotShape: "rounded",
  eyeShape: "rounded",
  foreground: "#000000FF",
  background: "#FFFFFFFF",
});
os.writeFile("assets/qr-website.png", png); // 5,754 bytes (296x296 RGBA PNG)`,
        },
        { type: "heading", text: "{{h_tiers}}" },
        { type: "prose", text: "{{p_tiers}}" },
        {
          type: "table",
          headers: ["{{tt_h0}}", "{{tt_h1}}", "{{tt_h2}}", "{{tt_h3}}", "{{tt_h4}}"],
          rows: [
            ["Qr.t1 / tier: 1", "v1–v6", "21×21 → 41×41", "maxVersion = 6", "{{tt_r1}}"],
            ["Qr.t2 / tier: 2", "v1–v10", "21×21 → 57×57", "maxVersion = 10", "{{tt_r2}}"],
            ["Qr.t3 / tier: 3 (default)", "v1–v40", "21×21 → 177×177", "maxVersion = 40", "{{tt_r3}}"],
          ],
        },
        { type: "heading", text: "{{h_encode}}" },
        { type: "prose", text: "{{p_encode}}" },
        {
          type: "code",
          lang: "javascript",
          code: `// {{c_enc_basic}}
const m = Qr.encode("https://carlos-sweb.github.io/z-run/");
console.log(m.version, m.size, m.ecc, m.mask, m.mode, m.modules.length);

// {{c_enc_tier}}
const m1 = Qr.t1.encode("HOLA-123", { ecc: "H" });
const m2 = Qr.encode("ABC123日本語", {
  tier: 2,          // 1 | 2 | 3 (default 3)
  ecc: "Q",         // "L" | "M" | "Q" | "H"
  version: 0,       // 0 = auto, 1..40 = forced
  mask: -1,         // -1 = auto, 0..7 = forced
  kanji: true,      // JIS X 0208 Kanji mode
  optimize: true,   // DP multi-mode optimizer
  fnc1: "none",     // "none" | "first" (GS1) | "second" (AIM)
  eci: null,        // 0..999999
});`,
        },
        { type: "heading", text: "{{h_render}}" },
        { type: "prose", text: "{{p_render}}" },
        {
          type: "table",
          headers: ["{{tr_h0}}", "{{tr_h1}}", "{{tr_h2}}", "{{tr_h3}}"],
          rows: [
            ["quietZone", "0..255", "4", "{{tr_r0}}"],
            ["scale", "1..255", "8", "{{tr_r1}}"],
            ["dotShape", "\"square\" | \"rounded\"", "\"square\"", "{{tr_r2}}"],
            ["eyeShape", "\"square\" | \"rounded\"", "\"square\"", "{{tr_r3}}"],
            ["foreground", "\"#RRGGBB[AA]\" | u32", "\"#000000FF\"", "{{tr_r4}}"],
            ["background", "\"#RRGGBB[AA]\" | u32", "\"#FFFFFFFF\"", "{{tr_r5}}"],
          ],
        },
        {
          type: "code",
          lang: "javascript",
          code: `// {{c_svg_direct}}
const svg = Qr.toSvg("https://carlos-sweb.github.io/z-run/", {
  ecc: "M",
  quietZone: 4,
  scale: 10,
  dotShape: "rounded",
  eyeShape: "rounded",
  foreground: "#111827FF",
  background: "#FFFFFFFF",
});
os.writeFile("qr.svg", svg);

// {{c_ascii}}
console.log(Qr.t1.toAscii("z-run", { quietZone: 2, invert: false }));`,
        },
        { type: "callout", kind: "info", title: "{{w_png_title}}", text: "{{w_png_text}}" },
        { type: "heading", text: "{{h_seq}}" },
        { type: "prose", text: "{{p_seq}}" },
        {
          type: "code",
          lang: "javascript",
          code: `// {{c_seq}}
const seq = Qr.t2.encodeSequence("LONG PAYLOAD ".repeat(40), {
  ecc: "L",
  symbolCount: 0, // 0 = auto (1..16), or forced 1..16
});
console.log(seq.count, seq.parity);
seq.symbols.forEach((sym, i) => {
  os.writeFile(\`part-\${i + 1}.svg\`, Qr.t2.toSvg(sym, { scale: 6 }));
});`,
        },
        { type: "heading", text: "{{h_decode}}" },
        { type: "prose", text: "{{p_decode}}" },
        {
          type: "code",
          lang: "javascript",
          code: `// {{c_dec_a}}
const encoded = Qr.t1.encode("HELLO WORLD", { ecc: "H" });
const decoded = Qr.t1.decode(encoded.modules, encoded.size);
console.log(decoded.text);            // "HELLO WORLD"
console.log(decoded.version, decoded.ecc, decoded.errorsCorrected);

// {{c_dec_b}}
// const res = Qr.decodeImage(grayUint8Array, width, height);
// console.log(res.text, res.structuredAppend, res.eci, res.fnc1);`,
        },
        { type: "heading", text: "{{h_api}}" },
        {
          type: "table",
          headers: ["{{ta_h0}}", "{{ta_h1}}"],
          rows: [
            ["Qr.encode(data, opts?)", "{{ta_r0}}"],
            ["Qr.encodeSequence(data, opts?)", "{{ta_r1}}"],
            ["Qr.toSvg(dataOrMatrix, opts?)", "{{ta_r2}}"],
            ["Qr.toPng(dataOrMatrix, opts?)", "{{ta_r3}}"],
            ["Qr.toAscii(dataOrMatrix, opts?)", "{{ta_r4}}"],
            ["Qr.decode(modules, size)", "{{ta_r5}}"],
            ["Qr.decodeImage(pixels, w, h)", "{{ta_r6}}"],
            ["Qr.t1 / Qr.t2 / Qr.t3", "{{ta_r7}}"],
          ],
        },
        { type: "callout", kind: "info", title: "{{i_repo_title}}", text: "{{i_repo_text}}" },
      ],
    },

    // 12. ECMASCRIPT 2025 & TEMPORAL
    // 11c. FETCH API (z-fetch, optional plugin)
    {
      id: "fetch",
      group: "stdlib",
      badge: "WHATWG Fetch · TLS 1.3",
      blocks: [
        { type: "prose", text: "{{p1}}" },
        { type: "callout", kind: "info", title: "{{i_enable_title}}", text: "{{i_enable_text}}" },
        { type: "heading", text: "{{h_basic}}" },
        { type: "prose", text: "{{p_basic}}" },
        {
          type: "code",
          lang: "javascript",
          code: `// {{c_get}}
const res = await fetch("https://api.github.com/repos/carlos-sweb/z-fetch", {
  headers: { "User-Agent": "z-run" },
});
if (res.ok) {
  const data = await res.json();
  console.log(res.status, data.full_name, data.stargazers_count);
}

// {{c_post}}
const h = new Headers({ "Content-Type": "application/json" });
h.set("X-Client", "z-run");

const created = await fetch("https://httpbin.org/post", {
  method: "POST",
  headers: h,
  body: JSON.stringify({ runtime: "z-run", fetch: "z-fetch" }),
  redirect: "follow", // "follow" | "manual" | "error"
});
console.log(created.status, created.headers.get("content-type"));
console.log(await created.text());`,
        },
        { type: "heading", text: "{{h_api}}" },
        {
          type: "table",
          headers: ["{{ta_h0}}", "{{ta_h1}}"],
          rows: [
            ["fetch(url, init?)", "{{ta_r0}}"],
            ["res.status / ok / redirected / url", "{{ta_r1}}"],
            ["res.text() / json() / bytes()", "{{ta_r2}}"],
            ["res.headers.get() / has() / getSetCookie()", "{{ta_r3}}"],
            ["new Headers(init?)", "{{ta_r4}}"],
            ["integrity: \"sha256-...\"", "{{ta_r5}}"],
            ["data:[mime][;base64],...", "{{ta_r6}}"],
          ],
        },
        { type: "heading", text: "{{h_repo}}" },
        { type: "prose", text: "{{p_repo}}" },
      ],
    },

    // 11c-2. SHELL (z-shell, optional plugin)
    {
      id: "shell",
      group: "stdlib",
      badge: "z-shell v0.1.0",
      blocks: [
        { type: "prose", text: "{{p1}}" },
        { type: "callout", kind: "info", title: "{{i_enable_title}}", text: "{{i_enable_text}}" },
        { type: "heading", text: "{{h_template}}" },
        {
          type: "code",
          lang: "js",
          code: `// {{c_safe}}
const userInput = "my file; rm -rf / && $(whoami)";
const safeOut = await Shell\`echo \${userInput}\`.text();

// {{c_raw}}
const pipe = Shell.raw("| cat");
const out = await Shell\`echo "dir: $(pwd)" \${pipe}\`.cwd("/tmp").text();

// {{c_arr}}
const files = ["a.txt", "b; rm -rf /", "c.txt"];
console.log(await Shell\`echo \${files}\`.text());`,
        },
        { type: "heading", text: "{{h_fluent}}" },
        {
          type: "code",
          lang: "js",
          code: `// {{c_script}}
const lines = await os.shell("mkdir -p demo && cd demo && ls -1").cwd("/tmp").lines();
const data  = await os.shell('echo \\'{"ok":true,"n":42}\\'').json();
const bytes = await os.shell("echo -n AB").bytes(); // Uint8Array

// {{c_argv}}
const res = await os.shell(["grep", "zig"])
  .stdin("rust\\nzig 0.17\\nc\\n")
  .env({ LC_ALL: "C", DEBUG: undefined }) // {{c_unset}}
  .timeout(5000)
  .maxOutput(1024 * 1024)
  .pipefail()
  .nothrow();

console.log(res.exitCode, res.ok, res.text());

// {{c_sync}}
const quick = Shell\`echo sync-ok\`.sync();`,
        },
        { type: "heading", text: "{{h_errors}}" },
        { type: "prose", text: "{{p_errors}}" },
        {
          type: "code",
          lang: "js",
          code: `// {{c_err_try}}
try {
  await Shell\`ls /ruta/inexistente\`.timeout(3000);
} catch (err) {
  if (err instanceof ShellError) {
    if (err.errCode === 0) {
      // {{c_err_exit}}
      console.error("exit:", err.exitCode, "stderr:", err.stderrText());
    } else {
      // {{c_err_engine}}
      console.error("engine error:", err.errCode, err.errString);
    }
  }
}

// {{c_err_nothrow}}
const res = await os.shell("false | true").pipefail().nothrow();
if (!res.ok) {
  console.warn("failed with code", res.exitCode, res.stderrText());
}`,
        },
        {
          type: "table",
          headers: ["{{te_h0}}", "{{te_h1}}"],
          rows: [
            ["0 (ZSHELL_OK)", "{{te_r0}}"],
            ["2 (NOT_FOUND) / 3 (ACCESS_DENIED)", "{{te_r1}}"],
            ["4 (TIMEOUT)", "{{te_r2}}"],
            ["5 (SYNTAX)", "{{te_r3}}"],
            ["6 (OUTPUT_LIMIT_EXCEEDED)", "{{te_r4}}"],
            ["1 (INVALID_ARG) / 8-10 (IO / SPAWN / CWD)", "{{te_r5}}"],
          ],
        },
        { type: "heading", text: "{{h_api}}" },
        {
          type: "table",
          headers: ["{{ta_h0}}", "{{ta_h1}}"],
          rows: [
            ["Shell`...`", "{{ta_r0}}"],
            ["os.shell(script | argv[], opts?)", "{{ta_r1}}"],
            ["Shell.raw(str) / Shell.escape(str)", "{{ta_r2}}"],
            ["Shell.cwd(p) / Shell.env(o) / Shell.throws(b)", "{{ta_r3}}"],
            [".cwd() / .env() / .clearEnv()", "{{ta_r4}}"],
            [".stdin(str|Uint8Array) / .stdinInherit()", "{{ta_r5}}"],
            [".timeout(ms) / .maxOutput(n) / .truncate()", "{{ta_r6}}"],
            [".pipefail() / .quiet() / .inherit() / .nothrow()", "{{ta_r7}}"],
            [".text() / .lines() / .json() / .bytes() / .sync()", "{{ta_r8}}"],
            ["ShellError (exitCode, signal, errCode, stdout, stderr)", "{{ta_r9}}"],
          ],
        },
        { type: "heading", text: "{{h_repo}}" },
        { type: "prose", text: "{{p_repo}}" },
      ],
    },

    // 11d. DOM ENGINE (z-dom + z-html + z-css, optional plugin)
    {
      id: "dom",
      group: "stdlib",
      badge: "HTML5 + CSS 2026",
      blocks: [
        { type: "prose", text: "{{p1}}" },
        { type: "callout", kind: "info", title: "{{i_enable_title}}", text: "{{i_enable_text}}" },

        { type: "heading", text: "{{h_modes}}" },
        { type: "prose", text: "{{p_modes}}" },
        {
          type: "table",
          headers: ["{{tm_h0}}", "{{tm_h1}}", "{{tm_h2}}"],
          rows: [
            ["DOM.parse(html)", "{{tm_r0_iso}}", "{{tm_r0_use}}"],
            ["DOM.mount(html)", "{{tm_r1_iso}}", "{{tm_r1_use}}"],
            ["DOM.createSandbox(html, opts)", "{{tm_r2_iso}}", "{{tm_r2_use}}"],
          ],
        },

        { type: "heading", text: "{{h_basic}}" },
        { type: "prose", text: "{{p_basic}}" },
        {
          type: "code",
          lang: "javascript",
          code: `// {{c_mount}}
DOM.mount(\`<!DOCTYPE html>
<html><head><style>
  :root { --accent: #ff6347; }
  #app .card.active { color: var(--accent); width: calc(100px + 24px); }
</style></head>
<body>
  <section id="app"><div class="card">Inicial</div></section>
</body></html>\`);

// {{c_mutate}}
const card = document.querySelector("#app .card");
card.classList.add("active");
card.setAttribute("data-ready", "true");
card.innerHTML = '<p class="msg">Hola desde z-dom</p>';

// {{c_style}}
const cs = getComputedStyle(card);
console.log("color:", cs.color, "width:", cs.width); // rgb(255, 99, 71) 124px

// {{c_events}}
document.getElementById("app").addEventListener("click", (e) => {
  console.log("bubble en #app, target:", e.target.tagName);
});
card.dispatchEvent(new CustomEvent("click", { bubbles: true, detail: { ok: true } }));`,
        },

        { type: "heading", text: "{{h_sandbox}}" },
        { type: "prose", text: "{{p_sandbox}}" },
        { type: "callout", kind: "tip", title: "{{i_exec_eval_title}}", text: "{{i_exec_eval_text}}" },
        {
          type: "table",
          headers: ["{{tsb_h0}}", "{{tsb_h1}}"],
          rows: [
            ["opts.url", "{{tsb_o_url}}"],
            ["opts.css", "{{tsb_o_css}}"],
            ["opts.globals", "{{tsb_o_globals}}"],
            ["opts.runScripts", "{{tsb_o_scripts}}"],
            ["sb.exec(code)", "{{tsb_m_exec}}"],
            ["sb.eval(expr)", "{{tsb_m_eval}}"],
            ["sb.setGlobal(name, value)", "{{tsb_m_setg}}"],
            ["sb.html()", "{{tsb_m_html}}"],
            ["sb.getComputedStyle(sel, prop)", "{{tsb_m_css}}"],
            ["sb.destroy()", "{{tsb_m_destroy}}"],
          ],
        },

        { type: "heading", text: "{{h_rec1}}" },
        { type: "prose", text: "{{p_rec1}}" },
        {
          type: "code",
          lang: "javascript",
          code: `// {{c_r1_read}}
const umbrellaSrc = os.readFile("umbrella.js");
// {{c_r1_alt}}
// const umbrellaSrc = await (await fetch("https://cdn.jsdelivr.net/npm/umbrellajs@3.3.3/umbrella.min.js")).text();

const sb = DOM.createSandbox(\`<!DOCTYPE html>
<html><head><style>
  :root { --accent: rgb(255, 99, 71); }
  #hero { color: var(--accent); width: calc(100px + 24px); }
</style></head>
<body>
  <div id="hero"><span id="msg">Inicial</span><button id="btn">Go</button></div>
</body></html>\`);

// {{c_r1_inject}}
sb.exec(umbrellaSrc);

// {{c_r1_run}}
sb.exec(\`
  var clicks = 0;
  u("#hero").addClass("active").attr("data-lib", "umbrella");
  u("#msg").text("Hola UmbrellaJS");
  u("#btn").on("click", function () { clicks++; });
  u("#btn").trigger("click");
  globalThis.__out = { msg: u("#msg").text(), clicks: clicks, hasOs: typeof os };
\`);

// {{c_r1_readback}}
const res = sb.eval("globalThis.__out");
console.log(res); // { msg: "Hola UmbrellaJS", clicks: 1, hasOs: "undefined" }
console.log(sb.getComputedStyle("#hero", "color"), sb.getComputedStyle("#hero", "width"));
console.log("host u:", typeof u); // "undefined"
sb.destroy();`,
        },

        { type: "heading", text: "{{h_rec2}}" },
        { type: "prose", text: "{{p_rec2}}" },
        {
          type: "code",
          lang: "javascript",
          code: `const sb = DOM.createSandbox(\`<!DOCTYPE html>
<html><body><h1 id="title"></h1><ul id="list"></ul></body></html>\`, {
  globals: { PAGE_TITLE: "Catálogo z-run" },
});

// {{c_r2_set}}
sb.setGlobal("ITEMS", [
  { name: "z-html", speed: "108 MB/s" },
  { name: "z-css", speed: "96 MB/s" },
  { name: "z-dom", speed: "WPT OK" },
]);

// {{c_r2_render}}
sb.exec(\`
  document.getElementById("title").textContent = PAGE_TITLE;
  const ul = document.getElementById("list");
  for (const item of ITEMS) {
    const li = document.createElement("li");
    li.textContent = item.name + " — " + item.speed;
    ul.appendChild(li);
  }
\`);

const renderedHtml = sb.html();
console.log(renderedHtml);
sb.destroy();`,
        },

        { type: "heading", text: "{{h_rec3}}" },
        { type: "prose", text: "{{p_rec3}}" },
        {
          type: "code",
          lang: "javascript",
          code: `async function scrapeLinks(url) {
  const res = await fetch(url);
  const html = await res.text();

  // {{c_r3_safe}}
  const sb = DOM.createSandbox(html, { url, runScripts: false });
  const links = sb.eval(\`
    document.querySelectorAll("a[href]").map((a) => ({
      text: a.textContent.trim(),
      href: a.getAttribute("href"),
    }))
  \`);
  sb.destroy();
  return links;
}

scrapeLinks("https://carlos-sweb.github.io/z-run/").then((links) => {
  console.log("Links:", links.length);
});`,
        },

        { type: "heading", text: "{{h_rec4}}" },
        { type: "prose", text: "{{p_rec4}}" },
        {
          type: "code",
          lang: "javascript",
          code: `const untrustedHtml = \`<!DOCTYPE html>
<html><body>
  <p id="status">init</p>
  <script>
    Object.prototype.hacked = "pwned";
    document.getElementById("status").textContent =
      "os=" + (typeof os) + ",fetch=" + (typeof fetch);
  </script>
</body></html>\`;

const sb = DOM.createSandbox(untrustedHtml, { runScripts: true });

console.log("sandbox status:", sb.eval('document.getElementById("status").textContent'));
// -> "os=undefined,fetch=undefined"
console.log("host polluted?:", ({}).hacked); // undefined
console.log("host os ok?:", typeof os);      // "object"

// {{c_r4_catch}}
try {
  sb.eval('(function(){ throw new Error("boom"); })()');
} catch (err) {
  console.log("capturado en host:", err.message);
}
sb.destroy();`,
        },

        { type: "heading", text: "{{h_api}}" },
        {
          type: "table",
          headers: ["{{ta_h0}}", "{{ta_h1}}"],
          rows: [
            ["DOM.parse(html) / DOM.mount(html)", "{{ta_r0}}"],
            ["DOM.createSandbox(html, opts)", "{{ta_r6}}"],
            ["querySelector / querySelectorAll / matches / closest", "{{ta_r1}}"],
            ["createElement / DocumentFragment / insertAdjacentHTML / normalize", "{{ta_r2}}"],
            ["getComputedStyle(el) / el.style (CSSStyleDeclaration)", "{{ta_r3}}"],
            ["EventTarget / window.load / DOMContentLoaded / AbortController", "{{ta_r4}}"],
            ["MutationObserver / ShadowRoot (<slot>) / Range", "{{ta_r7}}"],
            ["UmbrellaJS / Cash-DOM / Zepto", "{{ta_r5}}"],
          ],
        },

        { type: "heading", text: "{{h_repo}}" },
        { type: "prose", text: "{{p_repo}}" },
      ],
    },

    // 11e. WEB SCRAPING GUIDE (fetch + z-dom)
    {
      id: "scraping",
      group: "stdlib",
      badge: "fetch + z-dom",
      blocks: [
        { type: "prose", text: "{{p1}}" },
        { type: "callout", kind: "info", title: "{{i_setup_title}}", text: "{{i_setup_text}}" },

        { type: "heading", text: "{{h_step0}}" },
        { type: "prose", text: "{{p_step0}}" },
        {
          type: "code",
          lang: "bash",
          code: `mkdir my-scraper && cd my-scraper
z-run sdk install
z-run sdk init scraper
# {{c_edit_app}}
z-run sdk check build-static run`,
        },

        { type: "heading", text: "{{h_simple}}" },
        { type: "prose", text: "{{p_simple}}" },
        {
          type: "code",
          lang: "javascript",
          code: `async function scrapeSite(url) {
  // {{c_fetch}}
  const res = await fetch(url, {
    headers: { "User-Agent": "z-run-scraper/1.0 (+https://carlos-sweb.github.io/z-run/)" },
    timeoutMs: 10000,
    maxBodyBytes: 5 * 1024 * 1024,
  });
  if (!res.ok) throw new Error("HTTP " + res.status + " en " + url);

  const html = await res.text();

  // {{c_sandbox}}
  const sb = DOM.createSandbox(html, { url: res.url, runScripts: false });

  // {{c_extract}}
  const data = sb.eval(\`({
    title: (document.querySelector("title")?.textContent || "").trim(),
    description: document.querySelector('meta[name="description"]')?.getAttribute("content") || "",
    headings: document.querySelectorAll("h1, h2").map((h) => h.textContent.trim()).filter(Boolean),
    links: document.querySelectorAll("a[href]").map((a) => ({
      text: a.textContent.trim(),
      href: a.getAttribute("href"),
    })).filter((l) => l.text.length > 0),
  })\`);

  // {{c_cleanup}}
  sb.destroy();
  return data;
}

const result = await scrapeSite("https://carlos-sweb.github.io/z-run/");
console.log("Title:", result.title);
console.log("Links:", result.links.length);
os.writeFile("scraped.json", JSON.stringify(result, null, 2));`,
        },

        { type: "heading", text: "{{h_cards}}" },
        { type: "prose", text: "{{p_cards}}" },
        {
          type: "code",
          lang: "javascript",
          code: `function extractCatalog(html) {
  const sb = DOM.createSandbox(html, { runScripts: false });
  const items = sb.eval(\`
    document.querySelectorAll("article.product").map((card) => ({
      id: card.getAttribute("data-id") || "",
      name: (card.querySelector("h2.name")?.textContent || "").trim(),
      price: (card.querySelector(".price")?.textContent || "").trim(),
      inStock: !card.classList.contains("out-of-stock"),
      url: card.querySelector("a.buy")?.getAttribute("href") || "",
    }))
  \`);
  sb.destroy();
  return items;
}`,
        },

        { type: "heading", text: "{{h_batch}}" },
        { type: "prose", text: "{{p_batch}}" },
        {
          type: "code",
          lang: "javascript",
          code: `async function scrapeMany(urls) {
  const results = [];
  for (const url of urls) {
    const res = await fetch(url, { timeoutMs: 10000 });
    if (!res.ok) continue;
    const sb = DOM.createSandbox(await res.text(), { url, runScripts: false });
    results.push({
      url,
      title: sb.eval('(document.querySelector("title")?.textContent || "").trim()'),
      links: sb.eval('document.querySelectorAll("a[href]").length'),
    });
    sb.destroy(); // {{c_batch_free}}
  }
  return results;
}`,
        },

        { type: "heading", text: "{{h_tips}}" },
        {
          type: "table",
          headers: ["{{tt_h0}}", "{{tt_h1}}"],
          rows: [
            ["runScripts: false", "{{tt_r0}}"],
            ["sb.destroy()", "{{tt_r1}}"],
            ["timeoutMs / maxBodyBytes", "{{tt_r2}}"],
            ["User-Agent & robots.txt", "{{tt_r3}}"],
            ["SPAs (CSR)", "{{tt_r4}}"],
          ],
        },
      ],
    },

    // 12. ECMASCRIPT ENGINE
    {
      id: "ecmascript",
      group: "engine",
      badge: "100% Test262",
      blocks: [
        {
          type: "table",
          headers: ["{{t_h0}}", "{{t_h1}}", "{{t_h2}}"],
          rows: [
            ["{{t_k0}}", "100.0%", "{{t_r0}}"],
            ["Temporal (4,611 / 4,611)", "100.0%", "`PlainDate`, `PlainTime`, `PlainDateTime`, `PlainYearMonth`, `PlainMonthDay`, `Instant`, `Duration`, `ZonedDateTime`."],
            ["RegExp (1,878 / 1,878)", "100.0%", "{{t_r2}}"],
            ["ES2025 Built-ins", "100.0%", "Iterator helpers (`.map`, `.filter`, `.take`, `.toArray`), `DisposableStack`, `Uint8Array` Base64/Hex, `ResizableArrayBuffer`, `ImmutableArrayBuffer`, `ShadowRealm`, `Proxy`, `Atomics.waitAsync`."],
          ],
        },
        {
          type: "code",
          lang: "js",
          code: `// {{c_temp}}
const today = Temporal.PlainDate.from("2026-12-10");
const due = today.add({ days: 14 });
console.log(due.toString()); // 2026-12-24

// {{c_re}}
const lowerOnly = /^[\\p{L}--\\p{Lu}]+$/v;
console.log(lowerOnly.test("hello"), lowerOnly.test("Hello")); // true false

// {{c_iter}}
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
      badge: "Zero-FFI",
      blocks: [
        { type: "prose", text: "{{p1}}" },
        {
          type: "cards",
          items: [
            { title: "{{card1_title}}", desc: "{{card1_desc}}" },
            { title: "{{card2_title}}", desc: "{{card2_desc}}" },
            { title: "{{card3_title}}", desc: "{{card3_desc}}" },
            { title: "{{card4_title}}", desc: "{{card4_desc}}" },
          ],
        },
        { type: "heading", text: "{{h_sig}}" },
        { type: "prose", text: "{{p_sig}}" },
        {
          type: "table",
          headers: ["{{t1_h0}}", "{{t1_h1}}", "{{t1_h2}}"],
          rows: [
            ["JSValue.fromNumber(f64)", "number", "{{t1_r0}}"],
            ["JSValue.fromBool(bool)", "boolean", "{{t1_r1}}"],
            ["interp.gcNewString(slice)", "string", "{{t1_r2}}"],
            ["interp.gcNewObject() / gcNewArray()", "Object / Array", "{{t1_r3}}"],
            ["interp.gcNewArrayBuffer(len)", "ArrayBuffer", "{{t1_r4}}"],
            ["interp.gcNewTypedArray(ab, off, len, .u8)", "Uint8Array", "{{t1_r5}}"],
            ["interp.throwError(.type_error, fmt, args)", "throw TypeError", "{{t1_r6}}"],
          ],
        },
        { type: "heading", text: "{{h_ex1}}" },
        { type: "prose", text: "{{p_ex1}}" },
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

    // {{c_gcstr}}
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
          code: `// {{c_jsbuiltin}}
const parts = hello("john").split(":"); // ["hello", "john"]
console.log(parts[0].toUpperCase(), parts[1]);`,
        },
        { type: "heading", text: "{{h_ex2}}" },
        { type: "prose", text: "{{p_ex2}}" },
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
        { type: "heading", text: "{{h_ex3}}" },
        { type: "prose", text: "{{p_ex3}}" },
        {
          type: "code",
          lang: "zig",
          code: `/// {{c_u8extract}}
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

/// {{c_u8alloc}}
fn bytesToUint8Array(interp: *Interpreter, bytes: []const u8) !JSValue {
    const buf_val = try interp.gcNewArrayBuffer(bytes.len);
    errdefer buf_val.deinit();
    @memcpy(buf_val.asArrayBuffer().value.bytes, bytes);
    return interp.gcNewTypedArray(buf_val, 0, bytes.len, .u8);
}

/// {{c_xor}}
fn xorChecksumNative(ctx: *anyopaque, _: Allocator, _: JSValue, args: []const JSValue) anyerror!JSValue {
    const interp: *Interpreter = @ptrCast(@alignCast(ctx));
    const input = try bytesFromUint8Array(interp, if (args.len > 0) args[0] else JSValue.UNDEFINED);
    var acc: u8 = 0;
    for (input) |b| acc ^= b;
    return JSValue.fromNumber(@floatFromInt(acc));
}

/// {{c_rev}}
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
          code: `// {{c_jsu8}}
const payload = new Uint8Array([0xde, 0xad, 0xbe, 0xef]);
const sum = xorChecksum(payload);        // {{c_jsu8_xor}}
const rev = reverseBytes(payload);       // {{c_jsu8_rev}}
console.log(sum, rev.toHex());           // 206 "efbeadde"`,
        },
        { type: "heading", text: "{{h_bench}}" },
        { type: "prose", text: "{{p_bench1}}" },
        {
          type: "table",
          headers: ["Runtime", "sumSq(10M)", "xor(10MB)", "rev(1MB)"],
          rows: [
            ["pure-zig (ReleaseFast)", "0.000 ms*", "2.750 ms", "0.277 ms"],
            ["z-run + native (Zig)", "0.000 ms*", "2.580 ms", "0.754 ms"],
            ["{{b1_bun}}", "11.415 ms", "3.244 ms", "0.793 ms"],
            ["{{b1_node}}", "19.027 ms", "6.422 ms", "1.212 ms"],
          ],
        },
        { type: "prose", text: "{{p_bench2}}" },
        {
          type: "table",
          headers: ["{{b2_h0}}", "5 × fib(30)", "fib(35)", "Vs pure-zig"],
          rows: [
            ["{{b2_r0_k}}", "10.795 ms", "24.074 ms", "{{b2_r0_v}}"],
            ["{{b2_r1_k}}", "10.554 ms", "24.004 ms", "{{b2_r1_v}}"],
            ["{{b1_bun}}", "28.196 ms", "63.630 ms", "{{b2_r2_v}}"],
            ["{{b2_r3_k}}", "29.000 ms", "65.000 ms", "{{b2_r3_v}}"],
            ["{{b2_r4_k}}", "43.884 ms", "96.948 ms", "{{b2_r4_v}}"],
          ],
        },
        {
          type: "code",
          lang: "bash",
          code: `# {{c_repro}}
cd ~/z-run
zig build example-advanced -Doptimize=ReleaseFast && bash examples/native_advanced/run.sh
zig build example-fib -Doptimize=ReleaseFast && bash examples/native_fib/run.sh`,
        },
        { type: "callout", kind: "tip", title: "{{tip_title}}", text: "{{tip_text}}" },
        { type: "callout", kind: "info", title: "{{info_title}}", text: "{{info_text}}" },
      ],
    },

    // 14. PRECOMPILED SDK (libzrun)
    {
      id: "sdk",
      group: "engine",
      badge: "C-ABI · 3 s",
      blocks: [
        { type: "prose", text: "{{p1}}" },
        { type: "heading", text: "{{h_modes}}" },
        {
          type: "table",
          headers: ["{{t1_h0}}", "{{t1_h1}}", "{{t1_h2}}", "{{t1_h3}}", "{{t1_h4}}"],
          rows: [
            ["static (default)", "libzrun.a (7.6 MB)", "3.01 s", "{{t1_r0_d}}", "{{t1_r0_u}}"],
            ["dynamic", "libzrun.so / .dylib (6.3 MB)", "2.41 s", "libc + rpath", "{{t1_r1_u}}"],
            ["source", "zig build example-*", "~45 s", "{{t1_r2_d}}", "{{t1_r2_u}}"],
          ],
        },
        { type: "callout", kind: "info", title: "{{i1_title}}", text: "{{i1_text}}" },
        { type: "heading", text: "{{h_quick}}" },
        { type: "prose", text: "{{p_quick1}}" },
        {
          type: "code",
          lang: "bash",
          code: `z-run sdk install                      # {{c_sdk_install}}
mkdir my-zrun-app && cd my-zrun-app
z-run sdk init my-app                  # {{c_init_ts}}
z-run sdk check build run              # {{c_build_run}}
z-run sdk build-dynamic run            # {{c_build_dyn}}
z-run sdk check build-static target=all # {{c_build_all}}`,
        },
        { type: "prose", text: "{{p_quick2}}" },
        {
          type: "code",
          lang: "bash",
          code: `[app]
name = "my-app"
entry = "main.zig"
script = "src/app.js"
out_dir = "bin"          # ./bin/my-app (or ./bin/<target>/my-app with target=...)
optimize = "ReleaseFast" # Debug | ReleaseSafe | ReleaseFast | ReleaseSmall
strip = true

[sdk]
version = "0.1.60"
# dir = "zrun-sdk"       # optional: omit to use global ~/.z-run/sdk/v0.1.60 (or $ZRUN_SDK_ROOT)
linkage = "static"       # static (.a/.lib, default) | dynamic (.so portable in ./bin/lib/)

[features]
ts = true                # TypeScript (.ts/.mts/.cts via z-ts)
regex = true             # RegExp (libzregex; false links ~2 KB stub saving ~1.6 MB)
json = true              # ECMA-262 JSON (libzjson v1.0.1; false links ~2.5 KB stub)
temporal = false         # TC39 Temporal + TZDB (false links ~2 KB stub saving ~800 KB+ from core)
yaml = false             # {{c_toml_yaml}}
toml = false             # TOML 1.0 (libztoml v1.0.0; false links ~2.7 KB stub)
crypto = false           # {{c_toml_crypto}}
args = false             # {{c_toml_args}}
voca = false             # Plugin libzvoca (all 69 Voca.* methods + chain)
qr = false               # Plugin libzqr (Qr.* Tiers 1-3, SVG/PNG/ASCII/decode)
fetch = false            # Plugin libzfetch (WHATWG fetch(), Headers, HTTP/1.1 + TLS)
dom = false              # Plugin libzdom (WHATWG DOM Engine: z-html + z-css + querySelector + getComputedStyle)
kdl = false              # Plugin libzkdl (KDL v2.0.0: KDL.parse / validate / format / stringify)
md = false               # Plugin libzmd (CommonMark 0.31.2: Markdown.toHtml / render / parse)
xml = false              # Plugin libzxml (W3C XML 1.0: XML.parse / validate / format / stringify)
shell = false            # Plugin libzshell (Shell\`...\` & os.shell: pipelines, builtins, globs, timeouts)
os = true                # Global os (readFile, readFileBytes, embeddedFiles, writeFile, args, exit)

[embed]
enabled = true           # {{c_toml_embed}}
urls = true              # {{c_emb_urls}}
include = ["."]          # {{c_emb_inc}}
exclude_extensions = ["mp4", "mov", "avi", "mkv", "zip", "tar", "gz"]
exclude_paths = ["assets/videos/**", "secrets.json"]
max_file_mb = 10`,
        },
        { type: "callout", kind: "warning", title: "{{w1_title}}", text: "{{w1_text}}" },
        {
          type: "table",
          headers: ["{{t2_h0}}", "{{t2_h1}}"],
          rows: [
            ["z-run sdk install [ver]", "{{t2_r_install}}"],
            ["z-run sdk list / path / uninstall", "{{t2_r_manage}}"],
            ["z-run sdk init [name] [--local]", "{{t2_r0}}"],
            ["z-run sdk check [--dry-run]", "{{t2_r_check}}"],
            ["z-run sdk check build [run]", "{{t2_r_chkbuild}}"],
            ["z-run sdk build [run]", "{{t2_r1}}"],
            ["z-run sdk build-static [run]", "{{t2_r_static}}"],
            ["z-run sdk build-dynamic [run]", "{{t2_r_dyn}}"],
            ["z-run sdk build --target=all", "{{t2_r_target}}"],
            ["z-run sdk cache-clean", "{{t2_r_clean}}"],
            ["z-run sdk update", "{{t2_r3}}"],
          ],
        },
        { type: "heading", text: "{{h_manual}}" },
        { type: "prose", text: "{{p_manual}}" },
        {
          type: "code",
          lang: "bash",
          code: `my-zrun-app/
├── main.zig          # {{c_tree_main}}
├── src/
│   └── app.js        # {{c_tree_app}}
├── bin/              # ./bin/my-app (or ./bin/<target>/my-app)
└── zrun-sdk/         # {{c_tree_sdk}}
    ├── lib/<target>/libzrun-core.a (+ .so on Linux)
    ├── sdk/zrun_sdk.zig
    └── include/zrun.h`,
        },
        { type: "prose", text: "{{p_step1}}" },
        {
          type: "code",
          lang: "bash",
          code: `mkdir -p my-zrun-app/src && cd my-zrun-app

# {{c_pick_pkg}}
curl -fsSLO https://github.com/carlos-sweb/z-run/releases/download/v0.1.60/zrun-sdk-v0.1.60.tar.gz
mkdir -p ~/.z-run/sdk/v0.1.60 && tar -xzf zrun-sdk-v0.1.60.tar.gz -C ~/.z-run/sdk/v0.1.60`,
        },
        { type: "prose", text: "{{p_step2}}" },
        {
          type: "code",
          lang: "bash",
          code: `cat << 'EOF' > src/app.js
console.log("Hello z-run!");
EOF`,
        },
        { type: "prose", text: "{{p_step3}}" },
        {
          type: "code",
          lang: "bash",
          code: `cat << 'EOF' > main.zig
const std = @import("std");
const zrun = @import("zrun_sdk");
const config = @import("zrun_config");

// Minimal native Zig function example (uncomment to expose to JavaScript).
// For more information, visit https://carlos-sweb.github.io/z-run/#!/es/docs/sdk
// {{c_callconv}}
//
// fn addNative(
//     engine: *zrun.Engine,
//     _: ?*anyopaque,
//     _: zrun.Value,
//     args: [*]const zrun.Value,
//     argc: usize,
// ) callconv(.c) zrun.Value {
//     if (argc < 2) return engine.throwTypeError("add(a, b): expected 2 numbers");
//     const a = args[0].asNumber() orelse return engine.throwTypeError("add(a, b): expected number");
//     const b = args[1].asNumber() orelse return engine.throwTypeError("add(a, b): expected number");
//     return zrun.Value.fromNumber(a + b);
// }

pub fn main(init: std.process.Init) !void {
    const engine = try zrun.Engine.initWithFeatures(config.features);
    defer engine.deinit();

    try engine.setProcessArgs(init);
    try config.registerPlugins(engine);
    // try engine.defineFn("add", 2, addNative, null);
    try engine.evalFile(config.script);
}
EOF`,
        },
        { type: "prose", text: "{{p_step4}}" },
        {
          type: "code",
          lang: "bash",
          code: `# {{c_opt_a}}
zig build-exe -OReleaseFast -fstrip \\
  --dep zrun_sdk -Mroot=main.zig -Mzrun_sdk=$HOME/.z-run/sdk/v0.1.60/sdk/zrun_sdk.zig \\
  $HOME/.z-run/sdk/v0.1.60/lib/x86_64-linux-musl/libzrun-core.a \\
  $HOME/.z-run/sdk/v0.1.60/lib/x86_64-linux-musl/libzregex-stub.a \\
  $HOME/.z-run/sdk/v0.1.60/lib/x86_64-linux-musl/libzjson_stub.a \\
  $HOME/.z-run/sdk/v0.1.60/lib/x86_64-linux-musl/libztemporal_stub.a \\
  $HOME/.z-run/sdk/v0.1.60/lib/x86_64-linux-musl/libzyaml_stub.a \\
  $HOME/.z-run/sdk/v0.1.60/lib/x86_64-linux-musl/libztoml_stub.a \\
  -femit-bin=./my-app

./my-app
# {{c_expected}}
# Hello z-run!`,
        },
        {
          type: "code",
          lang: "zig",
          code: `// {{c_opt_b}}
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
        { type: "callout", kind: "tip", title: "{{tip_title}}", text: "{{tip_text}}" },
        { type: "heading", text: "{{h_local}}" },
        {
          type: "code",
          lang: "bash",
          code: `cd ~/z-run
zig build lib -Doptimize=ReleaseFast                 # {{c_lib_a}}
zig build lib -Dlinkage=dynamic -Doptimize=ReleaseFast # {{c_lib_so}}
zig build lib -Dlinkage=both -Doptimize=ReleaseFast    # {{c_lib_both}}`,
        },
        { type: "heading", text: "{{h_zigex}}" },
        { type: "prose", text: "{{p_zigex}}" },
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
          code: `# {{c_link1}}
zig build-exe -OReleaseFast -fstrip \\
  --dep zrun_sdk -Mroot=main.zig -Mzrun_sdk=zrun-sdk/sdk/zrun_sdk.zig \\
  zrun-sdk/lib/libzrun.a -femit-bin=./my-app

# {{c_link2}}
zig build-exe -OReleaseFast -fstrip -lc \\
  --dep zrun_sdk -Mroot=main.zig -Mzrun_sdk=zig-out/sdk/zrun_sdk.zig \\
  zig-out/lib/libzrun.so -rpath zig-out/lib -femit-bin=./my-app-dyn

# {{c_link3}}
bash examples/sdk_fast_build/bench_build.sh both`,
        },
        { type: "heading", text: "{{h_cabi}}" },
        { type: "prose", text: "{{p_cabi}}" },
        {
          type: "table",
          headers: ["{{t3_h0}}", "{{t3_h1}}"],
          rows: [
            ["{{t3_k0}}", "`zrun_abi_version`, `zrun_create`, `zrun_create_ex`, `zrun_destroy`, `zrun_eval`, `zrun_eval_file`"],
            ["{{t3_k1}}", "`zrun_define_fn`, `zrun_new_function`, `zrun_define_global`"],
            ["{{t3_k2}}", "`zrun_val_undefined`, `zrun_val_null`, `zrun_val_bool`, `zrun_val_number`, `zrun_val_is_*`, `zrun_val_as_*`"],
            ["{{t3_k3}}", "`zrun_string_slice`, `zrun_new_string`, `zrun_uint8array_slice` (zero-copy), `zrun_new_uint8array`"],
            ["{{t3_k5}}", "`zrun_new_object`, `zrun_set_prop`, `zrun_get_prop`, `zrun_object_keys`, `zrun_new_array`, `zrun_array_push`, `zrun_array_len`, `zrun_array_get`"],
            ["{{t3_k6}}", "`zrun_new_external(engine, ptr, type_tag, finalizer)`, `zrun_external_ptr`, `zrun_external_tag`"],
            ["{{t3_k4}}", "`zrun_throw_type_error`, `zrun_throw_range_error`, `zrun_throw_error`, `zrun_new_error_object`, `zrun_new_typed_error(engine, kind, msg, len)` (`ZRUN_ERR_{GENERIC,TYPE,RANGE,SYNTAX}`), `zrun_throw_value`"],
          ],
        },
        {
          type: "code",
          lang: "bash",
          code: `# {{c_demo_c}}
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
        { type: "heading", text: "{{h_plugins}}" },
        { type: "prose", text: "{{p_plugins}}" },
        {
          type: "table",
          headers: ["{{tp_h0}}", "{{tp_h1}}", "{{tp_h2}}", "{{tp_h3}}"],
          rows: [
            ["zrun-sdk (core + all)", "v0.1.60", "9 static incl. Windows + 3 .so", "{{tp_r0}}"],
            ["libzjson.a / .lib / .so / .dll", "v1.0.1", "976 KB (14 targets, 0 C deps)", "{{tp_r11}}"],
            ["libzyaml.a / .lib / .so / .dll", "v1.0.1", "1.4 MB (14 targets, 0 C deps)", "{{tp_r1}}"],
            ["libztoml.a / .lib / .so / .dll", "v1.0.1", "1.1 MB (14 targets, 0 C deps)", "{{tp_r2}}"],
            ["libzdom + libzhtml + libzcss", "v1.0.0 / v0.1.2 / v1.0.1", "23 MB (14 targets, 0 C deps)", "{{tp_r10}}"],
            ["libzfetch.a / .lib / .so / .dll", "v0.1.0", "30 MB (14 targets, 0 C deps)", "{{tp_r9}}"],
            ["libztemporal.a / .lib / .so / .dll", "v0.3.0", "560 KB (14 targets)", "{{tp_r8}}"],
            ["libzregex.a / .lib / .so / .dll", "v1.0.1", "6.3 MB (14 targets)", "{{tp_r6}}"],
            ["libzkdl.a / .lib / .so / .dll", "v0.1.3", "3.4 MB (14 targets, 0 C deps)", "{{tp_r12}}"],
            ["libzmd.a / .lib / .so / .dll", "v1.0.1", "4.1 MB (14 targets, 0 C deps)", "{{tp_r13}}"],
            ["libzxml.a / .lib / .so / .dll", "v0.1.3", "2.7 MB (14 targets, 0 C deps)", "{{tp_r14}}"],
            ["libzshell.a / .lib / .so / .dll", "v0.1.1", "14 targets (0 C deps)", "{{tp_r15}}"],
            ["libzvoca.a / .lib / .so", "v0.4.0", "6.0 MB (12 targets)", "{{tp_r3}}"],
            ["libzargs.a / .lib / .so", "v0.4.0", "908 KB (12 targets)", "{{tp_r4}}"],
            ["libzcrypto.a / .lib / .so", "v0.3.0", "1.5 MB (12 targets)", "{{tp_r5}}"],
            ["libzqr_t{1,2,3}.a / .lib / .so / .dll", "v1.7.0", "4.6 MB (14 targets, pure-Zig PNG)", "{{tp_r7}}"],
          ],
        },
        {
          type: "code",
          lang: "bash",
          code: `# {{c_plugins_link}}
zig build-exe -OReleaseFast -fstrip \\
  --dep zrun_sdk -Mroot=main.zig -Mzrun_sdk=zrun-sdk/sdk/zrun_sdk.zig \\
  libzrun-core.a libzregex.a libzjson.a libztemporal_stub.a \\
  libzyaml.a libztoml.a libzvoca_plugin.a libzvoca.a libzargs_plugin.a libzargs.a libzcrypto_plugin.a libzcrypto.a \\
  -femit-bin=./my-modular-app

# {{c_regex_opts}}
zig build install -Doptimize=ReleaseFast -Dregex-sdk-dir=/path/to/libzregex
zig build install -Doptimize=ReleaseFast -Dregex=false`,
        },
        { type: "callout", kind: "info", title: "{{i2_title}}", text: "{{i2_text}}" },
        { type: "heading", text: "{{h_embed}}" },
        { type: "prose", text: "{{p_embed}}" },
        {
          type: "code",
          lang: "toml",
          code: `[embed]
enabled = true
urls = true              # {{c_emb_urls}}
include = ["."]          # {{c_emb_inc}}
# extensions = ["js", "ts", "json", "yaml", "toml", "kdl", "xml", "md", "csv", "txt", "html", "css", "png", "jpg", "wasm"]
exclude_extensions = ["mp4", "mov", "avi", "mkv", "zip", "tar", "gz"]
exclude_paths = ["assets/videos/**", "secrets.json"]
max_file_mb = 10`,
        },
        {
          type: "table",
          headers: ["{{te_h0}}", "{{te_h1}}", "{{te_h2}}"],
          rows: [
            ["enabled", "false", "{{te_r0}}"],
            ["urls", "true", "{{te_r1}}"],
            ["include", '["."]', "{{te_r2}}"],
            ["extensions", "{{te_def_ext}}", "{{te_r3}}"],
            ["exclude_extensions", "[]", "{{te_r4}}"],
            ["exclude_paths", "[]", "{{te_r5}}"],
            ["max_file_mb", "10", "{{te_r6}}"],
          ],
        },
        {
          type: "code",
          lang: "js",
          code: `// {{c_emb_js}}
import { greet } from "./helper.js";
import ppIs from "https://cdn.jsdelivr.net/npm/pp-is@2.1.0/+esm";

const data = JSON.parse(os.readFile("./data.json"));
const logo = os.readFileBytes("./assets/logo.png"); // Uint8Array
console.log(greet(data.app), ppIs.isString("offline"), logo.length, os.embeddedFiles());`,
        },
        { type: "callout", kind: "tip", title: "{{emb_tip_title}}", text: "{{emb_tip_text}}" },
        { type: "heading", text: "{{h_bench}}" },
        {
          type: "table",
          headers: ["{{b_h0}}", "{{b_h1}}", "sumSq(10M)", "xor(10MB)", "rev(1MB)"],
          rows: [
            ["{{b_r0}}", "—", "0.000 ms", "2.750 ms", "0.277 ms"],
            ["{{b_r1}}", "3.01 s", "0.000 ms", "2.776 ms", "0.534 ms"],
            ["{{b_r2}}", "2.41 s", "0.001 ms", "2.760 ms", "0.550 ms"],
            ["{{b_r3}}", "~45 s", "0.000 ms", "2.580 ms", "0.754 ms"],
            ["{{b_r4}}", "—", "11.415 ms", "3.244 ms", "0.793 ms"],
            ["{{b_r5}}", "—", "19.027 ms", "6.422 ms", "1.212 ms"],
          ],
        },
      ],
    },

    // 20. PLUGINS (THIRD-PARTY C-ABI v1)
    {
      id: "plugins",
      group: "engine",
      badge: "C-ABI v1",
      blocks: [
        { type: "prose", text: "{{p_intro}}" },
        {
          type: "cards",
          items: [
            { title: "{{c1_title}}", desc: "{{c1_desc}}" },
            { title: "{{c2_title}}", desc: "{{c2_desc}}" },
            { title: "{{c3_title}}", desc: "{{c3_desc}}" },
            { title: "{{c4_title}}", desc: "{{c4_desc}}" },
          ],
        },
        { type: "heading", text: "{{h_diff}}" },
        { type: "prose", text: "{{p_diff}}" },
        {
          type: "table",
          headers: ["{{td_h0}}", "{{td_h1}}", "{{td_h2}}", "{{td_h3}}"],
          rows: [
            ["{{td_r0_0}}", "`libmath_c.a`, `libsqlite3.a`, `libzshell.a`", "{{td_r0_2}}", "{{td_r0_3}}"],
            ["{{td_r1_0}}", "`libhello.a`, `libzshell_plugin.a`", "{{td_r1_2}}", "`zrun_plugin_<name>_init(*zrun.Engine) callconv(.c) c_int`"],
          ],
        },

        { type: "heading", text: "{{h_layout}}" },
        { type: "prose", text: "{{p_layout}}" },
        {
          type: "code",
          lang: "bash",
          code: `# {{c_init_cmd}}
mkdir my-plugin && cd my-plugin
z-run sdk plugin-zig init hello`,
        },
        {
          type: "code",
          lang: "text",
          code: `my-plugin/
├── zrun-plugin.toml        # {{f_manifest}}
├── build.zig               # {{f_buildzig}}
├── build.zig.zon           # {{f_buildzon}}
├── plugin.zig              # {{f_pluginzig}}
├── lib/<target>/           # {{f_libdir}}
├── zrun.toml               # {{f_zruntoml}}
├── main.zig                # {{f_mainzig}}
├── src/
│   └── app.js              # {{f_appjs}}
└── .zig-cache/
    └── zrun_config.zig     # {{f_zrunconfig}}`,
        },
        {
          type: "table",
          headers: ["{{tl_h0}}", "{{tl_h1}}", "{{tl_h2}}", "{{tl_h3}}"],
          rows: [
            ["`zrun-plugin.toml`", "`sdk_plugins.parsePluginManifest()`", "{{tl_r0_2}}", "{{tl_yes}}"],
            ["`build.zig`", "`zig build` (`buildPluginInDir()`)", "{{tl_r1_2}}", "{{tl_yes}}"],
            ["`build.zig.zon`", "`zig build` / `zig fetch --save`", "{{tl_r2_2}}", "{{tl_yes}}"],
            ["`plugin.zig`", "`build.zig` (`b.addLibrary` / `b.addTest`)", "{{tl_r3_2}}", "{{tl_yes}}"],
            ["`lib/<target>/`", "`runBuild()` + `zig build-exe`", "{{tl_r4_2}}", "{{tl_pack_bin}}"],
            ["`zrun.toml`", "`z-run sdk plugin test` / `z-run sdk run`", "{{tl_r5_2}}", "{{tl_no}}"],
            ["`main.zig`", "`zig build-exe` (local)", "{{tl_r6_2}}", "{{tl_no}}"],
            ["`src/app.js`", "`engine.evalFile(config.script)` (local)", "{{tl_r7_2}}", "{{tl_no}}"],
            ["`.zig-cache/zrun_config.zig`", "`renderConfigZigFull()`", "{{tl_r8_2}}", "{{tl_no}}"],
          ],
        },

        { type: "heading", text: "{{h_f1}}" },
        { type: "prose", text: "{{p_f1}}" },
        {
          type: "code",
          lang: "toml",
          code: `[plugin]
name = "hello"
version = "0.1.0"
abi = 1
lang = "zig"
global = "Hello"
init = "zrun_plugin_hello_init"
lib = "hello"
entry = "plugin.zig"
libc = false

[native]
# {{c_native_libs}}
# libs = ["math_c"]

[build]
# {{c_build_cmd}}
command = ""`,
        },
        {
          type: "table",
          headers: ["{{tm_h0}}", "{{tm_h1}}", "{{tm_h2}}"],
          rows: [
            ["`[plugin].name`", "`runAddPlugin()` / `runPluginPack()`", "{{tm_r0}}"],
            ["`[plugin].version`", "`ensureGithubPluginCached()` / `runPluginPack()`", "{{tm_r1}}"],
            ["`[plugin].abi`", "`runAddPlugin()` (`abi == 1`)", "{{tm_r2}}"],
            ["`[plugin].lang`", "`manifest.effectiveLang()` + `isSupportedLang()`", "{{tm_r3}}"],
            ["`[plugin].global`", "`scanJsSourceEx()` + `evaluateThirdPartyPluginActivation()`", "{{tm_r4}}"],
            ["`[plugin].init`", "`renderConfigZigFull()` (`extern fn`)", "{{tm_r5}}"],
            ["`[plugin].lib`", "`resolveStaticLibFilename()` (POSIX `.a` / Win `.lib`)", "{{tm_r6}}"],
            ["`[plugin].entry`", "`runPluginPack()`", "{{tm_r7}}"],
            ["`[plugin].libc`", "`runBuild()` (`-lc`)", "{{tm_r8}}"],
            ["`[native].libs`", "`findNativeLibInDir()` (`lib/<target>/`)", "{{tm_r9}}"],
            ["`[build].command`", "`effectiveBuildCommand()` (`--allow-build-scripts`)", "{{tm_r10}}"],
          ],
        },

        { type: "heading", text: "{{h_f2}}" },
        { type: "prose", text: "{{p_f2}}" },
        {
          type: "code",
          lang: "zig",
          code: `const std = @import("std");

fn defaultSdkDir(b: *std.Build) []const u8 {
    if (b.graph.environ_map.get("ZRUN_SDK_ROOT")) |root| {
        if (root.len > 0) return b.fmt("{s}/v0.1.60", .{root});
    }
    if (b.graph.environ_map.get("HOME")) |home| {
        if (home.len > 0) return b.fmt("{s}/.z-run/sdk/v0.1.60", .{home});
    }
    return "zrun-sdk";
}

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});
    const sdk_dir = b.option([]const u8, "sdk-dir", "Path to z-run SDK directory") orelse
        defaultSdkDir(b);
    const out_target = b.option([]const u8, "out-target", "Target subdirectory under lib/") orelse
        (target.result.zigTriple(b.allocator) catch @panic("OOM"));

    const zrun_sdk_mod = b.createModule(.{
        .root_source_file = .{ .cwd_relative = b.fmt("{s}/sdk/zrun_sdk.zig", .{sdk_dir}) },
        .target = target,
        .optimize = optimize,
    });

    const plugin_mod = b.createModule(.{
        .root_source_file = b.path("plugin.zig"),
        .target = target,
        .optimize = optimize,
        .pic = true,
        .strip = optimize != .debug,
        .imports = &.{.{ .name = "zrun_sdk", .module = zrun_sdk_mod }},
    });

    const lib = b.addLibrary(.{ .linkage = .static, .name = "hello", .root_module = plugin_mod });
    const out_dir: std.Build.InstallDir = .{ .custom = b.fmt("lib/{s}", .{out_target}) };
    const install_lib = b.addInstallArtifact(lib, .{
        .dest_dir = .{ .override = out_dir },
        .h_dir = .disabled,
    });
    b.getInstallStep().dependOn(&install_lib.step);

    // {{c_native_opt}}
    // const is_win = target.result.os.tag == .windows;
    // const native_name = if (is_win) "math_c.lib" else "libmath_c.a";
    // const native_path = b.option([]const u8, "native-lib", "Path to libmath_c") orelse
    //     b.fmt("../zig-out/dist/lib/{s}/{s}", .{ out_target, native_name });
    // b.getInstallStep().dependOn(&b.addInstallFileWithDir(.{ .cwd_relative = native_path }, out_dir, native_name).step);

    const test_mod = b.createModule(.{
        .root_source_file = b.path("plugin.zig"),
        .target = target,
        .optimize = optimize,
        .imports = &.{.{ .name = "zrun_sdk", .module = zrun_sdk_mod }},
    });
    const tests = b.addTest(.{ .root_module = test_mod });
    // test_mod.addObjectFile(.{ .cwd_relative = native_path }); // {{c_test_obj}}
    b.step("test", "Run plugin unit tests").dependOn(&b.addRunArtifact(tests).step);
}`,
        },
        {
          type: "table",
          headers: ["{{tb_h0}}", "{{tb_h1}}"],
          rows: [
            ["`defaultSdkDir(b)`", "{{tb_r0}}"],
            ["`b.option(\"sdk-dir\")` / `b.option(\"out-target\")`", "{{tb_r1}}"],
            ["`b.createModule` (`zrun_sdk_mod`)", "{{tb_r2}}"],
            ["`b.createModule` (`plugin_mod`, `.pic = true`)", "{{tb_r3}}"],
            ["`b.addLibrary(.static)` + `b.addInstallArtifact`", "{{tb_r4}}"],
            ["`b.addInstallFileWithDir` (opcional)", "{{tb_r5}}"],
            ["`b.addTest` + `test_mod.addObjectFile`", "{{tb_r6}}"],
          ],
        },

        { type: "heading", text: "{{h_f3}}" },
        { type: "prose", text: "{{p_f3}}" },
        {
          type: "code",
          lang: "zig",
          code: `.{
    .name = .hello,
    .version = "0.1.0",
    .fingerprint = 0x3610a6865a727574, // {{c_fp}}
    .minimum_zig_version = "0.17.0",
    .dependencies = .{
        // {{c_fetch_dep}}
    },
    .paths = .{ "build.zig", "build.zig.zon", "zrun-plugin.toml", "plugin.zig" },
}`,
        },

        { type: "heading", text: "{{h_f4}}" },
        { type: "prose", text: "{{p_f4}}" },
        {
          type: "code",
          lang: "zig",
          code: `const std = @import("std");
const builtin = @import("builtin");
const zrun = @import("zrun_sdk");

// {{c_extern_note}}
// extern fn math_add(a: i32, b: i32) callconv(.c) i32;

pub fn formatGreeting(name: []const u8, buf: []u8) ?[]const u8 {
    const prefix = "Hello from hello, ";
    if (prefix.len + name.len + 1 > buf.len) return null;
    @memcpy(buf[0..prefix.len], prefix);
    @memcpy(buf[prefix.len..][0..name.len], name);
    buf[prefix.len + name.len] = '!';
    return buf[0 .. prefix.len + name.len + 1];
}

fn helloFn(
    engine: *zrun.Engine,
    _: ?*anyopaque,
    _: zrun.Value,
    args: [*]const zrun.Value,
    argc: usize,
) callconv(.c) zrun.Value {
    if (argc < 1) return engine.throwTypeError("Hello.hello(name): expected string");
    const name = args[0].asString() orelse
        return engine.throwTypeError("Hello.hello(name): expected string");
    var buf: [256]u8 = undefined;
    const out = formatGreeting(name, &buf) orelse
        return engine.throwRangeError("Hello.hello(name): input too long");
    return engine.newString(out);
}

fn initPlugin(engine: *zrun.Engine) callconv(.c) c_int {
    const obj = engine.newObject();
    engine.setProp(obj, "hello", engine.newFunction("hello", 1, helloFn, null)) catch return 1;
    engine.defineGlobal("Hello", obj) catch return 1;
    return 0;
}

// {{c_comptime_export}}
comptime {
    if (!builtin.is_test) {
        @export(&initPlugin, .{ .name = "zrun_plugin_hello_init" });
    }
}

test "formatGreeting formats plugin greeting" {
    var buf: [64]u8 = undefined;
    try std.testing.expectEqualStrings("Hello from hello, z-run!", formatGreeting("z-run", &buf).?);
}`,
        },
        {
          type: "table",
          headers: ["{{tp_h0}}", "{{tp_h1}}", "{{tp_h2}}"],
          rows: [
            ["`extern fn math_add(...) callconv(.c)`", "{{tp_r0_1}}", "{{tp_r0_2}}"],
            ["`formatGreeting(...)`", "`zig build test` / `helloFn`", "{{tp_r1_2}}"],
            ["`args[0].asString()`", "`zrun_string_slice` (`libzrun-core.a`)", "{{tp_r2_2}}"],
            ["`engine.newString()` / `throwTypeError()`", "`zrun_new_string` / `zrun_throw_type_error`", "{{tp_r3_2}}"],
            ["`initPlugin(engine)`", "`config.registerPlugins(engine)`", "{{tp_r4_2}}"],
            ["`comptime { if (!builtin.is_test) @export(...) }`", "{{tp_r5_1}}", "{{tp_r5_2}}"],
          ],
        },
        { type: "callout", kind: "info", title: "{{call_extern_title}}", text: "{{call_extern_text}}" },

        { type: "heading", text: "{{h_sdk_ref}}" },
        { type: "prose", text: "{{p_sdk_ref}}" },
        {
          type: "table",
          headers: ["{{tsdk_h0}}", "{{tsdk_h1}}", "{{tsdk_h2}}"],
          rows: [
            ["{{tsdk_r0_0}}", "`Value.undefinedVal()`, `Value.nullVal()`, `Value.fromBool(b)`, `Value.fromNumber(n)`", "{{tsdk_r0_2}}"],
            ["{{tsdk_r1_0}}", "`isNumber()`, `isBool()`, `isString()`, `isUndefined()`, `isNull()`, `isObject()`, `isArray()`, `isFunction()`, `isRegex()`, `isBigInt()`", "{{tsdk_r1_2}}"],
            ["{{tsdk_r2_0}}", "`asNumber() ?f64`, `asBool() ?bool`, `asString() ?[]const u8`, `asBigIntI64()`, `asBigIntU64()`, `toBool()`", "{{tsdk_r2_2}}"],
            ["{{tsdk_r3_0}}", "`arrayLen()`, `arrayGet(i)`, `newArray()`, `newArrayWithElems(vals)`, `arrayPush(arr, val)`", "{{tsdk_r3_2}}"],
            ["{{tsdk_r4_0}}", "`newObject()`, `newObjectWithProps(alloc, keys, vals)`, `setProp()`, `getProp()`, `objectKeys()`, `setWellKnownSymbol()`", "{{tsdk_r4_2}}"],
            ["{{tsdk_r5_0}}", "`defineGlobal()`, `getGlobal()`, `defineFn()`, `newFunction()`, `newConstructor()`, `functionPrototype()`, `setPrototype()`", "{{tsdk_r5_2}}"],
            ["{{tsdk_r6_0}}", "`newString(s)`, `newBigIntI64(v)`, `newBigIntU64(v)`, `toString(v)`, `toNumber(v)`, `call()`, `hasException()`, `regexSource()`", "{{tsdk_r6_2}}"],
            ["{{tsdk_r7_0}}", "`uint8ArraySlice(v) ?[]u8`, `allocUint8Array(len) ?OwnedUint8Array`", "{{tsdk_r7_2}}"],
            ["{{tsdk_r8_0}}", "`newExternal(ptr, tag, finalizer)`, `getExternal(val, tag)`, `freeExternal(val, tag)`", "{{tsdk_r8_2}}"],
            ["{{tsdk_r9_0}}", "`throwTypeError()`, `throwRangeError()`, `throwError()`, `newErrorObject()`, `newTypedError()`, `throwValue()`", "{{tsdk_r9_2}}"],
          ],
        },
        {
          type: "code",
          lang: "zig",
          code: `// {{c_sdk_ref_title}}
fn readNumber(val: zrun.Value) f64 {
    if (val.asNumber()) |n| return n;
    if (val.asString()) |s| return std.fmt.parseFloat(f64, s) catch 0;
    return 0;
}

fn instValueFn(
    engine: *zrun.Engine,
    _: ?*anyopaque,
    this_val: zrun.Value,
    _: [*]const zrun.Value,
    _: usize,
) callconv(.c) zrun.Value {
    const cur = engine.getProp(this_val, "_value").asNumber() orelse 0;
    return zrun.Value.fromNumber(cur);
}

fn instAddFn(
    engine: *zrun.Engine,
    _: ?*anyopaque,
    this_val: zrun.Value,
    args: [*]const zrun.Value,
    argc: usize,
) callconv(.c) zrun.Value {
    const cur = engine.getProp(this_val, "_value").asNumber() orelse 0;
    const delta = if (argc >= 1) readNumber(args[0]) else 0;
    engine.setProp(this_val, "_value", zrun.Value.fromNumber(cur + delta)) catch return zrun.Value.undefinedVal();
    return this_val; // {{c_sdk_ref_chain}}
}

fn counterFactoryFn(
    engine: *zrun.Engine,
    _: ?*anyopaque,
    _: zrun.Value,
    args: [*]const zrun.Value,
    argc: usize,
) callconv(.c) zrun.Value {
    const obj = engine.newObject();
    const initial = if (argc >= 1) readNumber(args[0]) else 0;
    engine.setProp(obj, "_value", zrun.Value.fromNumber(initial)) catch return zrun.Value.undefinedVal();
    engine.setProp(obj, "value", engine.newFunction("value", 0, instValueFn, null)) catch return zrun.Value.undefinedVal();
    engine.setProp(obj, "add", engine.newFunction("add", 1, instAddFn, null)) catch return zrun.Value.undefinedVal();
    return obj;
}

fn initPlugin(engine: *zrun.Engine) callconv(.c) c_int {
    // {{c_sdk_ref_factory}}
    const fn_obj = engine.newFunction("Counter", 1, counterFactoryFn, null);
    engine.defineGlobal("Counter", fn_obj) catch return 1;
    return 0;
}`,
        },
        { type: "callout", kind: "tip", title: "{{call_skip_title}}", text: "{{call_skip_text}}" },

        { type: "heading", text: "{{h_f567}}" },
        { type: "prose", text: "{{p_f567}}" },
        {
          type: "code",
          lang: "zig",
          code: `// main.zig ({{c_main_excl}})
const std = @import("std");
const zrun = @import("zrun_sdk");
const config = @import("zrun_config");

pub fn main(init: std.process.Init) !void {
    const engine = try zrun.Engine.initWithFeatures(config.features); // 1. {{c_m1}}
    defer engine.deinit();                                            // 2. {{c_m2}}

    try engine.setProcessArgs(init);                                  // 3. os.args
    try config.registerPlugins(engine);                               // 4. {{c_m3}}
    try engine.evalFile(config.script);                               // 5. {{c_m4}}
}`,
        },
        {
          type: "code",
          lang: "zig",
          code: `// .zig-cache/zrun_config.zig ({{c_cfg_gen}})
extern fn zrun_plugin_hello_init(engine: *zrun.Engine) callconv(.c) c_int;

pub fn registerPlugins(engine: *zrun.Engine) !void {
    if (zrun_plugin_hello_init(engine) != 0) return error.PluginInitFailed;
}`,
        },

        { type: "heading", text: "{{h_tests}}" },
        { type: "prose", text: "{{p_tests}}" },
        {
          type: "table",
          headers: ["{{tt_h0}}", "{{tt_h1}}", "{{tt_h2}}", "{{tt_h3}}"],
          rows: [
            ["`zig build test`", "`b.addTest` → `test \"...\"` en `plugin.zig`", "{{tt_r0_2}}", "{{tt_r0_3}}"],
            ["`z-run sdk plugin test`", "`runPluginTest()` → `buildPluginInDir()` → `z-run sdk build --force run`", "{{tt_r1_2}}", "{{tt_r1_3}}"],
          ],
        },

        { type: "heading", text: "{{h_build_pack}}" },
        { type: "prose", text: "{{p_build_pack}}" },
        {
          type: "code",
          lang: "bash",
          code: `# {{c_dryrun}}
z-run sdk plugin build --dry-run

# {{c_build_all}}
z-run sdk plugin build --target=all

# {{c_pack_modes}}
z-run sdk plugin pack                 # {{c_pack_def}}
z-run sdk plugin pack --bundle        # {{c_pack_bun}}
z-run sdk plugin pack --source        # {{c_pack_src}}
z-run sdk plugin pack --all           # {{c_pack_all}}`,
        },
        {
          type: "table",
          headers: ["{{tk_h0}}", "{{tk_h1}}", "{{tk_h2}}", "{{tk_h3}}"],
          rows: [
            ["`--per-target` ({{tk_def}})", "`zrun-plugin-<n>-v<v>-<target>.tar.gz`", "`zrun-plugin.toml`, `build.zig`, `build.zig.zon`, `plugin.zig`, `lib/<target>/`", "{{tk_r0}}"],
            ["`--bundle`", "`zrun-plugin-<n>-v<v>.tar.gz`", "`zrun-plugin.toml`, `build.zig`, `build.zig.zon`, `plugin.zig`, `lib/`", "{{tk_r1}}"],
            ["`--source`", "`zrun-plugin-<n>-v<v>-src.tar.gz`", "`zrun-plugin.toml`, `build.zig`, `build.zig.zon`, `plugin.zig` (`0 B`)", "{{tk_r2}}"],
            ["`--all`", "{{tk_r3_1}}", "{{tk_r3_2}}", "{{tk_r3_3}}"],
          ],
        },

        { type: "heading", text: "{{h_consumer}}" },
        { type: "prose", text: "{{p_consumer}}" },
        {
          type: "code",
          lang: "bash",
          code: `# {{c_add_gh}}
z-run sdk add https://github.com/owner/hello-plugin@v0.1.0

# {{c_add_local}}
z-run sdk add ../my-plugin

# {{c_check_status}}
z-run sdk check

# {{c_build_run}}
z-run sdk build run

# {{c_remove}}
z-run sdk remove hello`,
        },
        {
          type: "code",
          lang: "toml",
          code: `# zrun.toml ({{c_overrides}})
[plugins]
hello = "github:owner/hello-plugin@v0.1.0"         # {{c_ov_auto}}
extra = "path:../my-extra"                 # pin   # {{c_ov_pin}}
old   = "path:../my-old"                   # off   # {{c_ov_off}}`,
        },
        {
          type: "table",
          headers: ["{{tc_h0}}", "{{tc_h1}}", "{{tc_h2}}"],
          rows: [
            ["1. `runAddPlugin()`", "`parsePluginSpec()` → `ensureGithubPluginCached()` → `downloadPluginArchiveForTarget()`", "{{tc_r0}}"],
            ["2. `resolveThirdPartyPlugins()`", "`parseActivationComment()` + `parsePluginManifest()`", "{{tc_r1}}"],
            ["3. `evaluateThirdPartyPluginActivation()`", "`scanProjectUsageEx()` → `scanJsSourceEx()`", "{{tc_r2}}"],
            ["4. `renderConfigZigFull()`", "{{tc_r3_1}}", "{{tc_r3_2}}"],
            ["5. `runBuild()` (`zig build-exe`)", "`resolveStaticLibFilename()` + `findNativeLibInDir()` + `-lc`", "{{tc_r4}}"],
          ],
        },
        { type: "callout", kind: "warning", title: "{{call_sec_title}}", text: "{{call_sec_text}}" },

        { type: "heading", text: "{{h_libc}}" },
        { type: "prose", text: "{{p_libc}}" },
        {
          type: "table",
          headers: ["{{tlib_h0}}", "{{tlib_h1}}", "{{tlib_h2}}", "{{tlib_h3}}"],
          rows: [
            ["{{tlib_r0_0}}", "`false` / `true`", "{{tlib_r0_2}}", "{{tlib_r0_3}}"],
            ["{{tlib_r1_0}}", "`false`", "`build-static` / `build-dynamic`", "{{tlib_r1_3}}"],
            ["{{tlib_r2_0}}", "`true`", "`build-static` (`*-musl`)", "{{tlib_r2_3}}"],
            ["{{tlib_r3_0}}", "`true`", "`build-dynamic` (`*-gnu`)", "{{tlib_r3_3}}"],
          ],
        },

        { type: "heading", text: "{{h_ref}}" },
        {
          type: "table",
          headers: ["{{tr_h0}}", "{{tr_h1}}", "{{tr_h2}}"],
          rows: [
            ["`z-run sdk plugin-zig init <name> [-f]`", "{{tr_role_a}}", "{{tr_r0}}"],
            ["`z-run sdk plugin build [--target=all] [--dry-run]`", "{{tr_role_a}}", "{{tr_r1}}"],
            ["`z-run sdk plugin test`", "{{tr_role_a}}", "{{tr_r2}}"],
            ["`z-run sdk plugin pack [--per-target|--bundle|--source|--all]`", "{{tr_role_a}}", "{{tr_r3}}"],
            ["`z-run sdk add <path|github-url>`", "{{tr_role_c}}", "{{tr_r4}}"],
            ["`z-run sdk remove <name>`", "{{tr_role_c}}", "{{tr_r5}}"],
            ["`z-run sdk check`", "{{tr_role_c}}", "{{tr_r6}}"],
            ["`z-run sdk build [--rebuild-plugins] [--allow-build-scripts]`", "{{tr_role_c}}", "{{tr_r7}}"],
          ],
        },

        { type: "heading", text: "{{h_blood}}" },
        { type: "prose", text: "{{p_blood}}" },
        {
          type: "code",
          lang: "bash",
          code: `# 1. {{c_blood_step1}}
blood check && blood test
blood build . --release --emit staticlib --emit-header bloodstats.h --target x86_64-linux-musl -o libbloodstats.a

# 2. {{c_blood_step2}}
z-run sdk plugin-zig init bloodstats
z-run sdk plugin test
z-run sdk plugin pack`,
        },
        {
          type: "code",
          lang: "blood",
          code: `// package.blood
Package {
    name: "bloodstats"
    version: "0.1.0"
    ffi: Ffi {
        symbols: [
            "blood_stats_new", "blood_stats_push", "blood_stats_count",
            "blood_stats_sum", "blood_stats_mean", "blood_stats_min",
            "blood_stats_max", "blood_stats_clear", "blood_stats_free",
        ]
    }
}`,
        },
        {
          type: "code",
          lang: "blood",
          code: `// lib.blood — {{c_blood_lib}}
pub struct StatsBuf {
    values: Vec<f64>
    sum: f64
    min_val: f64
    max_val: f64
}

@export("blood_stats_new")
pub fn blood_stats_new() -> u64 {
    let s = StatsBuf { values: Vec.with_capacity<f64>(16), sum: 0.0, min_val: 0.0, max_val: 0.0 }
    match std.hot.try_box_new(move s) { .Ok(h) => h, .Err(_) => 0 }
}

@export("blood_stats_push")
pub fn blood_stats_push(handle: u64, x: f64) -> u64 {
    let res = std.hot.try_with_box_mut<StatsBuf, u64>(handle, |mut s| {
        if s.values.is_empty() { s.min_val = x; s.max_val = x }
        else {
            if x < s.min_val { s.min_val = x }
            if x > s.max_val { s.max_val = x }
        }
        s.values.push(x)
        s.sum = s.sum + x
        s.values.len()
    })
    match res { .Some(len) => len, .None => 0 }
}

@export("blood_stats_mean")
pub fn blood_stats_mean(handle: u64) -> f64 {
    match std.hot.try_with_box<StatsBuf, f64>(handle, |s| {
        let n = s.values.len()
        if n == 0 { 0.0 } else { s.sum / n.to_f64() }
    }) { .Some(v) => v, .None => 0.0 }
}

@export("blood_stats_free")
pub fn blood_stats_free(handle: u64) -> bool {
    std.hot.try_box_drop<StatsBuf>(handle)
}`,
        },
        {
          type: "code",
          lang: "toml",
          code: `# zrun-plugin.toml ({{c_blood_libc}})
[plugin]
name = "bloodstats"
version = "0.1.0"
abi = 1
lang = "zig"
global = "BloodStats"
init = "zrun_plugin_bloodstats_init"
lib = "bloodstats_plugin"
entry = "plugin.zig"
libc = true

[native]
libs = ["bloodstats"]`,
        },
        {
          type: "code",
          lang: "zig",
          code: `// plugin.zig — {{c_blood_zig}}
const std = @import("std");
const builtin = @import("builtin");
const zrun = @import("zrun_sdk");

extern fn blood_stats_new() callconv(.c) u64;
extern fn blood_stats_push(handle: u64, x: f64) callconv(.c) u64;
extern fn blood_stats_count(handle: u64) callconv(.c) u64;
extern fn blood_stats_sum(handle: u64) callconv(.c) f64;
extern fn blood_stats_mean(handle: u64) callconv(.c) f64;
extern fn blood_stats_min(handle: u64) callconv(.c) f64;
extern fn blood_stats_max(handle: u64) callconv(.c) f64;
extern fn blood_stats_clear(handle: u64) callconv(.c) bool;
extern fn blood_stats_free(handle: u64) callconv(.c) bool;
extern fn blood_thread_enter() callconv(.c) i32;

const STATS_TAG: u32 = 0x424C_5354;
const KEY_EXT = "__bs_ext";
const KEY_PROTO = "__bs_proto";

fn statsFinalizer(ptr: ?*anyopaque) callconv(.c) void {
    const p = ptr orelse return;
    _ = blood_stats_free(@intFromPtr(p));
}

fn requireHandle(e: *zrun.Engine, this_val: zrun.Value) ?u64 {
    const ext = e.getProp(this_val, KEY_EXT);
    if (ext.isUndefined() or ext.isNull()) {
        _ = e.throwTypeError("BloodStats: invalid or closed instance");
        return null;
    }
    const ptr = e.getExternal(ext, STATS_TAG) orelse {
        _ = e.throwTypeError("BloodStats: instance already closed");
        return null;
    };
    return @intFromPtr(ptr);
}

fn ctorFn(e: *zrun.Engine, _: ?*anyopaque, _: zrun.Value, args: [*]const zrun.Value, argc: usize) callconv(.c) zrun.Value {
    const handle = blood_stats_new();
    if (handle == 0) return e.throwError("BloodStats: failed to allocate buffer");

    const obj = e.newObject();
    const proto = e.getProp(e.getGlobal("BloodStats"), KEY_PROTO);
    if (proto.isObject()) e.setPrototype(obj, proto) catch {};

    const ext = e.newExternal(@ptrFromInt(handle), STATS_TAG, statsFinalizer);
    e.setProp(obj, KEY_EXT, ext) catch {
        _ = blood_stats_free(handle);
        return e.throwError("BloodStats: failed to bind external handle");
    };

    if (argc >= 1 and args[0].isArray()) {
        for (0..args[0].arrayLen()) |i| {
            if (args[0].arrayGet(i).asNumber()) |num| _ = blood_stats_push(handle, num);
        }
    }
    return obj;
}

fn closeFn(e: *zrun.Engine, _: ?*anyopaque, this_val: zrun.Value, _: [*]const zrun.Value, _: usize) callconv(.c) zrun.Value {
    const ext = e.getProp(this_val, KEY_EXT);
    if (!ext.isUndefined() and !ext.isNull()) {
        e.freeExternal(ext, STATS_TAG);
        e.setProp(this_val, KEY_EXT, zrun.Value.nullVal()) catch {};
    }
    return zrun.Value.undefinedVal();
}

fn initPlugin(e: *zrun.Engine) callconv(.c) c_int {
    _ = blood_thread_enter(); // {{c_blood_thread}}
    const ctor = e.newConstructor("BloodStats", 1, ctorFn, null);
    const proto = e.functionPrototype(ctor);
    e.setProp(proto, "push", e.newFunction("push", 1, pushFn, null)) catch return 1;
    e.setProp(proto, "summary", e.newFunction("summary", 0, summaryFn, null)) catch return 1;
    const close_fn = e.newFunction("close", 0, closeFn, null);
    e.setProp(proto, "close", close_fn) catch return 1;
    e.setWellKnownSymbol(proto, .dispose, close_fn) catch {};
    e.setProp(ctor, KEY_PROTO, proto) catch return 1;
    e.defineGlobal("BloodStats", ctor) catch return 1;
    return 0;
}`,
        },
        {
          type: "code",
          lang: "js",
          code: `// src/app.js
const s = new BloodStats([10, 20, 30]);
s.push(40);
s.push(100);
console.log("summary:", JSON.stringify(s.summary()));
// {"count":5,"sum":200,"mean":40,"min":10,"max":100}

s.clear();
for (let i = 1; i <= 10000; i++) s.push(i);
console.log("1..10000:", JSON.stringify(s.summary()));
// {"count":10000,"sum":50005000,"mean":5000.5,"min":1,"max":10000}

s.close(); // {{c_blood_close}}
try { s.count(); } catch (err) {
  console.log("after close:", err.name, "-", err.message);
  // TypeError - BloodStats: invalid or closed instance
}`,
        },
        { type: "callout", kind: "note", title: "{{call_blood_title}}", text: "{{call_blood_text}}" },
      ],
    },
  ];

  function interpolate(str, secDict, fallbackDict) {
    if (typeof str !== "string") return str;
    return str.replace(/\{\{([\w.-]+)\}\}/g, (_, key) => {
      if (secDict && Object.prototype.hasOwnProperty.call(secDict, key)) {
        return secDict[key];
      }
      if (fallbackDict && Object.prototype.hasOwnProperty.call(fallbackDict, key)) {
        return fallbackDict[key];
      }
      return `{{${key}}}`;
    });
  }

  function resolveBlock(block, secDict, fallbackDict) {
    const tr = (s) => interpolate(s, secDict, fallbackDict);
    switch (block.type) {
      case "heading":
      case "prose":
        return { type: block.type, text: tr(block.text) };
      case "code":
        return { type: "code", lang: block.lang, code: tr(block.code) };
      case "cards":
        return {
          type: "cards",
          items: block.items.map((it) => ({
            title: tr(it.title),
            desc: tr(it.desc),
          })),
        };
      case "table":
        return {
          type: "table",
          headers: block.headers.map(tr),
          rows: block.rows.map((row) => row.map(tr)),
        };
      case "callout":
        return {
          type: "callout",
          kind: block.kind,
          title: tr(block.title),
          text: tr(block.text),
        };
      case "image":
        return {
          type: "image",
          src: block.src,
          alt: tr(block.alt || ""),
          width: block.width,
          height: block.height,
          title: block.title ? tr(block.title) : "",
          caption: block.caption ? tr(block.caption) : "",
        };
      default:
        return block;
    }
  }

  function compileBundle(dict, fallbackDict) {
    const fbSections = (fallbackDict && fallbackDict.sections) || {};
    return {
      ui: dict.ui,
      groups: GROUP_IDS.map((id) => ({
        id,
        label: (dict.groups && dict.groups[id]) || id,
      })),
      sections: SECTIONS_SCHEMA.map((schema) => {
        const secDict = (dict.sections && dict.sections[schema.id]) || {};
        const fbSecDict = fbSections[schema.id] || {};
        return {
          id: schema.id,
          group: schema.group,
          title: secDict.title || fbSecDict.title || schema.id,
          short: secDict.short || fbSecDict.short || secDict.title || schema.id,
          badge: interpolate(schema.badge, secDict, fbSecDict),
          keywords: secDict.keywords || fbSecDict.keywords || "",
          summary: secDict.summary || fbSecDict.summary || "",
          blocks: schema.blocks.map((b) => resolveBlock(b, secDict, fbSecDict)),
        };
      }),
    };
  }

  const cache = {};
  const inflight = {};
  const rawDicts = {};

  function fetchDict(lang) {
    if (rawDicts[lang]) return Promise.resolve(rawDicts[lang]);
    const ver = (window.ZRUN_DATA && (window.ZRUN_DATA.assetRev || window.ZRUN_DATA.version)) || "1";
    const url = `./datadoc-${lang}.json?v=${encodeURIComponent(ver)}`;
    return fetch(url).then((res) => {
      if (!res.ok) throw new Error(`HTTP ${res.status} loading ${url}`);
      return res.json().then((json) => {
        rawDicts[lang] = json;
        return json;
      });
    });
  }

  function load(lang) {
    const code = String(lang || "en").toLowerCase();
    if (cache[code]) return Promise.resolve(cache[code]);
    if (inflight[code]) return inflight[code];

    const fallback = code === "en" ? "es" : "en";
    inflight[code] = fetchDict(code)
      .then((dict) => {
        const bundle = compileBundle(dict, rawDicts[fallback]);
        cache[code] = bundle;
        window.ZRUN_DOCS = window.ZRUN_DOCS || {};
        window.ZRUN_DOCS[code] = bundle;
        return bundle;
      })
      .catch((err) => {
        delete inflight[code];
        // Fallback to English (or Spanish if English failed) when datadoc-{code}.json is absent
        if (code !== fallback) {
          return fetchDict(fallback).then((fb) => {
            const bundle = compileBundle(fb, null);
            cache[code] = bundle;
            window.ZRUN_DOCS = window.ZRUN_DOCS || {};
            window.ZRUN_DOCS[code] = bundle;
            return bundle;
          });
        }
        throw err;
      });

    return inflight[code];
  }

  window.ZRUN_DOCS = window.ZRUN_DOCS || {};
  window.ZRUN_DOCS_LOADER = {
    schema: SECTIONS_SCHEMA,
    compileBundle,
    load,
    get(lang) {
      const code = String(lang || "en").toLowerCase();
      return cache[code] || cache.en || null;
    },
  };
})();
