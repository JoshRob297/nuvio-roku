# Pulido de Rendimiento TV (pre-Fase 3B)

- **Rama:** `JoshRob297/nuvio-roku-ds-polish-tv`
- **Base:** `30770a88` (`JoshRob297/nuvio-roku-integration`, build validado en TV fisica)
- **Dispositivo de referencia:** JVC SI32RF 32" 720p, Roku OS `16.0.4`, perfil `low`
- **Fecha:** 29 de diciembre de 2026
- **Alcance:** `Store.brs`, `Playback.brs`, `Pages.brs`, `Content.brs`, `MainScene.brs`, `tasks/ProgressSaveTask.brs`, `tasks/StoreWriteTask.brs`, tests y este documento. Sin cambios en `MainScene.xml`, `I18n.brs`, `Config.brs` ni upstream.

---

## 1. Evidencia real analizada

Log de referencia: `pve:/tmp/roku-session2.log` (sesion tras `30770a88`).

| Sintoma observado | Evidencia en log |
| --- | --- |
| Error de lectura al cerrar reproduccion | `BRIGHTSCRIPT: ERROR: ReadAsciiFile: file open for read failed: pkg:/components/Store.brs(1512)` justo antes de `slow closePlayer 772ms` |
| Cierre de reproductor lento | `slow closePlayer 508ms`, `668ms`, `692ms`, `744ms`, `772ms` |
| Refresco de Continue Watching lento | `slow refreshContinueRow 965ms`, `1189ms`, `1710ms`, `1723ms`, `1818ms`, `1854ms`, `1882ms` |
| Ruido `ReadAsciiFile` / `ParseJSON` previo | Ya eliminado por `23ecfc18` y `30770a88`; la sesion nueva solo mostro el error `Store.brs(1512)` |

---

## 2. Causa raiz y cambios

### 2.1 `Store.brs:1512` (`ReadAsciiFile` fallido al cerrar)

**Causa raiz:**
- El indice de archivos (`m.global.storeFiles`) lo mantenian `StoreIndexTask`, `StoreWriteTask` y `ProgressSaveTask`. Las tareas escriben el archivo en `cachefs:/` o `tmp:/`, pero el indice actualizado dentro de la Task no siempre se reflejaba en el Render Thread antes de la siguiente lectura.
- `St_WriteFileRun` ademas escribia la ruta primaria y **borraba** la copia secundaria (`tmp:/`), dejando entradas obsoletas en el indice si la Task no propagaba el cambio. Al cerrar el reproductor, `saveProgress_Run()` leia `progress_<pid>` en el hilo UI con una ruta ya borrada -> `ReadAsciiFile` fallaba y `St_ReadFile` devolvia `invalid` (riesgo de perder la lista previa de progreso al reescribirla).

**Cambios (`components/Store.brs`):**
- `St_PendingSync()` (`:36`) aplica los `files` de `ack` de `StoreWriteTask` y de `ProgressSaveTask` (`m.progressSaver.ack`) antes de leer cualquier archivo, con Id de ack monotonicamente creciente (`m.stAckSeq`, `m.stProgAckId`).
- `St_IndexMerge()` (`:1459`) y `St_ApplyFileIndex()` (`:1481`) fusionan cambios de indice de forma pura/idempotente e invalidan entradas de `m.stCache` afectadas.
- `St_FileIndexSet()` (`:1503`) registra los cambios en `m.stIdxDirty` cuando corre en Task; `St_IdxTake()` (`:1496`) los entrega en el `ack`.
- `St_WriteFileRun()` (`:1611`) escribe ambas rutas (`cachefs:/` y `tmp:/`) en lugar de borrar la secundaria, de modo que cualquier ruta indexada durante una carrera sigue siendo valida y con el contenido actualizado.
- `components/tasks/StoreWriteTask.brs:38` y `components/tasks/ProgressSaveTask.brs:38` incluyen `files: St_IdxTake()` en su `ack`; `ProgressSaveTask.brs:53` limpia el mapa de cambios por request.

**Riesgo/tradeoff:** doble escritura de JSON pequenos en `cachefs:/` y `tmp:/`; el costo ocurre en Tasks de escritura (no en el Render Thread) y aporta recuperacion ante indices obsoletos. Se conserva el formato de archivos y claves (`ADR-05`).

### 2.2 `closePlayer` (508-772ms)

**Causa raiz:**
- `closePlayer_Run()` ocultaba y **desmontaba de inmediato** el `PlayerScreen` (`Player_Unload()` -> `video.control="stop"`, `content=invalid`, `Router_Detach` -> `onUnmount` -> `removeChild` del arbol que incluye el nodo `<Video>`), todo en el mismo turno del Render Thread.
- El mismo cierre se repetia hasta 3 veces (`active=false` -> `onActive` detiene el video; `Player_Unload` vuelve a detenerlo; `onUnmount` otra vez), y la UI de retorno (`renderDetailButtons`/`renderMenu`/`focusCurrent`) esperaba a que terminara ese desmontaje.

**Cambios (`components/Playback.brs`):**
- `closePlayer_Run()` (`:2385`) ahora en orden: (1) oculta el player (`node.visible = false`, limpia `loadStatus`) y pausa el video si estaba activo (`control = "pause"`), (2) conserva sincronicamente `saveProgress()`/scrobble/limpieza de tareas y `Pipe_Stop()`, (3) restaura foco/lista/detalles para que la UI responda de inmediato, (4) programa la limpieza pesada con `Player_ScheduleUnload()` (`:2443`).
- `Player_ScheduleUnload()` (`:56`) usa un `Timer` unico de 50 ms (`m.playerCleanupTimer`, creado bajo demanda en `m.top`) y `onPlayerCleanupTimer()` (`:75`) ejecuta el `Player_Unload()` diferido fuera del camino de cierre percibido.
- `Player_Unload()` (`:81`) sigue siendo la unica via destructiva (unobserve, `stop`, `content = invalid`, `Router_Detach`) y ahora cancela cualquier timer pendiente (`Player_CancelPendingUnload()`, `:46`) para evitar limpiezas huerfanas o dobles.
- `Player_Ensure()` (`:10`) si detecta una limpieza diferida pendiente la cancela y ejecuta `Player_Unload()` antes de crear un `PlayerScreen` nuevo: una reapertura inmediata de otro titulo nunca reutiliza un nodo a medio cerrar.
- Se mantienen intactos los guards `m.unmounted`/`m.video` de `PlayerScreen.brs` y la ruta de failover HEVC (`Play_IsUnsupportedFormat`/`Play_Fail`); no se debilito ninguna referencia de cierre.

**Riesgo/tradeoff:** durante ~50 ms el nodo `PlayerScreen` queda montado pero invisible y con el video en pausa; luego se destruye igual que antes. Si el usuario pulsara una tecla durante esa ventana, la limpieza pesada corre en el timer (una sola vez) y no hay tareas huerfanas porque `StopStreamTask`/`StopSubtitleTask`/`Pipe_Stop` siguen siendo sincronicos. El progreso critico se guarda antes de salir de `closePlayer_Run`.

### 2.3 `refreshContinueRow` (965-1882ms)

**Causa raiz:**
- `refreshContinueRow_Run()` reconstruia desde cero todas las filas de Continue Watching (consulta de progreso/preferencias + creacion de nodos `ContentNode`) y llamaba siempre a `applyRowSizes(m.homeRows)`, que reasigna `rowItemSize`/`rowHeights`/`showRowLabel` a la `RowList` completa aunque la estructura no hubiera cambiado.
- Se disparaba repetidamente sin detectar estado identico: p. ej. `onProgressRefreshed` tras `AccountTask` y luego `closeDetails(true)`/`showPage("home")` repetian el mismo refresco con los mismos datos.
- Al cerrar reproduccion, `saveProgress_Run()` y `St_MarkDirty("progress")` incrementaban versiones de Store que invalidaban memos/lecturas en disco de prefs/integraciones/perfil, sumando trabajo a cada refresco.

**Cambios (`components/Content.brs`, `components/Pages.brs`, `components/MainScene.brs`):**
- `Cw_SigFrom()` (`components/Content.brs:87`) y `Cw_Signature()` (`:119`) calculan una firma determinista del estado visual de Continue Watching (preferencias `cwStyle/cwThumbs/cwBlur/cwUnaired/cwSort/customPoster/posterScreens`, dia actual, y por titulo `metaId/videoId/kind/title/poster/thumb/background/episode/position/duration/altIds/nextUp/released/season/ep/watched`).
- `Content_ContinueRows()` (`:132`) acepta `list`/`prefs` ya cargados para evitar releer Store en el mismo refresco; las filas `CW` nacen con `labels: false` (`:187`).
- `refreshContinueRow_Run()` (`components/Pages.brs:458`) hace **fast-path**: si la firma coincide con `m.cwSig`, no toca la `RowList`. Si cambio y el numero de filas CW y el estilo (`cwStyle`) son iguales, reemplaza solo las filas CW con `root.replaceChild(...)` y **omite `applyRowSizes()`**; solo reconstruye/inserta y recalcula tamanos cuando cambia la cantidad de filas o el estilo.
- `Home_Show()` (`components/MainScene.brs:1266`) registra `m.cwSig`/`m.cwBuiltStyle` al terminar de montar el Home, para que el primer `showPage("home")` o `onProgressRefreshed` sin cambios sea un no-op.

**Riesgo/tradeoff:** si en el futuro se agrega un campo nuevo usado por `Cw_Row`/`Content_Item` y no se incluye en `Cw_SigFrom`, un cambio de ese campo no refrescaria la fila hasta el siguiente refresco total. La firma cubre todos los campos actuales consumidos por la fila. Si el precio de `applyRowSizes` en TV real no era el dominante, la firma igual elimina refrescos duplicados y el trabajo de reconstruccion de nodos.

### 2.4 Ruido de logs

- No quedan llamadas directas a `ParseJson` en Home/player/Store: `Http_SafeJsonParse` y `St_SafeJson` ya envuelven los parsers (`30770a88`).
- El unico `ReadAsciiFile` de `Store.brs:1512` reportado en la sesion real queda cubierto por el indice sincronizado via `ack` y la escritura en ambas rutas; los flujos de `Vod.brs`, `IptvPrefs.brs`, `CatalogTask.brs`, `PosterCacheTask.brs` y `ServerTask.brs` ya tenian guardas de `30770a88`.

---

## 3. Pruebas y verificacion local

Comando ejecutado: `npm ci --ignore-scripts && npm run ci`

| Gate | Resultado |
| --- | --- |
| `bsc --project bsconfig.json` | PASS (0 errores, 0 `BS1140`) |
| `npm run bs1140` | PASS |
| `bslint` | PASS (0 errores; warnings `BSLINT1005/1006` preexistentes) |
| `locale/*.json` | PASS (11 archivos, 1339 claves) |
| Colisiones XML / grafo scripts / gate Fase 3A | PASS (0 colisiones, 0 `<Video>` XML, 0 `uiAct`, 0 `Flush()` fuera de `Store.brs`) |
| Suites `brs-node --no-sg` | PASS (**14 suites, 972 verificaciones**) |
| `tools/package.mjs` | PASS (zip CI sin Config; overlay local validado) |

Suites anadidas/ajustadas:
- `tests/test_continue_cache.brs` (18 verificaciones): firma estable/cambiante de Continue Watching, `continueWatching=false`, lista invalida/vacia, watched, orden, estilo, thumbs, poster custom y dia. Registrada en `tests/run.js`.
- `tests/test_store.brs` (+10 verificaciones, total 81): `St_IndexMerge` (alta, actualizacion de ruta, borrado, sin cambios, no muta origen) y `St_IdxTake`.

### Paquete para TV (`package:local`)

Comando: `NUVIO_CONFIG_FILE=/home/sistver/.config/nuvio-roku/Config.brs npm run package:local`
- Overlay `Config.brs`: activo, `components/Config.brs` sustituido en memoria (archivo de 778 bytes; sin imprimir claves; `components/Config.brs` del repo sin cambios).
- Archivo: `dist/nuvio-roku.zip`
- Tamano: **1,325,257 bytes (1.26 MiB)**, 380 archivos (`<= 4 MiB`).
- SHA-256: `495649586604dfcd4637f0d0bd13d988793e640f590d82986a4f5245c460ba39`

---

## 4. Metricas esperadas y pendientes de medir en TV

**Esperado (estimado, no medido aun en hardware):**
- `Store.brs(1512)`: 0 lineas `ReadAsciiFile: file open for read failed` en cierre de reproduccion y navegacion normal.
- `closePlayer`: de 508-772 ms a `< 250-300 ms` en el tiempo medido por `Perf_Log("closePlayer")`; la limpieza pesada ocurre ~50 ms despues en el timer y no bloquea la transicion visual.
- `refreshContinueRow`: sin cambios de estado debe ser un no-op (sin log `slow refreshContinueRow`); con cambio de progreso/estado solo reconstruye filas CW y no re-aplica tamanos a toda la `RowList`.
- Sin regresiones de progreso: al salir y reabrir un titulo aparece el mismo tiempo guardado; al completar/avanzar un episodio la fila Continue Watching se actualiza.

**Pendiente de medir en la Roku TV fisica (JVC SI32RF):**
1. Instalar `dist/nuvio-roku.zip` y capturar telnet `:8085` durante 3-5 ciclos: Home -> Detalles -> Player -> Back -> Home, incluyendo un cierre rapido y reapertura de otro titulo.
2. Confirmar 0 errores `BRIGHTSCRIPT` de `Store.brs`, 0 `ParseJSON` y ausencia de `slow closePlayer`/`slow refreshContinueRow` (o valores esperados bajo umbral) y verificar que no hay `stall` perceptible en la UI tras el cierre.
3. Confirmar que el progreso se conserva (posicion y lista de Continue Watching) tras cierre, reinicio de app y cambio de titulo; probar marcar visto / completar >95% y verificar que la fila cambia o desaparece correctamente.
4. Verificar memoria (`memory warning`/`memory released`) y 0 crashes tras 5-10 ciclos de abrir/cerrar reproductor (incluyendo el failover HEVC de fuente incompatible).
5. Si `closePlayer` sigue >300 ms o el timer de limpieza se siente en el siguiente keypress, medir con marcas finas (`hide`, `save`, `focus`, `unload diferido`) y evaluar reutilizar `PlayerScreen` en caliente en lugar de destruirlo, o mover el guardado de progreso a cola async con flush garantizado.

**Nota de limites local:** `brs-node --no-sg` no ejecuta el bucle grafico `roSGScreen`, `<Video>`, ni `roFileSystem` real; estas pruebas validan sintaxis, contratos, firma de Continue y merge de indice. La confirmacion final de tiempos y estabilidad requiere la TV fisica.
