# Integracion Fase 3B (`deepseek-i18n-fanin`)

Fecha: 2026-12-29
Rama de integracion: `JoshRob297/nuvio-roku-integration`
Rama integrada: `JoshRob297/nuvio-roku-ds-i18n-fanin` (commit `50e8c781`, base `7d2197f1`)
Documento del worker: `docs/PHASE3B_I18N_FANIN.md`

---

## 1. Revision tecnica del diff (`50e8c781`)

### 1.1 Reduccion de fan-in en `components/MainScene.xml` (33 -> 16 scripts)
- **Validado:** `MainScene.xml` compila con 16 `<script>` sin errores (`bsc` 0, `BS1140` 0, `bslint` 0 errores, 0 colisiones XML).
- **Validado:** `Http.brs`, `Debrid.brs`, `Cloud.brs`, `Servers.brs`, `Plex.brs` y `Mask.brs` salieron del scope raiz (`MainScene`), permaneciendo en las Tasks/vistas que realmente los usan; los helpers puros necesarios para la UI viven en `Settings.brs`, `Ratings` paso a `Store.brs` y `Mask_Caps` del GIF se reemplazo por `Gif_Caps` local en `MainScene.brs`.
- **Validado:** los controladores fusionados (`HomeBuild` -> `Content`, `Discover`+`LiveUi` -> `Pages`, `Sheet`+`Party`+`VodUi`+`RatingsUi`+`CloudUi` -> `Menus`, `Auth`+`Connected` -> `Settings`, `IptvLists` -> `IptvPrefs`) conservan firmas, callbacks, manejo de teclas, overlays y reproductor sin regresiones.

### 1.2 `I18nService` y particiones (`assets/i18n_partitions.json`)
- **Validado:** los 40 XML con `I18n.brs` incluyen `services/I18nService.brs`; las 39 particiones (1,981 entradas) cubren literales `L("...")`, meses de `UtilApp` y textos XML de `L_Texts` (verificado por `checkPhase3BStatic` en `tests/run.js`).
- **Hallazgo critico corregido en integracion (`components/services/I18nService.brs` y `source/main.brs`):**
  - El codigo del worker validaba `if type(rawName) = "roString"` sobre `topNode.subtype()` (y sobre las claves de `manifest[ns]` en `source/main.brs` y `I18n_Subset`).
  - En Roku OS, `topNode.subtype()` y strings no boxed devuelven `type(...) = "String"`, no `"roString"`, por lo que en TV fisica `I18n_ServiceTable` habria caido silenciosamente al diccionario completo `m.global.i18n` en todos los componentes secundarios.
  - Se corrigio en `I18nService.brs` y `source/main.brs` usando `GetInterface(..., "ifString") <> invalid` (acepta `"String"` y `"roString"`).

### 1.3 Retiro de `m.global.storeFiles` / `storeIndexReady`
- **Validado:** `0` referencias a `storeFiles` / `storeIndexReady` en `components/` y `source/`.
- **Hallazgo critico corregido en integracion (`source/main.brs`, `components/Store.brs`, `components/MainScene.brs`, `components/Pages.brs`, `components/Settings.brs`, `components/tasks/AccountTask.brs`):**
  - El commit `50e8c781` elimino el preindexado en `source/main.brs` y confio en `St_UiFs()` (`CreateObject("roFileSystem")` en Render Thread) dentro de `St_ReadFile` y `St_FileKnown`.
  - En Roku OS 16.0.4, `CreateObject("roFileSystem")` devuelve `invalid` en el Render Thread; con `uiFs = invalid`, `St_ReadFile` y `St_FileKnown` habrian reintroducido el spam de 48+ errores `ReadAsciiFile: file open for read failed` en arranque/timers y los 18 errores en `IptvPrefs.brs`.
  - **Solucion integrada (0 campos en `m.global` y 0 spam `ReadAsciiFile`):**
    1. `source/main.brs` (`Main_WriteBootIndex()`) lista `cachefs:/` y `tmp:/` en el Main Thread (donde `roFileSystem` es legal) y escribe `tmp:/nuvio_boot_idx.json` antes de `CreateScene("MainScene")`, sin agregar nada a `m.global`.
    2. `MainScene.init()` llama `St_IndexBootRead()` antes de `Mask_Global()`, poblando el indice local `m.stFiles` / `m.stIndexReady = true` desde esa unica lectura garantizada.
    3. En `Store.brs`: cuando `fs = invalid` y `uiFs = invalid` con `St_IndexReady() = true`, `St_ReadFile` omite el escaneo de rutas no indexadas y `St_FileKnown` devuelve `false` para claves ausentes (en entornos con `uiFs <> invalid` sigue usando `uiFs.Exists`).
    4. Propagacion de escrituras de Tasks sin `m.global`: `AccountTask.brs` devuelve `result.files = St_IdxTake()` (aplicado en `Sync_Handle` y `onProgressRefreshed`), `onLiveHomeDone` registra `iptv_home_<pid>` via `St_FileIndexSet`, y `onServerChanged` refresca `StoreIndexTask` via `Store_RefreshIndex()`.
- **Ajuste menor:** `Rate_NumId` en `components/Store.brs` paso a `Re_Get(...)` en lugar de `CreateObject("roRegex", ...)`.

---

## 2. Verificacion CI y paquete generado

### CI sin secretos (`unset NUVIO_CONFIG_FILE && npm ci --ignore-scripts && npm run ci`)
- `bsc --project bsconfig.json`: PASS (0 errores).
- `npm run bs1140`: PASS (`0` `BS1140`, `0` otros errores `bsc`).
- `bslint` (`npm run lint:style`): PASS (0 errores; 27 warnings `BSLINT1005`/`BSLINT1006` preexistentes).
- Validaciones estaticas: `locale` (11 archivos, 1339 claves), `0` colisiones XML (52 componentes, 444 usos), grafo de scripts OK, Fase 3A (`0` `<Video>` XML, `0` `uiAct`, `0` `Flush()` fuera de `Store.brs`), Fase 3B (`MainScene.xml` 16 scripts `<= 16`, `0` `storeFiles`/`storeIndexReady`, `0` `m.global.i18n` directo, particiones i18n completas), overlay `Config.brs` OK.
- Suites unitarias (`brs-node --no-sg`): **15 suites, 1001 verificaciones** PASS (`test_i18n_service.brs`: 28 verificaciones, incluyendo `St_FileKnown` ausente sin `uiFs` -> `false`).
- `components/Config.brs` en git: intacto (478 bytes vacio, sin secretos).

### Paquete local para TV (`package:local`)
Comando: `NUVIO_CONFIG_FILE=/home/sistver/.config/nuvio-roku/Config.brs npm run package:local`
- Ruta: `/home/sistver/orca/workspaces/nuvio-roku/nuvio-roku-neon-lead/dist/nuvio-roku.zip`
- Config overlay: activo (`components/Config.brs` sustituido en memoria dentro del zip, 778 bytes, sin claves en logs).
- Ver tamano y SHA-256 finales en el reporte de integracion (`<= 2.0 MiB`, 370 archivos).

---

## 3. Checklist de humo final en TV fisica (`JVC SI32RF`)
1. Arranque y telnet `:8085`: 0 errores `ReadAsciiFile` / `ParseJSON` / `roFilesystem`, `shell ready` con foco en `ProfilePicker`, memoria inicial `start ... profile=low`.
2. Idioma: probar interfaz en `es` y cambio a `en` (reiniciando canal) verificando textos traducidos en `NavRail`, `DetailsScreen`, `PlayerScreen`, `StreamsScreen`, `SettingsScreen` y tareas (`CatalogTask`/`ServerTask`).
3. Navegacion, overlays y reproduccion: Home -> Detalles -> Fuentes (compatibles arriba + badge `"No compatible"` en 4K/HEVC) -> Player (H.264 + failover HEVC sin crash) -> Back (`closePlayer` + `refreshContinueRow`).
4. Persistencia/sync/IPTV: guardar progreso, cambiar de perfil, reiniciar canal, validar cuentas/servidores/cloud y fila IPTV Home si aplica.

---

## 4. Hotfix TV post-3B: `roFileSystem` en Render Thread (`Store.brs`)
- **Evidencia en TV (`JVC SI32RF`, Roku OS 16.0.4, build `0a3042d5`):** `BRIGHTSCRIPT: ERROR: roFilesystem: creating MAIN|TASK-only component failed on RENDER thread: pkg:/components/Store.brs(1560)` al arrancar.
- **Causa raiz:** `St_UiFs()` (introducida en `50e8c781`) llamaba `CreateObject("roFileSystem")` en el Render Thread; en Roku OS 16 `roFileSystem` es estrictamente `MAIN|TASK-only` y loguea error aunque este envuelto en `try/catch`.
- **Correccion aplicada:**
  - Eliminada `St_UiFs()` de `components/Store.brs`; `St_FileKnown()` usa directamente `St_FileIndexed(name) <> ""` cuando `St_IsUi() and St_IndexReady()`, y `St_ReadFile()` solo escanea `St_FilePaths()` cuando `fs <> invalid or not St_IndexReady()`.
  - Auditados todos los `CreateObject("roFileSystem")` del repo: solo quedan en `source/main.brs` (Main Thread), `components/tasks/` (Task), scripts incluidos exclusivamente en Tasks (`Iptv.brs`, `Vod.brs`, `VodBuild.brs`) y `St_Fs()` en `Store.brs` protegido por `if St_IsTask()`.
  - Agregada regla estatica en `tests/run.js` (`checkPhase3BStatic`) para bloquear `St_UiFs` y cualquier `CreateObject("roFileSystem")` sin guarda en scripts UI, mas check en `tests/test_i18n_service.brs` (`St_Fs()` devuelve `invalid` en UI).

---

## 5. Hotfix TV post-3B #2: `ReadAsciiFile` en `Store.brs(1592)` tras reproduccion (`cachefs:/` eviction e indice stale)
- **Evidencia en TV (`JVC SI32RF`, build `5452a0bc`):** tras reproducir 2 titulos 1080p (Angry Birds BDRemux y SpongeBob x264), el log muestra 8 errores `BRIGHTSCRIPT: ERROR: ReadAsciiFile: file open for read failed: pkg:/components/Store.brs(1592)` (sin regresion en `closePlayer`/`refreshContinueRow`).
- **Causa raiz:**
  1. `Main_WriteBootIndex()`, `StoreIndexTask.brs` y `St_WriteFileRun()` indexaban `cachefs:/<name>.json` antes que `tmp:/<name>.json`. En Roku OS de baja RAM, `cachefs:/` puede ser purgado por el sistema operativo durante reproduccion 1080p bajo presion de memoria, mientras que `tmp:/` permanece vivo durante toda la sesion del canal. Al cerrar reproduccion (`St_SaveProgress`/`AccountTask`), `St_Bump()` invalida `m.stCache` y el Render Thread intenta leer las ~8 entradas indexadas en `cachefs:/`, fallando en `ReadAsciiFile(known)`.
  2. `St_IndexSeed()` sobreescribia el escaneo fresco de `StoreIndexTask` con `m.stFiles`, impidiendo podar rutas desaparecidas o actualizadas a `tmp:/`.
  3. En `St_Remove`/`St_ClearBadges` la ruta seguia indexada hasta el `ack` de `StoreWriteTask`, y en `St_Bump` una escritura UI de otra clave podia evictar prematuramente entradas pendientes en `m.stPending` dentro de la ventana de debounce de 120 ms.
- **Correccion aplicada:**
  - **Preferencia `tmp:/` en sesion + espejo desde `cachefs:/` al arranque:** `Main_WriteBootIndex()` (`source/main.brs`) y `StoreIndexTask.brs` escanean `tmp:/` antes que `cachefs:/` y reflejan archivos de Store elegibles (`<= 512 KiB`, tope total `2 MiB`, excluyendo `home_*`, `manifests_*`, `iptv_*`, `nuvio_boot_idx`) a `tmp:/` con `fs.CopyFile`, indexando `tmp:/<name>.json`. `St_WriteFileRun()` sigue escribiendo ambos (`cachefs:/` para persistencia entre reinicios y `tmp:/` para sesion) e indexa `tmp:/` con prioridad; `St_ReadPaths()` lee `tmp:/` primero.
  - **Poda limpia de indice (`St_IndexScanBegin`/`St_IndexSync`):** `Store_RefreshIndex()`/`onStoreIndexDone()` reemplaza `m.stFiles` con el escaneo real de disco fusionado solo con las mutaciones concurrentes ocurridas durante el escaneo, podando rutas obsoletas/evictadas.
  - **Consistencia de borrado y ventana de 120 ms:** `St_Remove`/`St_ClearBadges` limpian inmediatamente `St_FileIndexSet(name, "")` en UI; `St_Bump` avanza `entry.ver` de entradas UI aun pendientes (`seq > appliedNow`) del mismo campo; `Iptv_HomeCacheRead()` limpia la entrada del indice si `ReadAsciiFile` devuelve vacio.
  - **Tests:** +11 verificaciones en `tests/test_i18n_service.brs` (`St_ReadPaths`, `St_MirrorEligible`, poda y mutaciones concurrentes en `St_IndexScanBegin`/`St_IndexSync`).
