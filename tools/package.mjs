#!/usr/bin/env node
// Empaqueta el canal Roku (zip sideload) sin dependencias externas.
// Uso: node tools/package.mjs [--out dist/nuvio-roku.zip] [--config ruta/Config.brs] [--require-config]
// Overlay opcional: NUVIO_CONFIG_FILE sustituye components/Config.brs solo dentro del zip.
import fs from "node:fs";
import path from "node:path";
import zlib from "node:zlib";
import { fileURLToPath } from "node:url";

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const MAX_BYTES = 4 * 1024 * 1024;
const OUT_DEFAULT = path.join(ROOT, "dist", "nuvio-roku.zip");
const CONFIG_REL = "components/Config.brs";

// Raices que forman el canal. Se excluye todo lo que no se despliega en Roku.
const INCLUDE_ROOTS = ["manifest", "source", "components", "locale", "images", "assets", "web"];
const MANIFEST_KEYS = ["title", "major_version", "minor_version", "build_version"];

function parseArgs(argv) {
  let out = OUT_DEFAULT;
  let configPath = "";
  let requireConfig = false;
  for (let i = 0; i < argv.length; i++) {
    if (argv[i] === "--out" || argv[i] === "-o") {
      if (!argv[i + 1]) throw new Error("--out requiere una ruta");
      out = path.resolve(process.cwd(), argv[++i]);
    } else if (argv[i] === "--config" || argv[i] === "-c") {
      if (!argv[i + 1]) throw new Error("--config requiere una ruta");
      configPath = path.resolve(process.cwd(), argv[++i]);
    } else if (argv[i] === "--require-config") {
      requireConfig = true;
    } else if (argv[i] === "--help" || argv[i] === "-h") {
      console.log("Uso: node tools/package.mjs [--out ruta.zip] [--config ruta/Config.brs] [--require-config]");
      process.exit(0);
    } else {
      throw new Error(`Argumento desconocido: ${argv[i]}`);
    }
  }
  if (!configPath && process.env.NUVIO_CONFIG_FILE && process.env.NUVIO_CONFIG_FILE.trim() !== "") {
    configPath = path.resolve(process.cwd(), process.env.NUVIO_CONFIG_FILE.trim());
  }
  return { out, configPath, requireConfig };
}

function loadConfigOverlay(configPath, requireConfig) {
  if (!configPath) {
    if (requireConfig) {
      throw new Error(
        "Falta NUVIO_CONFIG_FILE (o --config). Ejemplo: NUVIO_CONFIG_FILE=/home/sistver/.config/nuvio-roku/Config.brs npm run package:local"
      );
    }
    return null;
  }
  if (!fs.existsSync(configPath)) {
    throw new Error(`NUVIO_CONFIG_FILE no existe: ${configPath}`);
  }
  const stat = fs.statSync(configPath);
  if (!stat.isFile()) {
    throw new Error(`NUVIO_CONFIG_FILE no es un archivo regular: ${configPath}`);
  }
  const buf = fs.readFileSync(configPath);
  if (buf.length === 0) {
    throw new Error(`NUVIO_CONFIG_FILE esta vacio: ${configPath}`);
  }
  const text = buf.toString("utf8");
  if (!/\bfunction\s+Config_NuvioServer\s*\(/i.test(text)) {
    throw new Error("NUVIO_CONFIG_FILE no parece un Config.brs valido (falta function Config_NuvioServer)");
  }
  return buf;
}

function readZipEntry(zipBuf, targetName) {
  let pos = 0;
  while (pos + 30 <= zipBuf.length) {
    const sig = zipBuf.readUInt32LE(pos);
    if (sig !== 0x04034b50) break;
    const method = zipBuf.readUInt16LE(pos + 8);
    const compSize = zipBuf.readUInt32LE(pos + 18);
    const nameLen = zipBuf.readUInt16LE(pos + 26);
    const extraLen = zipBuf.readUInt16LE(pos + 28);
    const nameStart = pos + 30;
    const dataStart = nameStart + nameLen + extraLen;
    const name = zipBuf.subarray(nameStart, nameStart + nameLen).toString("utf8");
    const comp = zipBuf.subarray(dataStart, dataStart + compSize);
    if (name === targetName) {
      if (method === 0) return Buffer.from(comp);
      if (method === 8) return zlib.inflateRawSync(comp);
      throw new Error(`Metodo ZIP no soportado (${method}) para ${targetName}`);
    }
    pos = dataStart + compSize;
  }
  return null;
}

function walk(entryPath, acc) {
  const stat = fs.statSync(entryPath);
  if (stat.isDirectory()) {
    const names = fs.readdirSync(entryPath).sort((a, b) => a.localeCompare(b));
    for (const name of names) walk(path.join(entryPath, name), acc);
  } else if (stat.isFile()) {
    acc.push(entryPath);
  }
}

function collectFiles() {
  const manifestPath = path.join(ROOT, "manifest");
  if (!fs.existsSync(manifestPath)) throw new Error("Falta el archivo manifest en la raiz del proyecto");
  const files = [];
  for (const root of INCLUDE_ROOTS) {
    const full = path.join(ROOT, root);
    if (fs.existsSync(full)) walk(full, files);
  }
  // manifest primero, luego rutas relativas ordenadas para un zip determinista.
  const rel = files.map((f) => path.relative(ROOT, f).split(path.sep).join("/"));
  rel.sort((a, b) => {
    if (a === "manifest") return -1;
    if (b === "manifest") return 1;
    return a.localeCompare(b);
  });
  return rel;
}

function validateManifest() {
  const text = fs.readFileSync(path.join(ROOT, "manifest"), "utf8");
  const keys = new Map();
  for (const raw of text.split(/\r?\n/)) {
    const line = raw.trim();
    if (!line || line.startsWith("#")) continue;
    const eq = line.indexOf("=");
    if (eq < 1) continue;
    keys.set(line.slice(0, eq).trim(), line.slice(eq + 1).trim());
  }
  const missing = MANIFEST_KEYS.filter((k) => !keys.get(k));
  if (missing.length) throw new Error(`manifest invalido: faltan claves ${missing.join(", ")}`);
  return keys;
}

// CRC32 (IEEE) para el formato ZIP clasico.
const CRC_TABLE = (() => {
  const table = new Uint32Array(256);
  for (let n = 0; n < 256; n++) {
    let c = n;
    for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1;
    table[n] = c >>> 0;
  }
  return table;
})();

function crc32(buf) {
  let c = 0xffffffff;
  for (let i = 0; i < buf.length; i++) c = CRC_TABLE[(c ^ buf[i]) & 0xff] ^ (c >>> 8);
  return (c ^ 0xffffffff) >>> 0;
}

function buildZip(relPaths, overrides = new Map()) {
  const parts = [];
  const central = [];
  let offset = 0;
  // Fecha/hora fija (1980-01-01 00:00) para que el zip sea reproducible.
  const dosTime = 0;
  const dosDate = 0x21;
  for (const rel of relPaths) {
    const data = overrides.has(rel) ? overrides.get(rel) : fs.readFileSync(path.join(ROOT, rel));
    const nameBuf = Buffer.from(rel, "utf8");
    const crc = crc32(data);
    const deflated = zlib.deflateRawSync(data, { level: 9 });
    const useDeflate = deflated.length < data.length;
    const body = useDeflate ? deflated : data;
    const method = useDeflate ? 8 : 0;

    const local = Buffer.alloc(30);
    local.writeUInt32LE(0x04034b50, 0);
    local.writeUInt16LE(20, 4); // version needed
    local.writeUInt16LE(0x0800, 6); // flags: UTF-8
    local.writeUInt16LE(method, 8);
    local.writeUInt16LE(dosTime, 10);
    local.writeUInt16LE(dosDate, 12);
    local.writeUInt32LE(crc, 14);
    local.writeUInt32LE(body.length, 18);
    local.writeUInt32LE(data.length, 22);
    local.writeUInt16LE(nameBuf.length, 26);
    local.writeUInt16LE(0, 28);
    parts.push(local, nameBuf, body);

    const cd = Buffer.alloc(46);
    cd.writeUInt32LE(0x02014b50, 0);
    cd.writeUInt16LE(20, 4); // version made by
    cd.writeUInt16LE(20, 6); // version needed
    cd.writeUInt16LE(0x0800, 8);
    cd.writeUInt16LE(method, 10);
    cd.writeUInt16LE(dosTime, 12);
    cd.writeUInt16LE(dosDate, 14);
    cd.writeUInt32LE(crc, 16);
    cd.writeUInt32LE(body.length, 20);
    cd.writeUInt32LE(data.length, 24);
    cd.writeUInt16LE(nameBuf.length, 28);
    cd.writeUInt16LE(0, 30);
    cd.writeUInt16LE(0, 32);
    cd.writeUInt16LE(0, 34);
    cd.writeUInt16LE(0, 36);
    cd.writeUInt32LE(0, 38);
    cd.writeUInt32LE(offset, 42);
    central.push(cd, nameBuf);

    offset += local.length + nameBuf.length + body.length;
  }
  const centralSize = central.reduce((n, b) => n + b.length, 0);
  const end = Buffer.alloc(22);
  end.writeUInt32LE(0x06054b50, 0);
  end.writeUInt16LE(0, 4);
  end.writeUInt16LE(0, 6);
  end.writeUInt16LE(relPaths.length, 8);
  end.writeUInt16LE(relPaths.length, 10);
  end.writeUInt32LE(centralSize, 12);
  end.writeUInt32LE(offset, 16);
  end.writeUInt16LE(0, 20);
  return Buffer.concat([...parts, ...central, end]);
}

function main() {
  const { out, configPath, requireConfig } = parseArgs(process.argv.slice(2));
  validateManifest();
  const relPaths = collectFiles();
  if (!relPaths.includes("manifest")) throw new Error("El zip no incluiria manifest");
  if (!relPaths.includes(CONFIG_REL)) throw new Error(`El zip no incluiria ${CONFIG_REL}`);

  const overlayBuf = loadConfigOverlay(configPath, requireConfig);
  const overrides = new Map();
  if (overlayBuf) overrides.set(CONFIG_REL, overlayBuf);

  const zip = buildZip(relPaths, overrides);
  if (zip.length >= MAX_BYTES) {
    throw new Error(`Paquete demasiado grande: ${zip.length} bytes (${(zip.length / 1048576).toFixed(2)} MiB) >= limite ${MAX_BYTES} bytes (4 MiB)`);
  }

  const expectedCfg = overlayBuf || fs.readFileSync(path.join(ROOT, CONFIG_REL));
  const packedCfg = readZipEntry(zip, CONFIG_REL);
  if (!packedCfg || !packedCfg.equals(expectedCfg)) {
    throw new Error(`Validacion fallida: ${CONFIG_REL} dentro del zip no coincide con el origen esperado`);
  }

  fs.mkdirSync(path.dirname(out), { recursive: true });
  fs.writeFileSync(out, zip);
  const mb = (zip.length / 1048576).toFixed(2);
  console.log(`Paquete OK: ${path.relative(process.cwd(), out) || out}`);
  console.log(`Archivos: ${relPaths.length} | Tamano: ${zip.length} bytes (${mb} MiB) | Limite: 4 MiB`);
  if (overlayBuf) {
    console.log(`Config overlay: activo (${CONFIG_REL} sustituido, ${overlayBuf.length} bytes)`);
  } else {
    console.log(`Config overlay: repo (${CONFIG_REL} sin secretos, ${expectedCfg.length} bytes)`);
  }
}

try {
  main();
} catch (err) {
  console.error(`ERROR empaquetando: ${err.message}`);
  process.exit(1);
}
