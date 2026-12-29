// Runner de validaciones estaticas + suites BrightScript con brs-node.
// Uso: node tests/run.js
const { execFileSync, execFile } = require("node:child_process");
const fs = require("node:fs");
const os = require("node:os");
const path = require("node:path");
const zlib = require("node:zlib");

const root = path.resolve(__dirname, "..");
const cli = path.join(root, "node_modules", "brs-node", "bin", "brs.cli.js");

let failed = false;

function pass(msg) {
  console.log(`passou  ${msg}`);
}
function fail(msg, details) {
  failed = true;
  console.log(`FALHOU  ${msg}`);
  if (details) console.log(details);
}

// ---------- 1. Integridad de locale/*.json ----------
function checkLocales() {
  const dir = path.join(root, "locale");
  const names = fs.readdirSync(dir).filter((n) => n.endsWith(".json")).sort();
  if (!names.includes("en.json")) {
    fail("locale", "falta locale/en.json");
    return;
  }
  const files = {};
  const problems = [];
  for (const name of names) {
    try {
      const parsed = JSON.parse(fs.readFileSync(path.join(dir, name), "utf8"));
      if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) {
        problems.push(`${name}: la raiz no es un objeto JSON`);
        continue;
      }
      files[name] = parsed;
      for (const [key, value] of Object.entries(parsed)) {
        if (key.length === 0) problems.push(`${name}: clave vacia`);
        if (typeof value !== "string") problems.push(`${name}: valor no-string en "${key}"`);
        if (value.length === 0) problems.push(`${name}: valor vacio en "${key}"`);
      }
    } catch (err) {
      problems.push(`${name}: JSON invalido (${err.message})`);
    }
  }
  const en = files["en.json"];
  if (!en) {
    fail("locale", problems.join("\n"));
    return;
  }
  const enKeys = new Set(Object.keys(en));
  const placeholders = (s) => [...s.matchAll(/\{[A-Za-z0-9_]+\}/g)].map((m) => m[0]).sort().join(",");
  const enPh = new Map(Object.entries(en).map(([k, v]) => [k, placeholders(v)]));
  for (const name of names) {
    const data = files[name];
    if (!data) continue;
    const keys = new Set(Object.keys(data));
    for (const key of enKeys) {
      if (!keys.has(key)) problems.push(`${name}: falta clave "${key}"`);
    }
    for (const key of keys) {
      if (!enKeys.has(key)) problems.push(`${name}: clave sobrante "${key}"`);
    }
    for (const [key, value] of Object.entries(data)) {
      if (typeof value !== "string" || !enPh.has(key)) continue;
      if (placeholders(value) !== enPh.get(key)) {
        problems.push(`${name}: placeholders distintos en "${key}" (${placeholders(value)} vs ${enPh.get(key)})`);
      }
    }
  }
  if (problems.length) {
    fail(`locale (${problems.length} problemas)`, problems.slice(0, 30).join("\n"));
  } else {
    pass(`locale  ${names.length} archivos, ${enKeys.size} claves consistentes con en.json`);
  }
}

// ---------- 2. Colisiones de ids en componentes XML ----------
const KNOWN_XML_COLLISIONS = new Set();

function walkXml(dir, rel = "components") {
  const out = [];
  for (const name of fs.readdirSync(dir).sort()) {
    const full = path.join(dir, name);
    const relPath = `${rel}/${name}`;
    if (fs.statSync(full).isDirectory()) out.push(...walkXml(full, relPath));
    else if (name.endsWith(".xml")) out.push({ full, relPath });
  }
  return out;
}

function checkXmlIds() {
  const files = walkXml(path.join(root, "components"));
  const inner = new Map();
  const uses = [];
  const problems = [];
  const docs = [];
  for (const { full, relPath } of files) {
    const text = fs.readFileSync(full, "utf8");
    const comp = text.match(/<component\b[^>]*\bname="([^"]+)"/);
    if (!comp) {
      problems.push(`${relPath}: sin <component name=...>`);
      continue;
    }
    const name = comp[1];
    const ids = [...text.matchAll(/<(?!field\b)([A-Za-z][\w]*)\b[^>]*\bid="([^"]+)"/g)].map((m) => m[2]);
    const seen = new Set();
    for (const id of ids) {
      if (seen.has(id)) problems.push(`${relPath}: id duplicado "${id}" dentro del mismo XML`);
      seen.add(id);
    }
    inner.set(name, new Set(ids));
    docs.push({ text, relPath });
  }
  for (const { text, relPath } of docs) {
    for (const m of text.matchAll(/<([A-Za-z][\w]*)\b[^>]*\bid="([^"]+)"/g)) {
      const kind = m[1];
      const id = m[2];
      if (kind === "field") continue;
      uses.push({ relPath, kind, id });
    }
  }
  const clashes = [];
  for (const use of uses) {
    const set = inner.get(use.kind);
    if (set && set.has(use.id)) {
      clashes.push(`${use.relPath}|${use.kind}|${use.id}`);
    }
  }
  const known = [];
  for (const clash of clashes) {
    if (KNOWN_XML_COLLISIONS.has(clash)) known.push(clash);
    else problems.push(`colision nueva de id: ${clash}`);
  }
  if (problems.length) {
    fail("ids XML", problems.join("\n"));
  } else {
    const note = known.length
      ? ` (deuda conocida preexistente: ${known.length} en ${[...new Set(known)].join(", ")})`
      : " (0 colisiones)";
    pass(`ids XML  ${files.length} componentes, ${uses.length} usos${note}`);
  }
}

// ---------- 2b. Grafo de scripts y frontera UtilPure/UtilApp ----------
function checkScriptGraph() {
  const problems = [];
  const purePath = path.join(root, "components", "UtilPure.brs");
  const appPath = path.join(root, "components", "UtilApp.brs");
  if (fs.existsSync(path.join(root, "components", "Util.brs"))) {
    problems.push("components/Util.brs sigue existiendo; dividido en UtilPure.brs + UtilApp.brs");
  }
  if (!fs.existsSync(purePath) || !fs.existsSync(appPath)) {
    problems.push("faltan components/UtilPure.brs o components/UtilApp.brs");
  } else {
    const stripComments = (s) => s.replace(/^\s*'.*$/gm, "");
    const pureSrc = stripComments(fs.readFileSync(purePath, "utf8"));
    const appSrc = fs.readFileSync(appPath, "utf8");
    const appFns = [...appSrc.matchAll(/^(?:function|sub)\s+([A-Za-z0-9_]+)\s*\(/gm)].map((m) => m[1]);
    if (/(?<![A-Za-z0-9_])L\s*\(/.test(pureSrc)) {
      problems.push("UtilPure.brs llama a la funcion de traduccion L; debe permanecer en UtilApp.brs");
    }
    for (const fn of appFns) {
      if (new RegExp(`(?<![A-Za-z0-9_])${fn}\\s*\\(`).test(pureSrc)) {
        problems.push(`UtilPure.brs llama a funcion de UtilApp: ${fn}`);
      }
    }
  }
  let xmlCount = 0;
  for (const xml of walkXml(path.join(root, "components"))) {
    xmlCount++;
    const text = fs.readFileSync(xml.full, "utf8");
    const uris = [...text.matchAll(/<script\b[^>]*\buri="pkg:\/components\/([^"]+\.brs)"/g)].map((m) => m[1]);
    const seen = new Set();
    for (const uri of uris) {
      if (seen.has(uri)) problems.push(`${xml.relPath}: script duplicado ${uri}`);
      seen.add(uri);
      if (uri === "Util.brs") problems.push(`${xml.relPath}: referencia a Util.brs eliminado`);
      if (!fs.existsSync(path.join(root, "components", uri))) {
        problems.push(`${xml.relPath}: script inexistente components/${uri}`);
      }
    }
    if (seen.has("UtilApp.brs") && !seen.has("UtilPure.brs")) {
      problems.push(`${xml.relPath}: incluye UtilApp.brs sin UtilPure.brs`);
    }
    if (seen.has("UtilApp.brs") && !seen.has("I18n.brs")) {
      problems.push(`${xml.relPath}: incluye UtilApp.brs sin I18n.brs`);
    }
    const ownBrs = xml.full.replace(/\.xml$/, ".brs");
    if (fs.existsSync(ownBrs)) {
      const brsSrc = fs.readFileSync(ownBrs, "utf8");
      if (/^\s*sub\s+onUnmount\s*\(/im.test(brsSrc) && !/<function\b[^>]*\bname="onUnmount"/i.test(text)) {
        problems.push(`${xml.relPath}: define sub onUnmount() pero falta <function name="onUnmount" /> en <interface>`);
      }
      if (/^\s*sub\s+onMount\s*\(/im.test(brsSrc) && !/<function\b[^>]*\bname="onMount"/i.test(text)) {
        problems.push(`${xml.relPath}: define sub onMount() pero falta <function name="onMount" /> en <interface>`);
      }
    }
  }
  try {
    const cfg = JSON.parse(fs.readFileSync(path.join(root, "bsconfig.json"), "utf8"));
    if (Array.isArray(cfg.ignoreErrorCodes) && cfg.ignoreErrorCodes.includes(1140)) {
      problems.push("bsconfig.json no debe ignorar BS1140");
    }
  } catch (err) {
    problems.push(`bsconfig.json invalido: ${err.message}`);
  }
  if (problems.length) fail("grafo scripts", problems.join("\n"));
  else pass(`grafo scripts  ${xmlCount} XML, UtilPure sin dependencias, UtilApp con I18n+UtilPure, sin BS1140 ignorado`);
}

// ---------- 2c. Fase 3A: 0 <Video> en XML, 0 uiAct y 0 Flush fuera de Store ----------
function checkPhase3Static() {
  const problems = [];
  let videoTags = 0;
  let uiActRefs = 0;
  let flushOutsideStore = 0;
  const scanDir = (dir, rel = "components") => {
    for (const name of fs.readdirSync(dir).sort()) {
      const full = path.join(dir, name);
      const relPath = `${rel}/${name}`;
      if (fs.statSync(full).isDirectory()) {
        scanDir(full, relPath);
        continue;
      }
      if (!/\.(brs|xml)$/.test(name)) continue;
      const text = fs.readFileSync(full, "utf8");
      if (name.endsWith(".xml")) {
        const hits = text.match(/<Video\b/g);
        if (hits) videoTags += hits.length;
      }
      const stripped = text.replace(/^\s*'.*$/gm, "");
      const uiHits = stripped.match(/\buiAct\b/g);
      if (uiHits) {
        uiActRefs += uiHits.length;
        problems.push(`${relPath}: referencia uiAct`);
      }
      if (!relPath.endsWith("components/Store.brs")) {
        const flushes = stripped.match(/\bFlush\s*\(/g);
        if (flushes) {
          flushOutsideStore += flushes.length;
          problems.push(`${relPath}: Flush() fuera de Store.brs`);
        }
      }
    }
  };
  scanDir(path.join(root, "components"));
  if (videoTags > 0) problems.push(`hay ${videoTags} nodo(s) <Video> en XML; deben crearse dinamicamente bajo demanda`);
  const mainXml = fs.readFileSync(path.join(root, "components", "MainScene.xml"), "utf8");
  if (/<PlayerScreen\b/.test(mainXml)) problems.push("MainScene.xml instancia PlayerScreen al arranque");
  if (uiActRefs > 0) problems.push(`uiAct sigue en ${uiActRefs} referencias activas`);
  if (flushOutsideStore > 0) problems.push(`Flush() en ${flushOutsideStore} puntos fuera de Store.brs`);
  if (problems.length) {
    fail("fase 3A estatico", problems.join("\n"));
  } else {
    pass("fase 3A estatico  0 <Video> XML, 0 uiAct, 0 Flush fuera de Store.brs");
  }
}


// ---------- 2d. Fase 3B: fan-in MainScene, I18n particionado y storeFiles fuera de m.global ----------
function literalLCalls(src) {
  const out = [];
  const re = /(?<![A-Za-z0-9_])L\s*\(\s*"((?:[^"]|"")*)"\s*\)/g;
  let m;
  while ((m = re.exec(src))) out.push(m[1].replace(/""/g, '"'));
  return out;
}

function decodeXmlText(s) {
  return s
    .replace(/&quot;/g, '"')
    .replace(/&apos;/g, "'")
    .replace(/&lt;/g, "<")
    .replace(/&gt;/g, ">")
    .replace(/&amp;/g, "&");
}

function checkPhase3BStatic() {
  const problems = [];
  const mainXml = fs.readFileSync(path.join(root, "components", "MainScene.xml"), "utf8");
  const mainScripts = [...mainXml.matchAll(/<script\b[^>]*\buri="pkg:\/components\/([^"]+\.brs)"/g)].map((m) => m[1]);
  if (mainScripts.length > 16) problems.push(`MainScene.xml incluye ${mainScripts.length} scripts (> 16)`);
  if (mainScripts.length === 0) problems.push("MainScene.xml no incluye scripts");

  const scanFiles = (dir, rel = "components") => {
    const out = [];
    for (const name of fs.readdirSync(dir).sort()) {
      const full = path.join(dir, name);
      const relPath = `${rel}/${name}`;
      if (fs.statSync(full).isDirectory()) out.push(...scanFiles(full, relPath));
      else if (/\.(brs|xml)$/.test(name)) out.push({ full, relPath });
    }
    return out;
  };
  const allFiles = [...scanFiles(path.join(root, "components")), ...scanFiles(path.join(root, "source"), "source")];
  const taskOnlyFs = new Set(["Iptv.brs", "Vod.brs", "VodBuild.brs"]);
  for (const { full, relPath } of allFiles) {
    const text = fs.readFileSync(full, "utf8");
    const stripped = text.replace(/^\s*'.*$/gm, "");
    if (/\bstoreFiles\b/.test(stripped)) problems.push(`${relPath}: referencia storeFiles`);
    if (/\bstoreIndexReady\b/.test(stripped)) problems.push(`${relPath}: referencia storeIndexReady`);
    if (/\.global\.i18n\b/.test(stripped)) problems.push(`${relPath}: copia directa de m.global.i18n`);
    if (/\bSt_UiFs\b/.test(stripped)) problems.push(`${relPath}: referencia St_UiFs (roFileSystem en Render Thread)`);
    if (/CreateObject\s*\(\s*"roFileSystem"/i.test(stripped)) {
      const base = path.basename(relPath);
      const inTaskOrMain = relPath === "source/main.brs" || relPath.startsWith("components/tasks/") || taskOnlyFs.has(base);
      if (!inTaskOrMain) {
        if (relPath === "components/Store.brs") {
          const matches = stripped.match(/CreateObject\s*\(\s*"roFileSystem"/gi) || [];
          if (matches.length !== 1 || !/if\s+St_IsTask\(\)\s+then\s+m\.stFs\s*=\s*CreateObject\s*\(\s*"roFileSystem"\s*\)/i.test(stripped)) {
            problems.push(`${relPath}: roFileSystem sin guarda St_IsTask()`);
          }
        } else {
          problems.push(`${relPath}: CreateObject("roFileSystem") en script UI`);
        }
      }
    }
  }

  const manifestPath = path.join(root, "assets", "i18n_partitions.json");
  if (!fs.existsSync(manifestPath)) {
    problems.push("falta assets/i18n_partitions.json");
  } else {
    let manifest = {};
    try {
      manifest = JSON.parse(fs.readFileSync(manifestPath, "utf8"));
    } catch (err) {
      problems.push(`assets/i18n_partitions.json invalido: ${err.message}`);
    }
    const en = JSON.parse(fs.readFileSync(path.join(root, "locale", "en.json"), "utf8"));
    const enKeys = new Set(Object.keys(en));
    const months = ["ene", "feb", "mar", "abr", "may", "jun", "jul", "ago", "sep", "oct", "nov", "dic"];
    for (const { full, relPath } of walkXml(path.join(root, "components"))) {
      const text = fs.readFileSync(full, "utf8");
      if (!text.includes('pkg:/components/I18n.brs')) continue;
      const comp = text.match(/<component\b[^>]*\bname="([^"]+)"/);
      if (!comp) continue;
      const name = comp[1];
      if (name === "MainScene") continue;
      if (!text.includes('pkg:/components/services/I18nService.brs')) {
        problems.push(`${relPath}: incluye I18n.brs sin services/I18nService.brs`);
      }
      const keys = new Set();
      const uris = [...text.matchAll(/<script\b[^>]*\buri="pkg:\/\/?components\/([^"]+\.brs)"/g)].map((m) => m[1]);
      let usesLTexts = false;
      for (const uri of uris) {
        const scriptPath = path.join(root, "components", uri);
        if (!fs.existsSync(scriptPath)) continue;
        const src = fs.readFileSync(scriptPath, "utf8");
        for (const k of literalLCalls(src)) if (enKeys.has(k)) keys.add(k);
        if (uri === "UtilApp.brs") for (const k of months) if (enKeys.has(k)) keys.add(k);
        if (/\bL_Texts\s*\(/.test(src)) usesLTexts = true;
      }
      if (usesLTexts) {
        for (const m of text.matchAll(/\btext="([^"]*)"/g)) {
          const val = decodeXmlText(m[1]);
          if (enKeys.has(val)) keys.add(val);
        }
      }
      const part = manifest[name];
      if (!Array.isArray(part)) {
        problems.push(`${name}: sin particion en assets/i18n_partitions.json`);
        continue;
      }
      if (part.length >= enKeys.size) problems.push(`${name}: la particion copia el diccionario completo`);
      const set = new Set(part);
      for (const k of keys) {
        if (!set.has(k)) problems.push(`${name}: falta clave "${k}" en su particion i18n`);
      }
    }
  }

  if (problems.length) fail("fase 3B estatico", problems.slice(0, 40).join("\n"));
  else {
    pass(`fase 3B estatico  MainScene.xml ${mainScripts.length} scripts (<=16), 0 storeFiles/storeIndexReady, i18n particionado`);
  }
}

// ---------- 3. Empaquetado: manifest presente, tamano < 4 MiB y overlay Config.brs ----------
function readZipEntry(zipBuf, targetName) {
  let pos = 0;
  while (pos + 30 <= zipBuf.length) {
    if (zipBuf.readUInt32LE(pos) !== 0x04034b50) break;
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
      throw new Error(`metodo zip no soportado (${method}) para ${targetName}`);
    }
    pos = dataStart + compSize;
  }
  return null;
}

function checkPackage() {
  const tmp = fs.mkdtempSync(path.join(os.tmpdir(), "nuvio-pkg-"));
  const outDefault = path.join(tmp, "nuvio-roku.zip");
  const outOverlay = path.join(tmp, "nuvio-roku-overlay.zip");
  const dummyCfgPath = path.join(tmp, "DummyConfig.brs");
  const dummyToken = "DUMMY_TEST_ONLY_TOKEN_987654";
  const dummyCfg = [
    "function Config_NuvioServer() as string",
    `    return "https://dummy.example.invalid/${dummyToken}"`,
    "end function",
    "function Config_NuvioWeb() as string",
    '    return "https://web.dummy.example.invalid"',
    "end function",
    "",
  ].join("\n");
  fs.writeFileSync(dummyCfgPath, dummyCfg, "utf8");
  const cleanEnv = { ...process.env };
  delete cleanEnv.NUVIO_CONFIG_FILE;

  try {
    const repoCfg = fs.readFileSync(path.join(root, "components", "Config.brs"));
    const stdout = execFileSync(process.execPath, [path.join(root, "tools", "package.mjs"), "--out", outDefault], {
      cwd: root,
      env: cleanEnv,
      encoding: "utf8",
      timeout: 60000,
    });
    const stat = fs.statSync(outDefault);
    if (stat.size >= 4 * 1024 * 1024) throw new Error(`zip de ${stat.size} bytes >= 4 MiB`);
    const buf = fs.readFileSync(outDefault);
    if (buf.readUInt32LE(0) !== 0x04034b50) throw new Error("cabecera zip invalida");
    for (const reqFile of ["manifest", "web/index.html", "web/index-en.html"]) {
      if (!buf.includes(Buffer.from(reqFile, "utf8"))) {
        throw new Error(`falta ${reqFile} en el zip`);
      }
    }
    const packedDefaultCfg = readZipEntry(buf, "components/Config.brs");
    if (!packedDefaultCfg || !packedDefaultCfg.equals(repoCfg)) {
      throw new Error("sin NUVIO_CONFIG_FILE, components/Config.brs en el zip debe coincidir con el del repo");
    }

    const overlayStdout = execFileSync(
      process.execPath,
      [path.join(root, "tools", "package.mjs"), "--out", outOverlay, "--require-config"],
      {
        cwd: root,
        env: { ...cleanEnv, NUVIO_CONFIG_FILE: dummyCfgPath },
        encoding: "utf8",
        timeout: 60000,
      }
    );
    if (overlayStdout.includes(dummyToken)) {
      throw new Error("tools/package.mjs filtro contenido/claves de NUVIO_CONFIG_FILE en logs");
    }
    const packedOverlayCfg = readZipEntry(fs.readFileSync(outOverlay), "components/Config.brs");
    if (!packedOverlayCfg || packedOverlayCfg.toString("utf8") !== dummyCfg) {
      throw new Error("con NUVIO_CONFIG_FILE, components/Config.brs en el zip no fue sustituido");
    }

    let missingRejected = false;
    try {
      execFileSync(process.execPath, [path.join(root, "tools", "package.mjs"), "--out", path.join(tmp, "bad.zip")], {
        cwd: root,
        env: { ...cleanEnv, NUVIO_CONFIG_FILE: path.join(tmp, "no-existe.brs") },
        encoding: "utf8",
        stdio: "pipe",
        timeout: 60000,
      });
    } catch {
      missingRejected = true;
    }
    if (!missingRejected) throw new Error("NUVIO_CONFIG_FILE inexistente debe fallar el empaquetado");

    pass(`empaquetado  ${stat.size} bytes (${(stat.size / 1048576).toFixed(2)} MiB) < 4 MiB, overlay Config.brs OK`);
    if (process.env.NUVIO_TEST_VERBOSE) process.stdout.write(stdout);
  } catch (err) {
    fail("empaquetado", err.stdout ? String(err.stdout) : err.message);
  } finally {
    fs.rmSync(tmp, { recursive: true, force: true });
  }
}

// ---------- 4. Suites unitarias .brs via brs-node --no-sg ----------
const p = (rel) => path.join(root, rel);
const corePure = [p("components/UtilPure.brs")];
const core = [
  p("components/Config.brs"),
  p("components/services/I18nService.brs"),
  p("components/I18n.brs"),
  ...corePure,
  p("components/UtilApp.brs"),
];
const assertLib = p("tests/support/assert.brs");
const mocks = p("tests/support/mocks.brs");

const suites = [
  { name: "test_addon.brs", files: [...core, p("components/Addon.brs"), assertLib, mocks] },
  { name: "test_streams.brs", files: [...core, p("components/Streams.brs"), assertLib, mocks] },
  { name: "test_util.brs", files: [...core, assertLib] },
  { name: "test_debrid.brs", files: [...core, p("components/Debrid.brs"), p("components/Cloud.brs"), assertLib, mocks] },
  { name: "test_store.brs", files: [...core, p("components/Store.brs"), assertLib] },
  { name: "test_i18n.brs", files: [...core, assertLib] },
  { name: "test_util_pure.brs", files: [...corePure, assertLib] },
  { name: "test_http_swr.brs", files: [...core, p("components/Http.brs"), p("components/Store.brs"), p("components/Playback.brs"), assertLib] },
  { name: "test_device_profile.brs", files: [...corePure, p("components/core/DeviceProfile.brs"), p("components/ui/Router.brs"), assertLib] },
  { name: "test_section_queue.brs", files: [...core, p("components/Store.brs"), assertLib] },
  { name: "test_iptv_home.brs", files: [...core, p("components/IptvPrefs.brs"), assertLib] },
  { name: "test_update.brs", files: [...corePure, p("components/tasks/UpdateTask.brs"), assertLib] },
  { name: "test_playback_failover.brs", files: [...core, p("components/Streams.brs"), p("components/Playback.brs"), assertLib, mocks] },
  { name: "test_continue_cache.brs", files: [...corePure, p("components/Content.brs"), assertLib] },
  { name: "test_i18n_service.brs", files: [...core, p("components/Store.brs"), assertLib] },
  { name: "test_subtitle_sync.brs", files: [...core, p("components/core/ChapterSkip.brs"), p("components/Store.brs"), p("components/views/PlayerExtras.brs"), assertLib] },
  { name: "test_subtitle_container.brs", files: [...corePure, p("components/core/SubtitleContainer.brs"), assertLib] },
  { name: "test_subtitle_autosync.brs", files: [...corePure, p("components/core/SubtitleAutoSync.brs"), assertLib] },
  { name: "test_embedded_subs.brs", files: [...corePure, p("components/core/SubtitleContainer.brs"), p("components/core/EmbeddedSubs.brs"), assertLib] },
  { name: "test_embedded_state.brs", files: [...core, p("components/core/ChapterSkip.brs"), p("components/Store.brs"), p("components/views/PlayerExtras.brs"), assertLib] },
  { name: "test_phase6a.brs", files: [...core, p("components/Store.brs"), assertLib] },
  { name: "test_track_prefs.brs", files: [...core, p("components/Store.brs"), assertLib] },
  { name: "test_chapters.brs", files: [...corePure, p("components/core/SubtitleContainer.brs"), p("components/core/ChapterSkip.brs"), assertLib] },
  { name: "test_chapter_skip.brs", files: [...corePure, p("components/core/ChapterSkip.brs"), assertLib] },
  { name: "test_phase6e.brs", files: [...core, p("components/core/ChapterSkip.brs"), p("components/Store.brs"), p("components/views/PlayerExtras.brs"), assertLib] },
  { name: "test_phase7.brs", files: [...corePure, assertLib] },
  { name: "test_episode_map.brs", files: [...corePure, p("components/core/EpisodeMap.brs"), assertLib] },
  { name: "test_track_map.brs", files: [...corePure, p("components/core/EpisodeMap.brs"), p("components/core/EpisodeMapCache.brs"), p("components/TrackMap.brs"), assertLib] },
];

function runSuite(suite) {
  return new Promise((resolve) => {
    execFile(
      process.execPath,
      [cli, "--no-sg", ...suite.files, path.join(root, "tests", suite.name)],
      { cwd: root, timeout: 45000, maxBuffer: 16 * 1024 * 1024 },
      (error, stdout, stderr) => {
        const out = String(stdout || "");
        const err = String(stderr || "");
        const passed = (out.match(/^ok /gm) || []).length;
        const good =
          !error &&
          /^fim$/m.test(out) &&
          !/^FALHOU /m.test(out) &&
          !/EXIT_BRIGHTSCRIPT_CRASH/.test(out + err) &&
          passed > 0;
        resolve({ good, name: suite.name, passed, detail: out + err });
      }
    );
  });
}

(async () => {
  console.log("== Validaciones estaticas ==");
  checkLocales();
  checkXmlIds();
  checkScriptGraph();
  checkPhase3Static();
  checkPhase3BStatic();
  checkPackage();

  console.log("\n== Suites unitarias (brs-node --no-sg) ==");
  const results = await Promise.all(suites.map(runSuite));
  for (const r of results) {
    if (r.good) pass(`${r.name}  ${r.passed} verificaciones`);
    else fail(`${r.name}`, r.detail);
  }

  if (failed) {
    console.log("\nResultado: FALLO");
    process.exitCode = 1;
  } else {
    const total = results.reduce((n, r) => n + r.passed, 0);
    console.log(`\nResultado: OK (${results.length} suites, ${total} verificaciones)`);
  }
})();
