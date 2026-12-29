#!/usr/bin/env node
// Cuenta diagnosticos BS1140 reales y falla si el numero sube del baseline.
// Objetivo: que la deuda inicial (98) solo pueda bajar.
import { spawnSync } from "node:child_process";
import path from "node:path";
import { fileURLToPath } from "node:url";

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const BASELINE = 98;
const BSC = path.join(ROOT, "node_modules", "brighterscript", "dist", "cli.js");

const result = spawnSync(
  process.execPath,
  [BSC, "--project", "bsconfig.json", "--ignore-error-codes", ""],
  { cwd: ROOT, encoding: "utf8", maxBuffer: 64 * 1024 * 1024 }
);

if (result.error) {
  console.error(`No se pudo ejecutar bsc: ${result.error.message}`);
  process.exit(1);
}

const output = `${result.stdout || ""}\n${result.stderr || ""}`.replace(/\x1b\[[0-9;]*m/g, "");
const counts = new Map();
for (const match of output.matchAll(/\berror\s+(BS\d+):/g)) {
  const code = match[1];
  counts.set(code, (counts.get(code) || 0) + 1);
}
const bs1140 = counts.get("BS1140") || 0;
const others = [...counts.entries()].filter(([code]) => code !== "BS1140");

console.log(`BS1140 actuales: ${bs1140} (baseline/deuda inicial: ${BASELINE})`);
console.log(`Otros errores bsc: ${others.reduce((n, [, c]) => n + c, 0)}`);

if (others.length > 0) {
  console.error("Hay errores distintos a BS1140; revisar con npm run lint:");
  for (const [code, count] of others) console.error(`  ${code}: ${count}`);
  process.exit(1);
}
if (bs1140 > BASELINE) {
  console.error(`Regresion: BS1140 subio de ${BASELINE} a ${bs1140}. El numero solo debe bajar.`);
  process.exit(1);
}
if (bs1140 < BASELINE) {
  console.log(`Mejora: BS1140 bajo de ${BASELINE} a ${bs1140}. Actualiza BASELINE en tools/bs1140.mjs a ${bs1140}.`);
}
if (result.status !== 0 && bs1140 === 0 && others.length === 0) {
  console.error("bsc fallo sin diagnosticos parseables:\n" + output.slice(-2000));
  process.exit(1);
}
console.log("Gate BS1140 OK");
