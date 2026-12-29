# Integracion Pulido TV (`deepseek-polish-tv`, pre-Fase 3B)

Fecha: 2026-12-29
Rama de integracion: `JoshRob297/nuvio-roku-integration`
Rama integrada: `JoshRob297/nuvio-roku-ds-polish-tv` (commit `ca8678be`, base `30770a88`)
Documento del worker: `docs/PERF_POLISH_TV.md`

---

## 1. Revision tecnica del diff (`ca8678be`)

### 1.1 Indice de archivos `Store` (`Store.brs`, `StoreWriteTask.brs`, `ProgressSaveTask.brs`)
- **Validado:** `St_PendingSync()` sincroniza `ack.files` tanto de `StoreWriteTask` (`m.stAckSeq`) como de `ProgressSaveTask` (`m.stProgAckId`) via `St_ApplyFileIndex` / `St_IndexMerge` antes de leer o evictar `m.stPending`, e invalida `m.stCache` para claves actualizadas.
- **Validado:** `St_WriteFileRun()` escribe en ambas rutas (`cachefs:/` y `tmp:/`) sin borrar la secundaria, eliminando la ventana de carrera que producia `ReadAsciiFile: file open for read failed: Store.brs(1512)` al cerrar el reproductor. `St_DeleteFileRun()` sigue borrando ambas rutas correctamente. `ProgressSaveTask.xml` ya declara `<field id="ack" type="assocarray" alwaysNotify="true" />`.

### 1.2 Cierre diferido de reproductor (`Playback.brs`)
- **Validado:** `closePlayer_Run()` oculta el reproductor (`node.visible = false`), pausa el `<Video>`, ejecuta de forma sincrona el guardado de progreso (`saveProgress()`), scrobble y parada de tareas (`StopStreamTask`, `StopSubtitleTask`, `Pipe_Stop`), restaura foco/UI y difiere solo `Player_Unload()` 50 ms mediante un unico `Timer` reutilizable (`m.playerCleanupTimer`).
- **Validado (reapertura rapida):** `Player_Ensure()` detecta `m.playerCleanupPending = true`, cancela el timer (`Player_CancelPendingUnload()`) y ejecuta `Player_Unload()` antes de crear un `PlayerScreen` nuevo, evitando reutilizar un nodo a medio cerrar o dejar observadores huerfanos.
- **Hallazgo de lead corregido en integracion:** al omitir `m.player.active = false` durante los 50 ms previos a `Player_Unload()`, un tick de `Ex_OnSecond_Run()` (o un evento tardio de `PlayerScreen`) podia emitir `m.player.event` (`nextAuto`/`error`/`finished`) y entrar a `onPlayerEventShell()`. Ademas, si se disparaba `onMemWarning()` durante esos 50 ms, convenia liberar `m.player` de inmediato sin esperar el timer.

### 1.3 Cache incremental de Continue Watching (`Content.brs`, `Pages.brs`, `MainScene.brs`)
- **Validado:** `Cw_SigFrom` / `Cw_Signature` cubren preferencias visuales, dia, lista ordenada, progreso, `nextUp`, `released`, `season/ep` y estado `watched`; `refreshContinueRow_Run()` hace fast-path sin tocar la `RowList` cuando no hay cambios y usa `root.replaceChild(...)` sin `applyRowSizes()` cuando coinciden cantidad de filas CW y `cwStyle`.
- **Hallazgo de lead corregido en integracion:**
  1. `Cw_Signature` no incluia el ID de perfil activo (`St_ActiveProfile().id`), y `Profile_Enter()` no reseteaba `m.cwSig` / `m.cwRowCount` al cambiar de perfil.
  2. `refreshContinueRow_Run()` hacia `if sig = Str_Of(m.cwSig) then return` sin validar `oldCount = ToInt(m.cwRowCount, -1)`, y `Home_Show()` no actualizaba `m.cwRowCount` con las filas CW reales presentes en `m.homeRows.content`.
  3. `Content_ContinueRows(list, prefs)` todavia releia `St_Pref("cwStyle")` / `St_Pref("cwThumbs")` en lugar de usar el parametro `prefs`.

---

## 2. Fixes de integracion aplicados por el lead

| Archivo | Ajuste |
| --- | --- |
| `components/MainScene.brs` | 1) `onPlayerEventShell()` ignora eventos cuando `m.playerCleanupPending = true` o `not Player_IsOpen()`. 2) `onMemWarning()` ejecuta `Player_Unload()` inmediato si hay cierre diferido pendiente (`not Player_IsOpen()`). 3) `Profile_Enter()` resetea `m.cwSig = ""` y `m.cwRowCount = -1` al cambiar de perfil. 4) `Home_Show()` registra `m.cwRowCount` real segun `m.homeRows.content`. |
| `components/Content.brs` | `Cw_SigFrom(..., pid = "")` incluye `pid`; `Cw_Signature` pasa `Str_Of(St_ActiveProfile().id)`; `Content_ContinueRows` usa `prefs.cwStyle` y `prefs.cwThumbs` directamente. |
| `components/Pages.brs` | `refreshContinueRow_Run()` solo toma fast-path cuando `sig = Str_Of(m.cwSig) and oldCount = ToInt(m.cwRowCount, -1)`. |
| `tests/test_continue_cache.brs` | +1 verificacion (`firma cambia perfil` entre `"p1"` y `"p2"`). |

---

## 3. Verificacion CI y artefacto generado

### CI sin secretos (`unset NUVIO_CONFIG_FILE && npm ci --ignore-scripts && npm run ci`)
- `bsc --project bsconfig.json`: PASS (0 errores).
- `npm run bs1140`: PASS (`0` `BS1140`, `0` otros errores `bsc`).
- `bslint` (`npm run lint:style`): PASS (0 errores; 27 warnings `BSLINT1005`/`BSLINT1006` preexistentes).
- Validaciones estaticas: `locale` (11 archivos, 1339 claves), `0` colisiones XML (52 componentes, 444 usos), grafo de scripts OK, `0` `<Video>` XML, `0` `uiAct`, `0` `Flush()` fuera de `Store.brs`, overlay `Config.brs` OK.
- Suites unitarias (`brs-node --no-sg`): **14 suites, 973 verificaciones** PASS (`test_continue_cache.brs`: 19, `test_store.brs`: 81).
- `components/Config.brs` en git: intacto (478 bytes vacio, sin secretos).

### Paquete local para TV (`package:local`)
Comando: `NUVIO_CONFIG_FILE=/home/sistver/.config/nuvio-roku/Config.brs npm run package:local`
- Ruta: `/home/sistver/orca/workspaces/nuvio-roku/nuvio-roku-neon-lead/dist/nuvio-roku.zip`
- Config overlay: activo (`components/Config.brs` sustituido en memoria dentro del zip, 778 bytes, sin claves en logs).
- Ver tamano y SHA-256 finales en el reporte de commit / `worker_done` (validado <= 2.0 MiB, 380 archivos).

---

## 4. Siguiente paso
1. APi reinstala el zip en la JVC SI32RF y mide en telnet `:8085`:
   - 0 errores `Store.brs(1512)` al cerrar reproduccion.
   - Tiempos de `closePlayer` y `refreshContinueRow` en 3-5 ciclos (incluyendo cierre rapido + reapertura de otro titulo y cambio de perfil).
   - Persistencia de progreso y actualizacion de Continue Watching al avanzar/completar >95%.
2. Con mediciones confirmadas en TV, lanzar **Fase 3B** (`deepseek-i18n-fanin`: `I18nService`/sin deep-copy y reduccion de fan-in de `MainScene`).
