// End-to-end test for z-shell plugin in z-run (Shell`...` & os.shell)

function assert(cond, msg) {
  if (!cond) throw new Error("ASSERT FAILED: " + msg);
}

// 1. Version & tagged template with injection-proof interpolation
assert(Shell.version() === "0.1.0", "version mismatch: " + Shell.version());
const hostile = "safe; echo pwned && $(whoami)";
const t1 = await Shell`echo ${hostile}`.text();
assert(t1 === "safe; echo pwned && $(whoami)\n", "injection guard failed: " + JSON.stringify(t1));

// 2. Shell.raw() explicit shell syntax + pipelines + command substitution
const rawPipe = Shell.raw("| cat");
const t2 = await Shell`echo "hi $(echo zig)" ${rawPipe}`.text();
assert(t2 === "hi zig\n", "raw/pipe/subst failed: " + JSON.stringify(t2));

// 3. Array interpolation as separate atomic args
const words = ["alpha", "beta; rm -rf /", "gamma"];
const t3 = await Shell`echo ${words}`.text();
assert(t3 === "alpha beta; rm -rf / gamma\n", "array interp failed: " + JSON.stringify(t3));

// 4. os.shell script + .lines() + .json() + .bytes()
const lines = await os.shell("echo one && echo two && echo three").lines();
assert(lines.length === 3 && lines[0] === "one" && lines[2] === "three", "lines failed");

const parsed = await os.shell('echo \'{"ok":true,"n":42}\'').json();
assert(parsed.ok === true && parsed.n === 42, "json failed");

const rawBytes = await os.shell("echo -n AB").bytes();
assert(rawBytes instanceof Uint8Array && rawBytes.length === 2 && rawBytes[0] === 65 && rawBytes[1] === 66, "bytes failed");

// 5. Direct argv array + stdin + env + clearEnv + cwd
const envOut = await os.shell("echo $MY_VAR").env({ MY_VAR: "hello-env" }).text();
assert(envOut === "hello-env\n", "env override failed: " + JSON.stringify(envOut));

const cwdOut = await os.shell("pwd").cwd("/tmp").text();
assert(cwdOut.trim() === "/tmp", "cwd failed: " + JSON.stringify(cwdOut));

const stdinOut = await os.shell(["cat"]).stdin("piped-in\n").text();
assert(stdinOut === "piped-in\n", "stdin failed: " + JSON.stringify(stdinOut));

// 6. pipefail + nothrow + ShellError
const pf = await os.shell("false | true").pipefail().nothrow();
assert(pf.exitCode !== 0 && pf.ok === false, "pipefail failed");

let threw = false;
try {
  await os.shell("false");
} catch (e) {
  threw = (e instanceof ShellError) && e.exitCode === 1 && e.errCode === 0;
}
assert(threw, "expected ShellError on non-zero exit");

// 7. Synchronous .sync() + .truncate() + .maxOutput() + Shell.escape()
const syncRes = Shell`echo sync-ok`.sync();
assert(syncRes.ok && syncRes.text() === "sync-ok\n", "sync failed");

const truncRes = await os.shell("echo 1234567890").maxOutput(5).truncate().nothrow();
assert(truncRes.stdoutTruncated === true && truncRes.text() === "12345", "truncate failed");

assert(Shell.escape("it's") === "'it'\\''s'", "escape failed");

console.log("[1. Shell`...` & Injection] PASS | version=" + Shell.version());
console.log("[2. Pipelines, JSON, Bytes] PASS | lines=" + lines.length + " json.n=" + parsed.n);
console.log("[3. Env, CWD, Stdin, Sync]  PASS | cwd=" + cwdOut.trim());
console.log("[4. Pipefail, Truncate, Err] PASS | ShellError=OK");
