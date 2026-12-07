// Pure JavaScript naive recursive Fibonacci benchmark (runs in z-run, Bun, Node)
function fib(n) {
  if (n <= 1) return n;
  return fib(n - 1) + fib(n - 2);
}

const now = (typeof performance !== "undefined" && typeof performance.now === "function")
  ? () => performance.now()
  : () => new Date().getTime();

function median(arr) {
  arr.sort((a, b) => a - b);
  return arr[Math.floor(arr.length / 2)];
}

const label = (typeof os !== "undefined" && Array.isArray(os.args) && os.args[0])
  ? os.args[0]
  : (typeof process !== "undefined" && process.argv && process.argv[2])
    ? process.argv[2]
    : "js";

// Warmup
fib(30);

const runs = 7;
const s30 = [];
let last30 = 0;
for (let r = 0; r < runs; r++) {
  const t0 = now();
  last30 = fib(30) + fib(30) + fib(30) + fib(30) + fib(30);
  s30.push(now() - t0);
}

const s35 = [];
let last35 = 0;
for (let r = 0; r < runs; r++) {
  const t0 = now();
  last35 = fib(35);
  s35.push(now() - t0);
}

const padLabel = label.padEnd(18);
const m30 = median(s30).toFixed(3).padStart(7);
const m35 = median(s35).toFixed(3).padStart(7);
console.log(`${padLabel} | 5x fib(30): ${m30} ms | fib(35): ${m35} ms | check=(${last30 / 5}, ${last35})`);
