# Fase 2B: Store asincrono, red unificada y SWR

- **Rama:** `JoshRob297/nuvio-roku-ds-store-net` (parte de `JoshRob297/nuvio-roku-integration`, HEAD `c03e3a10`).
- **Alcance:** persistencia sin `Flush()` en Render Thread, cola con coalesce, HTTP seguro/unificado, SWR de manifests/catalogos, `StreamTask` no bloqueante, `subsWait <= 0.6 s` y telemetria TTFF.
- **Fronteras respetadas:** solo `components/Store.brs`, `components/Http.brs`, `components/Playback.brs`, `components/tasks/CatalogTask.brs`, `components/tasks/StreamTask.brs`, nuevos `components/tasks/StoreWriteTask.{xml,brs}`, `tests/test_http_swr.brs`, una linea en `tests/run.js` y este documento. No se tocaron `MainScene.*`, `Util*.brs`, `views/**`, `I18n.brs`, `PosterCacheTask.brs`, `ProgressSaveTask.xml` ni archivos de Fase 2C.

## 1. Store asincrono y `StoreWriteTask`

### Que se movio y como
- **Nueva Task persistente:** `components/tasks/StoreWriteTask.xml` (scripts `Config`, `I18n`, `UtilPure`, `Store` + la tarea) y `components/tasks/StoreWriteTask.brs`. El bucle (`writeLoop`) observa `request`/`stop`, aplica debounce/coalesce de 120 ms y ejecuta `StoreWrite_Run` en el hilo de Task.
- **Cola con coalesce en UI (`components/Store.brs:58-134`):** las escrituras se agrupan por clave (`f:<archivo>` o `r:<clave>`); si un mismo archivo se actualiza varias veces antes de enviarse solo queda el ultimo valor. `St_QueueOp` asigna secuencia por operacion y `St_OpsPrune` limpia las confirmadas por `ack.applied`.
- **Overlay en memoria (`components/Store.brs:39-56`, `components/Store.brs:1390-1396`):** `St_PendingSet`/`St_HasPending` permiten que `St_ReadFile` y `St_Get` devuelvan de inmediato el valor recien escrito aunque el disco/registro se persista 120 ms despues. `St_Get` consulta el overlay antes de memo/registro (`components/Store.brs:175-182`).
- **Clasificacion de escrituras (`components/Store.brs:27-37`, `components/Store.brs:1425-1458`):**
  - **Calientes -> 100% asincronas:** `progress_`, `library_`, `libops_`, `touched_`, `syncdirty_`, `progdel_`, `watchops_`, `trackops_`, `watched_`, `subdelay_`, `links_`, `tprogress_`, `tdrop_`, `tops_`, `tlib_`, `searches_`, `collectionsraw_`, `collections_`, `badgefrom_`, `names_`, `rates_`, `cloudSpots`, `fmtHosts`.
  - **Criticas -> archivo canonico sincrono pequeno + registro asincrono:** claves de control como `settings`, `profiles`, `addons*`, `prefs_*`, `integ*`, `clientId` escriben su JSON pequeno en `cachefs:/` en el acto (sin `Flush`) para que otras `Task` (por ejemplo `CatalogTask` al cambiar de perfil) lean el dato actualizado; el espejo de `roRegistrySection` y su `Flush()` van a `StoreWriteTask`.
- **`St_Set` / `St_Remove` (`components/Store.brs:217-266`):** en UI encolan operaciones `file`/`reg`/`regdel`/`delete` y nunca llaman `Flush()`; dentro de una Task o sin `m.global` (tests) conservan el camino sincrono. Las migraciones legacy `St_Get` de claves grandes (`components/Store.brs:186-199`) tambien encolan `regdel` en UI.
- **`Flush()` unico:** `StoreWrite_Run` ejecuta `roRegistrySection.Flush()` solo si `St_IsTask()` (`components/Store.brs:162-164`). El fallback sin nodo (si `CreateObject("roSGNode", "StoreWriteTask")` fallara) escribe archivos y omite el flush de UI; no se espera en Roku real.
- **`ProgressSaveTask`:** se conserva intacta la tarea de Fase 1 (debounce 120 ms, `cancelSeq`, guard stale de `St_SaveProgress`). Sus escrituras corren dentro de una Task, por lo que `St_IsTask()` mantiene el guardado sincrono en ese hilo. Los eventos criticos de `Playback` siguen pasando por `ProgressSaveTask`/`St_SaveProgress`.
- **Compatibilidad:** se mantienen firmas `St_*`, almacenamiento `roRegistrySection "nuviotv"`, archivos `cachefs:/`/`tmp:/` y el manejo de `m.global.storeFiles`/`storeIndexReady` con `hasField` (`components/Store.brs:1352-1375`), de modo que `Store.brs` funciona si 2C elimina o conserva esos campos.

### Riesgos / tradeoffs de Store
- Las claves criticas hacen una escritura pequena sincrona de archivo en UI para coherencia entre VMs; no hacen `Flush()` ni escriben payloads grandes. El resto del trafico caliente es asincrono.
- El overlay de pendientes conserva el ultimo valor por clave durante la sesion (acotado al conjunto de claves usadas); no se limpia por completo para evitar lecturas obsoletas tras el `ack`.
- El debounce de 120 ms de `StoreWriteTask` puede agrupar varias escrituras calientes; si la app termina abruptamente en ese margen, el archivo caliente podria quedar 120 ms atrasado (el progreso critico sigue por `ProgressSaveTask` que escribe en Task).

## 2. HTTP unificado, cancelacion y JSON seguro

- **`Http_SafeJsonParse` (`components/Http.brs:21-28`):** `ParseJson` dentro de `try/catch`; devuelve `invalid` para vacio, texto plano o JSON malformado. Usado en `Http_FetchHook`, `Http_Request`, `CatalogTask` y `Folder_TraktRaw`.
- **`Http_FetchHook` (`components/Http.brs:62-172`):**
  - conserva el contrato `{ data, diag, codes }` y agrega `cancelled`.
  - nuevo parametro opcional `cancelCheck` (compatible con las llamadas existentes): si devuelve `true`, cancela transfers activos con `AsyncCancel()` y retorna resultados parciales.
  - `hook(index, data, diag)` queda protegido con `try/catch`; los timeouts por URL siguen cancelando el transfer y notificando al hook.
- **`Http_Request` (`components/Http.brs:213-230`):** usa `Http_SafeJsonParse` en lugar de `ParseJson` directo.
- **Helpers SWR (`components/Http.brs:30-47`):** `Http_SwrEncode(sig, data, at)`, `Http_SwrDecode(text, sig)` (valida JSON y firma) y `Http_SwrFresh(cache, now, ttlSeconds)` (edad con clamp para reloj retrocedido). Reutilizados por `CatalogTask`.

## 3. `StreamTask`: fuentes rapidas primero, addons acotados y Debrid por lote

- **Reescritura sobre `Http_FetchHook` (`components/tasks/StreamTask.brs:5-95`):** elimina el bucle duplicado de `roUrlTransfer`; las URLs de addons se piden con `Http_FetchHook(urls, 10000, 0, 6, Stream_HttpHook)` (timeout 10 s por addon en vez de 25 s).
- **Emision temprana:** `Srv_Streams` (LAN/servidores) y `Vod_Streams` se resuelven y emiten como `m.top.batch` antes de lanzar addons (`components/tasks/StreamTask.brs:54-81`), con `pending` = numero de addons en vuelo.
- **Resultados incrementales:** `Stream_HttpHook` (`components/tasks/StreamTask.brs:97-134`) procesa cada respuesta apenas llega, construye el bucket del addon, deduplica por URL y emite `m.top.batch` con `pending` restante. Se mantiene el contrato final `streams`, `skipped`, `batch` y el formato de `Stream_Build`.
- **Debrid sin esperar al mas lento:** `Stream_ProcessTorrents` (`components/tasks/StreamTask.brs:136-170`) ejecuta `Deb_CheckCached` por lote de hashes del addon que acaba de responder, agrega los streams debrid a su bucket/batch y conserva el objeto `st.debrid`, chips y metadata esperados por `Playback`. Los hashes no cacheados cuentan en `skipped`.
- **Cancelacion:** en `Playback.brs` se agregan `StopStreamTask`/`StopSubtitleTask` (`components/Playback.brs:761-784`) que hacen `unobserveField` y `control = "STOP"`; se invocan al iniciar un nuevo `fetchStreams` (`components/Playback.brs:786-789`), al cerrar la lista de fuentes (`components/Playback.brs:1089`) y al cerrar el player (`components/Playback.brs:2253-2254`), evitando tareas huerfanas al cambiar consulta/atras.

## 4. `CatalogTask`: SWR de manifests y catalogos

- **Cache de manifests (`components/tasks/CatalogTask.brs:283-297`):** nuevo archivo `cachefs:/manifests_<pid>.json` con `{ sig: addons.Join("|"), at, data }` via `Http_SwrEncode/Decode/Fresh`; TTL 6 h (21600 s).
- **Uso inmediato de cache (`components/tasks/CatalogTask.brs:16-64`):** si hay `home_<pid>.json` o `manifests_<pid>.json` valido, sus manifests se usan como base para construir catalogos y lanzar fetches sin esperar los 15 s de manifests lentos. Si faltan manifests, `Home_FetchManifests` los pide con timeout de **6 s** (`components/tasks/CatalogTask.brs:193-225`).
- **Home fresco (<15 min) (`components/tasks/CatalogTask.brs:38-43`, `166-177`):** si `Http_SwrFresh(cache, now, 900)` es verdadero, `Home_ServeCache` arma el contenido final con rows cacheadas y evita red de manifests/catalogos. La firma de home ahora incluye `rowSize`, `customPoster`, `order` y `hidden` (`components/tasks/CatalogTask.brs:410-414`) para que cambios de ajustes/orden invaliden la cache.
- **Catalogos:** timeout reducido de 30 s a **10 s** por URL (`components/tasks/CatalogTask.brs:95`), con `Perf_Slots(10)` y el hook progresivo existente (`Home_OnResult`/`Home_Early`/`Home_Stall`) para mostrar filas listas sin esperar a addons caidos.
- **Refresco en segundo plano y escritura condicional:** con cache de manifests usada y stale, tras servir catalogos se refresca manifests con timeout de 6 s (`components/tasks/CatalogTask.brs:128-151`); `manifests_<pid>.json` y `home_<pid>.json` solo se reescriben si el contenido cambio (`components/tasks/CatalogTask.brs:152-165`, `296-308`). El `at` de home pasó a guardarse en `Home_WriteCacheIfChanged`.
- **Tradeoff:** en una sola Task el refresco de manifests ocurre despues de pedir catalogos con la cache; las filas cacheadas ya se mostraron via `early` y el refresco queda acotado a 6 s. Si los manifests cambiaron mucho y cambian las claves de catalogos, el `content` final puede combinar rows viejas para claves ausentes hasta la siguiente carga; la siguiente apertura ya usa la cache actualizada.

## 5. Playback: `subsWait`, TTFF y ciclo de vida

- **`subsWait` runtime:** `Play_SubsWaitSeconds()` devuelve `0.6` (`components/Playback.brs:1-3`); `Play_Begin()` ajusta `m.subsWait.duration = Play_SubsWaitSeconds()` antes de arrancarlo (`components/Playback.brs:1270-1280`). No se toco `MainScene.xml` (sigue con `duration="4"` como default que se sobreescribe en runtime).
- **Subtitulos tardios:** si `SubtitleTask` no responde en 0.6 s, el video arranca; cuando llega la respuesta `onSubsLoaded` actualiza `m.ctx.subs` y `m.player.extraSubs` si el player esta visible (comportamiento existente), por lo que los subtitulos externos se adjuntan despues. Depende del refresco en vivo de `PlayerScreen` sobre `extraSubs`; validar en TV.
- **Telemetria TTFF en memoria (`components/Playback.brs:5-36`):**
  - `Metrics_Reset` crea `m.ctx.metrics` con `t0..t4` (`roTimespan` perezoso en `m.metricClock`), URL, ruta, intentos y flag `switched`.
  - `t0`: inicio de fuente en `playStream` (`components/Playback.brs:1157`).
  - `t1`: fin de probe/resolucion Debrid (`components/Playback.brs:1243-1253`); en fuentes directas se marca al entrar a `Play_Begin` (`components/Playback.brs:1273`).
  - `t2`: `video.control = "play"` en `launchAttempt` (`components/Playback.brs:1517-1531`), con ruta `native` / `hlsp` / `tspipe`.
  - `t3`: `state = "buffering"`; `t4`: `state = "playing"` (`components/Playback.brs:1974-1983`).
  - Al primer `playing` se registra via `Dbg_Log` (buffer RAM/consola, sin I/O en UI): `ttff total=... probe=... init=... route=... attempts=... host` o `ttff-switch ...` cuando `playStream` cambia de fuente con el player visible.
- **Cierre limpio:** `closeStreams` y `closePlayer_Run` detienen y desobservan `StreamTask`/`SubtitleTask` (`components/Playback.brs:761-784`, `1089`, `2253-2254`). `ProgressSaveTask` de Fase 1 se mantiene.

## 6. Tests y verificacion local

- Nueva suite `tests/test_http_swr.brs` registrada con una linea en `tests/run.js` (65 verificaciones): JSON seguro valido/invalido, SWR encode/decode/firma/TTL, `Http_TrimMetas`, clasificacion `St_HotFile`, `St_IsUi`, cola con coalesce/prune, overlay de pendientes, `Play_SubsWaitSeconds() <= 0.6` y `Play_TtffMs`.
- `npm ci --ignore-scripts && npm run ci`: lint `bsc` 0 errores, `BS1140 = 0`, colisiones XML 0, empaquetado ~1.75 MiB < 4 MiB con `web/`, 8 suites `brs-node --no-sg` (814 verificaciones) en verde.

## 7. Pendientes y riesgos para TV real / integracion

1. **Fuera de frontera 2B:** `components/UtilPure.brs` todavia contiene `Screen_Save` (`:829-833`), `Perf_SetMode` (`:854-859`) y `Perf_Learn` (`:861-866`) con `roRegistrySection.Flush()` directo. No se tocaron por la prohibicion explicita sobre `Util*.brs`; migrarlos a una cola async (`StoreWriteTask` o helper) requiere acuerdo con el owner de esa frontera/2C.
2. **Coherencia entre Tasks:** las escrituras calientes tardan ~120 ms en estar en disco para otras Tasks. Si una Task se lanza inmediatamente tras un cambio caliente (por ejemplo `CatalogTask` leyendo `progress_`), podria leer el valor previo en esa ventana; los cambios criticos de control si son sincronos en archivo.
3. **Pruebas en Roku TV:** validar en hardware real (a) que `StoreWriteTask` arranca y recibe `request` en el primer uso, (b) que no hay perdida de ajustes/progreso al salir de la app, (c) que `m.subsWait.duration = 0.6` acorta TTFF y los subtitulos tardios aparecen via `extraSubs`, (d) que `ttff*` aparece en el buffer/consola, (e) que `StreamTask` emite LAN/VOD antes de addons lentos y cancela al pulsar Atras, (f) que `CatalogTask` reutiliza `manifests_<pid>.json`/`home_<pid>.json` sin bloquear el arranque.
4. **Sin TV no verificable:** `roSGNode` real, `roRegistrySection.Flush` en Task, eventos `batch` incrementales y comportamiento de `roUrlTransfer` cancelado en Roku OS solo se ejercitan en hardware; `brs-node --no-sg` cubre la logica pura y mocks.
