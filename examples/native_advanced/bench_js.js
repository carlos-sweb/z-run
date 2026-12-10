// Pure JS baseline for Bun / Node / z-run (identical workloads to native-advanced-demo)
const label = (typeof process !== "undefined" && process.argv[2])
  || (typeof os !== "undefined" && os.args[0])
  || "pure-js";

function nowMs() {
  if (typeof performance !== "undefined" && performance.now) return performance.now();
  return Date.now();
}

function median(arr) {
  arr.sort((a, b) => a - b);
  return arr[Math.floor(arr.length / 2)];
}

function sumSquaresJS(n) {
  let sum = 0;
  for (let i = 1; i <= n; i++) sum = (sum + i * i) | 0;
  return sum;
}

function xorChecksumJS(buf) {
  let acc = 0;
  for (let i = 0; i < buf.length; i++) acc ^= buf[i];
  return acc;
}

function reverseBytesJS(buf) {
  const out = new Uint8Array(buf.length);
  const len = buf.length;
  for (let i = 0; i < len; i++) out[len - 1 - i] = buf[i];
  return out;
}

const xorBuf = new Uint8Array(10_000_000);
for (let i = 0; i < xorBuf.length; i++) xorBuf[i] = (i * 31 + 17) & 0xff;

const revBuf = new Uint8Array(1_000_000);
for (let i = 0; i < revBuf.length; i++) revBuf[i] = i & 0xff;

// Warmup
sumSquaresJS(1000);
xorChecksumJS(revBuf);
reverseBytesJS(new Uint8Array([1, 2, 3, 4]));

const runs = 7;
const sSum = [], sXor = [], sRev = [];
let chk = 0;

for (let r = 0; r < runs; r++) {
  const t0 = nowMs();
  sumSquaresJS(10_000_000);
  sSum.push(nowMs() - t0);
}
for (let r = 0; r < runs; r++) {
  const t0 = nowMs();
  chk = xorChecksumJS(xorBuf);
  sXor.push(nowMs() - t0);
}
for (let r = 0; r < runs; r++) {
  const t0 = nowMs();
  reverseBytesJS(revBuf);
  sRev.push(nowMs() - t0);
}

const mSum = median(sSum).toFixed(3).padStart(7);
const mXor = median(sXor).toFixed(3).padStart(7);
const mRev = median(sRev).toFixed(3).padStart(7);
console.log(`${label.padEnd(18)} | sumSq(10M): ${mSum} ms | xor(10MB): ${mXor} ms | rev(1MB): ${mRev} ms | chk=${chk}`);
