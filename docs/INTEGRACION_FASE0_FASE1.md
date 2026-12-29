# Revision Tecnica e Integracion de Fases 0 y 1 (`JoshRob297/nuvio-roku-integration`)

- **Rama de integracion:** `JoshRob297/nuvio-roku-integration` (creada desde `main` en `a4f130e6`).
- **Lead tecnico:** Neon (`orca_session_id:eaeb65ec-2aa2-4ea0-aabd-6e87fd164012`).
- **Orden de integracion ejecutado:** `deepseek-ci` (`2be7e1fa` -> `2a08352f`) -> `deepseek-perf` (`2976da6f` -> `dfb5cb9c`) -> `deepseek-render` (`93e8164f` -> `36eeee74`) -> correcciones de revision del lead (`f828e87a`) -> docs de arquitectura (`27c93e73`).
- **Conflictos de merge:** 0 conflictos entre los 3 commits de DeepSeek.

---

## 1. Revision Tecnica por Subagente

### 1.1 `deepseek-ci` (`JoshRob297/nuvio-roku-ds-ci`, commit `2be7e1fa`)
- **Frontera de archivos:** Cumplida al 100%; no modifico `components/`, `source/`, `locale/`, `images/` ni `manifest`.
- **Calidad:** `package.json`, `bsconfig.json`, `tools/bs1140.mjs` (gate/ratchet en 98), `tests/run.js`, 6 suites `.brs` (694 checks reales en `brs-node --no-sg`), validacion de `locale/*.json`, validacion de colisiones XML y `.github/workflows/ci.yml` con acciones pineadas por SHA son solidos.
- **Defecto critico encontrado y corregido en integracion (`f828e87a`):**
  - `tools/package.mjs:13` omitia `"web"` en `INCLUDE_ROOTS`. `components/tasks/ServerTask.brs:6-9` lee `pkg:/web/index.html`, `pkg:/web/index-en.html` y `pkg:/web/index-pt.html` para la web de configuracion movil en el puerto `8888`. Sin `"web"`, cualquier `.zip` generado por `npm run package` rompia la pagina movil.
  - **Correccion aplicada:** se agrego `"web"` a `INCLUDE_ROOTS` en `tools/package.mjs` y se agrego asercion en `tests/run.js` verificando `manifest`, `web/index.html` y `web/index-en.html` dentro del `.zip`.

### 1.2 `deepseek-perf` (`JoshRob297/nuvio-roku-ds-perf`, commit `2976da6f`)
- **Frontera de archivos:** Toco `components/Store.brs` (+6/-1 lineas en `St_SaveProgress`) fuera de su lista inicial; cambio revisado y **aprobado** porque agrega una guarda de timestamps valida (`ToInt(e.updated, 0) > ToInt(entry.updated, 0)`).
- **Verificaciones especificas:**
  - `Dbg_Log` (`components/Util.brs:1000-1042`): en Render Thread imprime a consola y guarda en buffer circular `m.dbgBuf` (tope 120 lineas) con **0 I/O a disco**; en `Task` (`m.top.isSubtype("Task")`) mantiene `Dbg_LogFile`. Coexiste limpiamente con `onMemWarning()` de `deepseek-render` (cero disco al recibir alerta de memoria).
  - `Re_Get` (`components/Util.brs:11-20`, `components/Streams.brs`): cache de `roRegex` por VM acotada a 64 entradas; sin regresiones en las 157 verificaciones de `test_streams.brs`.
  - Doble `sourceCards()` eliminado en `components/Playback.brs:907`.
  - `ServerTask.brs:51-55`: `roByteArray.Slice(0, n)` + `Append` verificado como oficial en Roku OS (`ifArraySlice`) y funcional en `brs-node 2.7.3`.
  - `ProgressSaveTask.xml`: incluye `Config.brs`, `I18n.brs`, `Util.brs`, `Store.brs` y `ProgressSaveTask.brs`; no agrega ningun `BS1140` (se mantiene exactamente en 98).
- **Defectos de concurrencia encontrados y corregidos en integracion (`f828e87a`):**
  1. **Carrera de arranque en `ProgressSaveTask`:** `Playback.brs` ejecutaba `control = "RUN"` e inmediatamente `request = req` antes de que `saveLoop()` llegara a `m.top.observeField("request", port)`, pudiendo perder el primer guardado periodico. Corregido evaluando `m.top.request` inicial inmediatamente despues de `observeField` con control `lastId`.
  2. **Resurreccion de item completado (`>95%`) o cambio de perfil durante el debounce de 120 ms:** si `saveProgress_Run()` ejecutaba `St_RemoveProgress(metaId)` mientras un guardado periodico dormia en `wait(120, port)`, al despertar `St_SaveProgress` no encontraba `metaId` en `St_Progress()` y volvia a escribir el item eliminado. Corregido agregando `cancelSeq` y `stop` a `ProgressSaveTask.xml`/`.brs`, invocando `Progress_CancelPending()` al inicio de `saveProgress_Run()` y validando `req.profileId = St_ActiveProfile().id` dentro de `ProgressSave_Run`.

### 1.3 `deepseek-render` (`JoshRob297/nuvio-roku-ds-render`, commit `93e8164f`)
- **Frontera de archivos:** Cumplida al 100%; no toco `Mask.brs`, `Util.brs`, `Playback.brs`, `Streams.brs` ni `ServerTask.brs`.
- **Verificaciones especificas:**
  - `onMemWarning()` (`components/MainScene.brs:1359-1375`): throttle de 2 s, detiene `Poster_Stop()`, llama `Gif_Hide()`, limpia `m.metaCache`, `m.logoCache`, `m.posterMap`, `m.posterOrder` y `m.global.gifCard`/`gifUrl`, registrando memoria con `Dbg_Log` sin I/O en hilo UI.
  - `PosterItem.xml`/`.brs`: elimina `<MaskGroup>` (reemplazado por `<Group>` + `Mask_Caps(..., true)`) y elimina la tormenta de `m.global.uiAct` en frames intermedios de `focusPercent`. `Mask.brs` quedo intacto y sigue sirviendo a `Avatar`, `DetailsScreen`, `ExpandedCard`, `NavRail`, `PlayerExtras` y `ProfilePicker`.
  - `Gif_Load`/`Gif_Pump`/`Gif_Hide`: reducido a 8/12 frames y concurrencia 2/3, con limpieza de hijos en `m.gifArt`.
  - `PosterCacheTask.brs`: respeta `m.top.cancel`, usa `index.json`, cuota de 120 archivos, edad 7 d y gracia 300 s; `m.posterMap` acotado FIFO a 160 entradas.
- **Defectos menores encontrados y corregidos en integracion (`f828e87a`):**
  1. `MainScene.brs` (`onPosterCache`): faltaba `task.unobserveField("result")` al finalizar normalmente `PosterCacheTask`. Agregado.
  2. `MainScene.brs` (`onGifFrame`): guarda invertida `if m.gifLoadNext < m.gifEnd` corregida a `if m.gifLoadNext > m.gifEnd`.
  3. `PosterCacheTask.brs` (`Pc_Trim`): se agrego eliminacion de archivos `.part` huerfanos dejados por cierres abruptos previos.

---

## 2. Resultados del Pipeline CI tras Integracion y Fixes

Comando ejecutado: `npm ci --ignore-scripts && npm run ci` (verificado antes y despues de `f828e87a`).

| Gate | Resultado | Detalle |
|---|---|---|
| `npm run lint` (`bsc`) | **PASS** | `0` errores de sintaxis / tipos |
| `npm run bs1140` | **PASS** | `98` `BS1140` (exactamente igual al baseline; `0` nuevos) |
| `locale/*.json` | **PASS** | `11` archivos, `1,339` claves consistentes con `en.json` |
| `ids XML` | **PASS** | `52` componentes, `522` usos, `0` colisiones nuevas (3 preexistentes allowlisteadas) |
| Suites `brs-node --no-sg` | **PASS** | **6 suites, 701 verificaciones** (694 base + 7 nuevas de `Re_Get`, `Dbg_Log` UI buffer y `roByteArray.Slice`+`Append`) |
| `npm run package` | **PASS** | `dist/nuvio-roku.zip`: **722 archivos**, **`1,827,097` bytes (`1.74 MiB`) < `4 MiB`**, incluye `web/index.html`, `web/index-en.html` y `web/index-pt.html` |

---

## 3. Plan de Tareas Concretas de Fase 2 (Siguiente Grupo DeepSeek)

Todos los workers de Fase 2 deben partir de la rama de integracion (`JoshRob297/nuvio-roku-integration`), respetar fronteras exclusivas de archivos, correr `npm run ci` y no hacer push a `upstream` ni abrir PRs.

### Worker 2A: `deepseek-hygiene` (Cero `BS1140` y colisiones XML)
- **Objetivo:** Llevar `BS1140` de `98` a `0` y eliminar las 3 colisiones de `id` XML preexistentes.
- **Archivos objetivo:** `components/Util.brs` (dividir en `UtilPure.brs` + `UtilApp.brs` para resolver 68 `BS1140`), `components/Debrid.brs` (13), `components/Plex.brs` (6), `components/Cloud.brs` (5), `components/Servers.brs` (3), `components/Vod.brs` (2), `components/Account.brs` (1), XMLs afectados (incluyendo renombrar las 3 colisiones `ListScreen id="list"` y `ActionSheet id="panel"`), `bsconfig.json` (quitar `ignoreErrorCodes: [1140]`), `tools/bs1140.mjs` (`BASELINE = 0`) y `tests/run.js` (`KNOWN_XML_COLLISIONS` vacio).
- **Done:** `bsc` con `0` errores sin `ignoreErrorCodes`, `0` colisiones XML y `npm run ci` en verde.

### Worker 2B: `deepseek-store-net` (Store asincrono, red SWR y arranque rapido de video)
- **Objetivo:** Sacar `roRegistrySection.Flush()` y escrituras frecuentes de `Store.brs` del Render Thread, eliminar cascadas bloqueantes de red y reducir TTFF.
- **Archivos objetivo:** `components/Store.brs`, `components/tasks/ProgressSaveTask.*` (evolucionar a `StoreWriteTask` o cola unificada con coalesce), `components/Http.brs`, `components/tasks/CatalogTask.brs` (SWR: usar manifests cacheados sin esperar 15 s), `components/tasks/StreamTask.brs` (reusar `Http.brs` con `Json_Parse` seguro y emitir LAN/VOD/Debrid sin esperar timeouts de 25 s de addons caidos), `components/Playback.brs` (reducir bloqueo `subsWait` de 4 s a `<= 600 ms` + telemetria TTFF en `m.ctx.metrics` usando `LogRing`).
- **Done:** 0 `Flush()` en rutas calientes de UI; tests unitarios de `Http`/SWR/failover en `brs-node`; `npm run ci` en verde.

### Worker 2C: `deepseek-shell` (Shell lazy, `<Video>` unico, salida de `m.global` e i18n)
- **Objetivo:** Reducir RAM base y tiempo de arranque en Roku TV de gama baja.
- **Archivos objetivo:** `source/main.brs`, `components/MainScene.xml` (absorber y eliminar `MainSceneBase.xml`), `components/MainScene.brs` + nuevo `components/ui/Router.brs` y `components/core/DeviceProfile.brs` (perfiles `low`/`mid`/`high`), `components/views/Hero.*`, `DetailsScreen.*`, `ExpandedCard.*`, `LiveScreen.*`, `PosterItem.*`, `components/I18n.brs`, `manifest` (`splash_min_time`), `images/glow.png`.
- **Alcance clave:**
  1. Instanciacion lazy + `onUnmount()` limpio (con `unobserveField` y `removeChild`) para `LiveScreen`, `PlayerScreen`, `DetailsScreen`, `SettingsScreen`, `StreamsScreen`, `TrailerPlayer`, `PartyPanel`, `AmbientMode`, `MiniKeyboard` y overlays.
  2. Regla `<Video>` unico: quitar los `<Video>` embebidos de `Hero.xml:22`, `DetailsScreen.xml:22` y `ExpandedCard.xml:22` (**0 `<Video>` al arranque**).
  3. Eliminar el deep-copy de `m.global.i18n` (~100 KB) en tarjetas recicladas (`PosterItem`, `StreamCard`) y retirar `m.global.uiAct`, `focusCard` y `expand*` en perfil `low`.
  4. Corregir `loadWidth`/`loadHeight` duplicados en `LiveScreen.xml:30-31,54` y optimizar `images/glow.png` (`290 KB`).
- **Done:** Arranque con `0` nodos `<Video>` instanciados; `<script>` en `MainScene.xml` reducido significativamente; `onMemWarning()` desmonta pantallas ocultas; `npm run ci` en verde y `.zip <= 2.0 MiB`.

*Nota de secuencia recomendada:* lanzar `deepseek-hygiene` (2A) primero o fusionarlo antes de cerrar 2B/2C, ya que dividir `Util.brs` y limpiar XML toca archivos transversales; 2B y 2C pueden trabajar en paralelo sobre fronteras separadas (`Store`/`Http`/`Tasks`/`Playback` vs `MainScene`/`Router`/`Views`/`I18n`) si 2A ya esta integrado.
