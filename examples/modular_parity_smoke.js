// Full 100%-parity smoke test for modular z-run CLI (libzrun-core + 5 plugins)
const assert = (cond, msg) => { if (!cond) { console.log("ASSERT FAIL:", msg); throw new Error("FAIL: " + msg); } };

try {
// 1. YAML
console.log("1. YAML...");
const y = YAML.parse("app: z-run\nport: 8080\ntags:\n  - a\n  - b\n");
assert(y.app === "z-run" && y.port === 8080 && y.tags.length === 2, "YAML.parse");
assert(YAML.validate("a: 1") === true, "YAML.validate");

// 2. TOML
console.log("2. TOML...");
const t = TOML.parse('title = "demo"\n[srv]\nport = 9000\n');
assert(t.title === "demo" && t.srv.port === 9000, "TOML.parse");
assert(TOML.validate("a = 1") === true, "TOML.validate");

// 3. Voca
console.log("3. Voca...");
assert(typeof Voca.version === "string", "Voca.version");
assert(Voca.chain("  Hola Mundo!  ").trim().slugify().thru(s => s + "-ok").value() === "hola-mundo-ok", "Voca.chain");
assert(Voca.sprintf("%s=%d", "x", 42) === "x=42", "Voca.sprintf");
assert(Voca.countWhere("a1b2c3", ch => ch >= "0" && ch <= "9") === 3, "Voca.countWhere");
assert(Voca.tr("hello", { h: "H", o: "0" }) === "Hell0", "Voca.tr map");
assert(Voca.stripTags("<b>hi</b><i>!</i>") === "hi!", "Voca.stripTags");

// 4. ParseArgs
console.log("4. ParseArgs...");
const t1 = ParseArgs.simple(["-v", "--port=8080", "f.js"], [
  { short: "v", long: "verbose", kind: "flag" },
  { long: "port", kind: "value" },
]);
assert(t1.length === 3 && t1[0].type === "flag" && t1[1].value === "8080", "ParseArgs.simple");
assert(os.argsParser.simple(["-v"], [{ short: "v", kind: "flag" }])[0].type === "flag", "os.argsParser");

const b = new ParseArgs("Usage: app").flag("verbose", { short: "v" }).option("out", { short: "o" });
const t2 = b.parse(["-v", "-o", "a.out", "in.js"]);
assert(t2.flags.verbose === true && t2.options.out === "a.out" && t2.positionals[0] === "in.js", "ParseArgs Builder");

const t3 = ParseArgs.parse(["--port", "3000", "main.ts"], {
  flags: { port: { type: "int", default: 8080 } },
  positionals: [{ name: "entry", required: true }],
});
assert(t3.values.port === 3000 && t3.positionals.entry === "main.ts", "ParseArgs Schema");

let ran = "";
ParseArgs.run(["build", "--release"], {
  name: "cli",
  commands: [{
    name: "build",
    flags: { release: { type: "boolean" } },
    action(ctx) { ran = ctx.command + ":" + ctx.values.release; },
  }],
});
assert(ran === "build:true", "ParseArgs Commands.run");

// 5. Crypto
console.log("5. Crypto...");
assert(os.crypto === Crypto, "os.crypto === Crypto");
assert(Crypto.uuid.v4().length === 36, "Crypto.uuid.v4");
assert(Crypto.uuid.v7().length === 36, "Crypto.uuid.v7");
assert(Crypto.random.bytes(16).length === 16, "Crypto.random.bytes");
const rint = Crypto.random.int(10, 20);
assert(rint >= 10 && rint <= 20, "Crypto.random.int");
assert(Crypto.random.string(12).length === 12, "Crypto.random.string");
assert(Crypto.hash.sha256("abc").length === 32, "Crypto.hash.sha256");
assert(Crypto.hash.sha512("abc").length === 64, "Crypto.hash.sha512");
assert(Crypto.hash.blake3("abc").length === 32, "Crypto.hash.blake3");
assert(Crypto.hmac.sha256("k", "m").length === 32, "Crypto.hmac.sha256");
const key = Crypto.random.bytes(32);
const ct = Crypto.aead.encrypt(key, "secret", "aad");
const pt = Crypto.aead.decrypt(key, ct, "aad");
assert(pt.length === 6 && pt[0] === 115, "Crypto.aead");
const phc = Crypto.password.hash("hunter2");
assert(Crypto.password.verify(phc, "hunter2") === true, "Crypto.password");
const b32 = Crypto.base32.encode("hello");
assert(Crypto.base32.decode(b32).length === 5, "Crypto.base32");
const otp = Crypto.totp.totp("JBSWY3DPEHPK3PXP", 59, 30, 6);
assert(Crypto.totp.verifyTotp("JBSWY3DPEHPK3PXP", otp, 59, 30, 6, 1) === true, "Crypto.totp");
const tok = Crypto.jws.sign('{"alg":"HS256"}', '{"sub":"1"}', "secret");
const ver = Crypto.jws.verify(tok, "secret");
assert(ver.payload === '{"sub":"1"}', "Crypto.jws");

console.log("ALL 5 PLUGINS + 100% PARITY OK!");
} catch (e) {
  console.log("CAUGHT:", typeof e, e && e.name, e && e.message, e && e.code);
  throw e;
}
