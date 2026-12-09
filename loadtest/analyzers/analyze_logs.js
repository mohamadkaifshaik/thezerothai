// analyze_logs.js: summarise the API's JSON request log per RPC. No dependencies; plain Node.
//
//   node loadtest/analyzers/analyze_logs.js api.log [rpcSubstring ...]
//
// Prints, per rpc: calls, mean/max/p50/p95/p99 server latency_ms and a
// code histogram; plus the count of severity=ERROR lines. Only lines with message "request" carry the fields
// (pkg/platform/mw Logging). Server-side latency excludes the network/k6 client.
const fs = require('fs');

const [file, ...filters] = process.argv.slice(2);
if (!file) {
  console.error('usage: node loadtest/analyzers/analyze_logs.js <api.log> [rpcSubstring ...]');
  process.exit(2);
}

const byRpc = new Map();
let errors = 0;
let warns = 0;
for (const line of fs.readFileSync(file, 'utf8').split(/\r?\n/)) {
  if (!line.startsWith('{')) continue;
  let o;
  try {
    o = JSON.parse(line);
  } catch (e) {
    continue;
  }
  if (o.severity === 'ERROR') errors++;
  if (o.severity === 'WARNING' || o.severity === 'WARN') warns++;
  if (o.message !== 'request' || !o.rpc) continue;
  if (filters.length && !filters.some((f) => o.rpc.includes(f))) continue;
  const key = o.timeline_mode ? `${o.rpc} [${o.timeline_op}/${o.timeline_mode}]` : o.rpc; // timeline RPCs: split by mode
  if (!byRpc.has(key)) byRpc.set(key, []);
  byRpc.get(key).push(o);
}

const pct = (sorted, p) => sorted[Math.min(sorted.length - 1, Math.ceil((p / 100) * sorted.length) - 1)];
const mean = (a) => a.reduce((s, x) => s + x, 0) / (a.length || 1);

for (const [rpc, rows] of [...byRpc.entries()].sort()) {
  const lat = rows.map((r) => r.latency_ms).sort((a, b) => a - b);
  const waves = new Map();
  for (const row of rows) {
    if (!Number.isInteger(row.timeline_chunks)) continue;
    const group = Math.ceil(row.timeline_chunks / 4);
    if (!waves.has(group)) waves.set(group, []);
    waves.get(group).push(row.latency_ms);
  }
  const codes = {};
  for (const r of rows) codes[r.code] = (codes[r.code] || 0) + 1;
  console.log(
    `${rpc}\n  calls=${rows.length} server_latency_ms mean=${mean(lat).toFixed(1)} p50=${pct(lat, 50)} p95=${pct(lat, 95)} p99=${pct(lat, 99)} max=${lat[lat.length - 1]}\n` +
      `  codes=${JSON.stringify(codes)}`,
  );
  for (const [group, durations] of [...waves].sort(([a], [b]) => a - b)) {
    durations.sort((a, b) => a - b);
    console.log(`  query_waves_min=${group} calls=${durations.length} p95_ms=${pct(durations, 95)} p99_ms=${pct(durations, 99)}`);
  }
}
console.log(`ERROR lines: ${errors}   WARN lines: ${warns}`);
