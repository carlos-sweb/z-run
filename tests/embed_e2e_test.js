// End-to-end test for z-run SDK [embed] (local ESM + data/binary assets + remote HTTPS ESM + exclusions)
import { greet } from "./helper.js";
import ppIs from "https://cdn.jsdelivr.net/npm/pp-is@2.1.0/+esm";

function assert(cond, msg) {
  if (!cond) throw new Error("ASSERT FAILED: " + msg);
}

// 1. Local ESM import (from embedded VFS)
assert(greet("z-run") === "hello z-run", "local ESM import failed");

// 2. Remote HTTPS ESM import (embedded offline from .zrun-cache/)
assert(ppIs.isString("offline-ok") === true, "remote HTTPS ESM import failed");
assert(ppIs.isNumber(42) === true, "remote HTTPS ESM check failed");

// 3. Text/JSON asset via os.readFile (zero disk)
const data = JSON.parse(os.readFile("./data.json"));
assert(data.app === "embed-e2e" && data.version === 1, "os.readFile JSON failed");

// 4. Binary asset via os.readFileBytes (Uint8Array from .rodata)
const bin = os.readFileBytes("./logo.png");
assert(bin instanceof Uint8Array && bin.length === 4, "os.readFileBytes length failed");
assert(bin[0] === 0x89 && bin[1] === 0x50 && bin[2] === 0x4e && bin[3] === 0x47, "PNG magic failed");

// 5. Inspect embedded file list and verify exclusions (.mp4 & secrets.json)
const files = os.embeddedFiles();
assert(Array.isArray(files) && files.length >= 4, "os.embeddedFiles() failed");
assert(files.includes("app.js"), "app.js must be embedded");
assert(files.includes("data.json"), "data.json must be embedded");
assert(files.includes("logo.png"), "logo.png must be embedded");
assert(!files.includes("clip.mp4"), "clip.mp4 must be excluded by exclude_extensions");
assert(!files.includes("secrets.json"), "secrets.json must be excluded by exclude_paths");

console.log("[1. Local ESM + Remote HTTPS] PASS | ppIs.isString=true");
console.log("[2. os.readFile + Bytes]      PASS | json=" + data.app + " png=" + bin.length + "B");
console.log("[3. Exclusions (.mp4/secret)] PASS | embedded=" + files.length + " files");
