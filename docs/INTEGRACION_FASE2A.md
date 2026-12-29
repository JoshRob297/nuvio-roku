# Revision Tecnica e Integracion de Fase 2A (`BS1140 = 0` y Colisiones XML = 0)

- **Rama de integracion:** `JoshRob297/nuvio-roku-integration` (actualizada por fast-forward desde `29dd8b19` hasta `0b9ddfbe`, mas este documento).
- **Subagente revisado:** `deepseek-hygiene` (`ctx_1208207f1eb2`, rama `JoshRob297/nuvio-roku-ds-hygiene`, commits `0afb49c9` y `0b9ddfbe`).
- **Lead tecnico:** Neon (`orca_session_id:eaeb65ec-2aa2-4ea0-aabd-6e87fd164012`).
- **Veredicto:** **APROBADO E INTEGRADO SIN CORRECCIONES REQUERIDAS.**

---

## 1. Verificacion de Checklist y Auditoria del Diff

1. **Paridad exacta de firmas en el split `Util.brs` -> `UtilPure.brs` + `UtilApp.brs`:**
   - Comparacion automatizada (`comm -3`) de todas las declaraciones `function`/`sub` entre `29dd8b19:components/Util.brs` y `0afb49c9:components/UtilPure.brs` + `UtilApp.brs`: **0 diferencias** (`74` funciones en `UtilPure.brs` + `11` funciones en `UtilApp.brs` = `85` totales).
   - `UtilPure.brs` tiene 0 dependencias de `I18n`, `Store`, `Http` o UI, validado por la nueva suite `tests/test_util_pure.brs` (48 verificaciones) y por `checkScriptGraph()` en `tests/run.js`.
   - `components/Util.brs` eliminado y 0 referencias residuales en XML/BRS.
2. **Alineacion de includes XML (33 XMLs):**
   - `UtilPure.brs` incluido en 33 XMLs; `UtilApp.brs` solo en los 15 XMLs que invocan funciones dependientes de `L()` (siempre junto a `I18n.brs` y `UtilPure.brs`); `ProfilePin.xml` limpio sin `Util` innecesario.
   - `MainScene.xml` y `MainSceneBase.xml` mantienen paridad exacta (incluyen `UtilPure.brs`, `UtilApp.brs`, `Http.brs` e `id="listScreen"`).
   - `PartyTask.xml` y `ServerTask.xml` incluyen `Mdb.brs` (resuelve `Mdb_Token` en `Account.brs`).
   - `IptvTask.xml`, `MetaTask.xml`, `ServerTask.xml` y `StreamTask.xml` incluyen `Content.brs` + `UtilApp.brs` (resuelve `Catalog_ItemData`/`TypeLabel` en `Vod.brs`).
3. **Referencias a IDs renombrados (`list` -> `listScreen`, `panel` -> `actionPanel`):**
   - `MainScene.brs:21` actualizado a `m.list = m.top.findNode("listScreen")`.
   - `PlayerScreen.brs:46` actualizado a `m.panel = m.top.findNode("actionPanel")`.
   - Auditoria `git grep` sobre todo `components/`: todos los `findNode("list")` y `findNode("panel")` restantes corresponden a nodos internos legitimos (`ActionSheet`, `DiscoverBar`, `ListScreen`, `NavRail`, `RecentSearches`, `SourcesPanel`) y existen **0** comparaciones `.id = "list"` o `.id = "panel"`.
4. **Gates estrictos activados:**
   - `bsconfig.json`: eliminada la clave `ignoreErrorCodes`.
   - `tools/bs1140.mjs`: `BASELINE = 0` con verificacion estricta `bs1140 !== 0`.
   - `tests/run.js`: `KNOWN_XML_COLLISIONS` eliminada (0 colisiones permitidas) + nueva validacion `checkScriptGraph()`.

---

## 2. Evidencia de Ejecucion CI sobre `JoshRob297/nuvio-roku-integration`

Comando ejecutado: `npm ci --ignore-scripts && npm run ci` tras integrar `0afb49c9` y `0b9ddfbe`.

| Gate | Resultado | Evidencia |
|---|---|---|
| `npm run lint` (`bsc`, sin `ignoreErrorCodes`) | **PASS** | `0` errores |
| `npm run bs1140` | **PASS** | `BS1140 actuales: 0 (baseline: 0)`, `Otros errores bsc: 0` |
| `locale/*.json` | **PASS** | `11` archivos, `1,339` claves consistentes con `en.json` |
| `ids XML` | **PASS** | `52` componentes, `522` usos (`0` colisiones) |
| `grafo scripts` | **PASS** | `52` XML, `UtilPure` sin dependencias, `UtilApp` con `I18n+UtilPure`, sin `BS1140` ignorado |
| Suites `brs-node --no-sg` | **PASS** | **7 suites, 749 verificaciones** (`test_addon` 64, `test_streams` 157, `test_util` 242, `test_debrid` 139, `test_store` 69, `test_i18n` 30, `test_util_pure` 48) |
| `npm run package` | **PASS** | `dist/nuvio-roku.zip`: **723 archivos**, **`1,827,989` bytes (`1.74 MiB`) < `4 MiB`**, incluye `web/index*.html`, `UtilPure.brs` y `UtilApp.brs` (sin `Util.brs`) |

**Pendientes conocidos a vigilar (sin bloqueo para 2B/2C):**
- Humo en la Roku TV fisica del owner abriendo `ListScreen` (busqueda/categorias) y `ActionSheet` dentro de `PlayerScreen` (subtitulos/audio/fuentes) para validar `listScreen` y `actionPanel`.
- Evaluar en TV real el costo de memoria de haber sumado `Content.brs` en 4 tareas y `Http.brs` en `MainScene` (en Fase 2C/3 se reducira el fan-in de `MainScene` de 31 scripts a `<= 12`).
- Los 2 errores `BSLINT1003` preexistentes en `components/Iptv.brs:818` (`start1`/`stop1`) pueden corregirse en integracion o en un ajuste menor separado antes de habilitar reglas de strictness de `bslint`.

---

## 3. Autorizacion y Fronteras para Lanzamiento en Paralelo de Fase 2B y Fase 2C

**Veredicto de coordinacion:** **SI, `deepseek-store-net` (2B) y `deepseek-shell` (2C) pueden lanzarse en paralelo de inmediato desde el HEAD actual de `JoshRob297/nuvio-roku-integration`**, siempre que respeten estrictamente esta matriz anti-conflictos y las reglas de convivencia derivadas del analisis de `Playback.brs`:

### 3.1 Fronteras exclusivas de archivos

| Worker | Rama base | Archivos de propiedad exclusiva | Archivos PROHIBIDOS |
|---|---|---|---|
| **2B: `deepseek-store-net`** | `JoshRob297/nuvio-roku-integration` (HEAD post-2A) | `components/Store.brs`, `components/Http.brs`, `components/Playback.brs`, `components/tasks/ProgressSaveTask.*` (o nuevo `StoreWriteTask.*`), `components/tasks/CatalogTask.*`, `components/tasks/StreamTask.*`, nuevo test `tests/test_http_swr.brs` (y registro en `tests/run.js`), `docs/PHASE2B_STORE_NET.md` | `source/main.brs`, `components/MainScene.xml`, `components/MainSceneBase.xml`, `components/MainScene.brs`, `components/I18n.brs`, `components/views/**`, `manifest`, `images/**` |
| **2C: `deepseek-shell`** | `JoshRob297/nuvio-roku-integration` (HEAD post-2A) | `source/main.brs`, `components/MainScene.xml` (absorber y eliminar `MainSceneBase.xml`), `components/MainScene.brs`, nuevos `components/core/DeviceProfile.brs` y `components/ui/Router.brs`, `components/I18n.brs`, `components/views/Hero.*`, `DetailsScreen.*`, `ExpandedCard.*`, `LiveScreen.xml`, `PosterItem.*`, `manifest`, `images/glow.png`, nuevo test `tests/test_device_profile.brs` (y registro en `tests/run.js`), `docs/PHASE2C_SHELL.md` | `components/Store.brs`, `components/Http.brs`, `components/Playback.brs`, `components/tasks/CatalogTask.*`, `components/tasks/StreamTask.*`, `components/tasks/ProgressSaveTask.*`, `components/tasks/StoreWriteTask.*` |

### 3.2 Ajustes tecnicos clave para evitar conflictos y regresiones entre 2B y 2C

1. **Ajuste de `subsWait` sin tocar `MainScene.xml` (2B):** `deepseek-store-net` debe ajustar `m.subsWait.duration = 0.6` en runtime dentro de `Playback.brs` (`Play_Begin()`) en lugar de editar `MainScene.xml:191`.
2. **Retrocompatibilidad de `Store.brs` con `m.global.storeFiles` (2B):** mientras 2C refactoriza `MainScene.brs`, `Store.brs` debe mover escrituras y `roRegistrySection.Flush()` a `StoreWriteTask` / `ProgressSaveTask` con coalesce, manteniendo firmas `St_*` intactas y tolerando la presencia o ausencia de `m.global.storeFiles` sin fallar.
3. **Proteccion de `Playback.brs` respecto a pantallas lazy en `MainScene` (2C):** como `Playback.brs` (propiedad de 2B) accede directamente a `m.player`, `m.playerVideo`, `m.details`, `m.list`, `m.streamsScreen` y `m.sheet`, **en Fase 2C NO debe dejarse `m.player` ni `m.playerVideo` en `invalid` al arranque** si eso rompe accesos no protegidos en `Playback.brs`. En 2C:
   - Si hacer lazy + `onUnmount()` limpio a pantallas/overlays desacoplados de `Playback.brs`: `LiveScreen`, `SettingsScreen`, `MiniKeyboard`, `ProfilePicker`, `ProfilePin`, `AuthScreen`, `TrackAuth`, `PartyJoin`, `PartyPanel`, `AmbientMode`, `UpdatePrompt`, `RatePanel`, `ExpandedCard`, `TrailerPlayer` (con `Router` preparado para lazy general).
   - Quitar los `<Video>` embebidos de `Hero.xml:22`, `DetailsScreen.xml:22` (doble junto con `Hero`), `ExpandedCard.xml:22`, y volver lazy `LiveScreen` y `TrailerPlayer` -> reduce de **7 nodos `<Video>` al arranque a 1 solo (`PlayerScreen`)** sin tocar `Playback.brs`. El ultimo paso (`PlayerScreen` lazy -> `0` `<Video>` al arranque) se hace en integracion post-2B/2C tocando `Playback.brs` ya fusionado.
4. **Regla obligatoria heredada de 2A para ambos:** todo nuevo XML o script debe cumplir el gate estricto `npm run ci` (`0` `BS1140`, `0` colisiones XML, `UtilPure` sin dependencias de `I18n`, `.zip < 4 MiB` con `web/`).
5. **Unico punto de merge esperado:** `tests/run.js` (donde ambos agregaran 1 linea en `suites`), trivial de resolver por el lead al integrar `2B -> 2C`.
