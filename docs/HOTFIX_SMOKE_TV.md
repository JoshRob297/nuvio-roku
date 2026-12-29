# Hotfix Smoke Test TV Real (`JVC SI32RF`, Roku OS `16.0.4`)

Fecha: 2026-12-29
Rama: `JoshRob297/nuvio-roku-integration`
Build fallido analizado: `9de870e2` (`dist/nuvio-roku.zip`, sha256 `e78401baec4563b991a611791d2956751a3020e467453ff3f3a4571000436d51`)

---

## 1. Evidencia observada en la TV real

Dispositivo: JVC SI32RF (modelo `D000X`, 32", 720p `ui=hd`, Roku OS `16.0.4`, `gfx=opengl`, perfil detectado `low`).

1. **Captura `/tmp/opencode/roku_screen_fail.jpg` (1280x720):**
   - Fondo `#0C0C0F`, `NavRail` visible a la izquierda (avatar `P` morado de `Principal`, iconos `Inicio` activo, `Buscar`, `Biblioteca`, `Ajustes`).
   - Badge amarillo `IMDb` de `Hero` flotando solo en `[160, 330]` (indicando `m.hero.visible = true` sin `Hero.render()` ejecutado).
   - Ausencia total de `ProfilePicker` (ni su `<Rectangle>` negro opaco 1920x1080 ni el titulo `"¿Quién está viendo?"`), ausencia de `skeleton`, `emptyState` y filas de `Home`.
   - El control remoto no navega nada; al salir con `Back`/`Home` termina con `EXIT_USER_NAV`.
2. **Log telnet `:8085` (`/tmp/opencode/roku-session.log`):**
   - `AppLaunchComplete ---------> Pending Render Pass` se dispara **antes** de `Log_Start()` tanto en arranque frio (`05:44:18`) como caliente (`05:47:06`), seguido de `2` errores de `Store.brs(1499)` (correspondientes a `Update_Start()` leyendo `reg_updateSeen`) y luego `start 0.2.2 beta ... profile=low ... mem=145636KB limit= used=14%` (caliente: `used=3%`).
   - `AppLaunchComplete` completa en `1893 ms` frio / `562 ms` caliente.
   - Inmediatamente despues (0 ms) se registra `memory warning` y `memory released ... profile=low` aun con `used=3%` y `143 MB` libres.
   - 48 lineas `BRIGHTSCRIPT: ERROR: ReadAsciiFile: file open for read failed: pkg:/components/Store.brs(1499)` (24 + 2 + 6 en frio; 8 + 2 + 6 en caliente).
   - Cero crashes de BrightScript y servidor web `http://192.168.1.78:8888` respondiendo `200` con `index.html`.

---

## 2. Diagnostico de causa raiz

### 2.1 Causa raiz principal: deadlock de overlay fantasma en arranque (`ProfilePicker` + `Shell_Placeholder` + `Router_Mount` silencioso)

El analisis del log y la captura demuestra matematicamente la cadena de fallo:

1. `Launch_Done()` solo tiene tres sitios de llamada en todo el codigo (`components/MainScene.brs:222`, `components/MainScene.brs:1047`, `components/MainScene.brs:1219`). Los dos ultimos son callbacks asincronos de `CatalogTask` y no pueden ejecutarse antes de `Log_Start()` (ultima linea de `MainScene.init()`). Por tanto, `Launch_Done()` se disparo en `MainScene.brs:222` (`if m.auth.visible or m.profiles.visible then Launch_Done()`).
2. Dado que `Config_NuvioServer()` es `""` y `Profile_Enter()` nunca corrio (lo cual habria puesto `m.hero.visible = false` y `m.skeleton.visible = true` en `loadHome()`), `Profile_Startup()` -> `showProfiles()` se ejecuto y `m.profiles.visible` quedo en `true`.
3. Sin embargo, en la captura `NavRail` y `Hero` (anteriores en z-order a `overlayHost`) siguen visibles y el `<Rectangle width="1920" height="1080" color="0x000000FF" />` de `ProfilePicker` no los cubre.
4. Mientras `m.profiles.visible = true` permanece activo sin estar montado/visible en `overlayHost`, `overlayOpen()` (`components/MainScene.brs`) devuelve `true` permanentemente y `MainScene.onKeyEvent()` (`if overlayOpen() then return false`) descarta todas las teclas del control remoto hasta que `Back` sale de la aplicacion (`EXIT_USER_NAV`).
5. Los fallos de diseno en el router lazy de Fase 2C que causan/ocultan este bloqueo son:
   - **`Shell_Placeholder()` + `overlayOpen()` sin verificar montaje real**: si `CreateObject("roSGNode", "ProfilePicker")` (o cualquier otro overlay lazy) falla y devuelve `invalid`, `Profile_Ensure()` asignaba silenciosamente `Shell_Placeholder()` (un `Group` sin padre) sin imprimir ningun error; luego `showProfiles()` marcaba `m.profiles.visible = true` en ese nodo huerfano, disparando `Launch_Done()` y bloqueando `overlayOpen()` para siempre.
   - **`Router_Mount()` con `catch e` vacio** (`components/ui/Router.brs`): cualquier fallo de montaje o `appendChild` quedaba silenciado sin diagnostico en `:8085`.
   - **Creacion/foco de `ProfilePicker` via `CreateObject` en `MainScene.init()` antes de `screen.Show()`**: `ProfilePicker` se muestra en el 100% de los arranques por defecto (`rememberProfile = false`) y solo tiene 5 nodos estaticos sin `<Video>` ni `<Timer>`; moverlo fuera del XML con `CreateObject` + `setFocus(true)` antes de `screen.Show()` introdujo fragilidad de registro/montaje/foco sin ahorrar costo en el arranque por defecto.

### 2.2 Bug critico adicional detectado en auditoria de diff: observadores de `ActionSheet` eliminados

En la auditoria contra `a4f130e6` se encontro que la unificacion de Fase 2C elimino accidentalmente en `components/MainScene.brs`:
- `m.sheet.observeField("chosen", "onSheetChosen")`
- `m.sheet.observeField("closed", "onSheetClosed")`

Sin esos observadores, el menu contextual (`Options`), dialogos `showMessage` y pickers basados en `ActionSheet` no pueden responder a seleccion ni cierre.

### 2.3 Falso `memory warning` inmediato al arranque (`source/main.brs`)

En `source/main.brs`, `devInfo.EnableLowGeneralMemoryEvent(true)` encola de inmediato un evento inicial `roDeviceInfoEvent` con el estado base `{ generalMemoryLevel: "normal" }`. La rama anterior (`msgType = "roAppMemoryNotificationEvent" or msgType = "roDeviceInfoEvent"`) disparaba `scene.memWarning = true` incondicionalmente ante cualquier `roDeviceInfoEvent`, ejecutando `onMemWarning()` a los 0 ms con `used=3%`.

### 2.4 Spam de 48 errores `ReadAsciiFile` en `components/Store.brs(1499)`

Dos defectos combinados causaban los 48 errores en `:8085`:
1. `St_Fs()` devuelve `invalid` en el Render Thread (Roku no permite `roFileSystem` en el Render Thread) y `StoreIndexTask` corre de forma asincrona, por lo que todas las lecturas iniciales de `MainScene.init()` llamaban `ReadAsciiFile("cachefs:/...")` y `ReadAsciiFile("tmp:/...")` sobre archivos inexistentes (2 errores por clave faltante).
2. Aun despues de terminar `StoreIndexTask` (`storeIndexReady = true`), `St_ReadFile` seguia cayendo al bucle `St_FilePaths(name)` cuando `known = St_FileIndexed(name)` era `""`, generando errores adicionales en timers posteriores (`onAmbientTimer`, etc.). Ademas `Mask_Global()` se llamaba antes de crear `m.global.stVer`, saltandose `m.stCache`.

### 2.5 Badge `IMDb` huerfano en `Hero.xml`

`<Poster id="imdb" ... />` en `components/views/Hero.xml` nacia con `visible="true"` por defecto, por lo que aparecia flotando solo en pantalla negra antes de que `Hero.render()` asignara `m.imdb.visible = rating <> ""`.

---

## 3. Cambios aplicados

| Archivo | Cambio | Proposito |
| --- | --- | --- |
| `components/MainScene.xml` | Se agrega `<field id="screenReady" type="boolean" alwaysNotify="true" onChange="onScreenReady" />` y `<ProfilePicker id="profiles" visible="false" />` dentro de `<Group id="overlayHost">`. | Garantiza registro y montaje de `ProfilePicker` al arranque (0 `<Video>` XML, 0 colisiones); sigue desmontandose tras `Profile_Enter()` via `Profile_Unload()`. |
| `components/ui/Router.brs` | Se agregan `Router_IsLowMemoryEvent`, `Router_IsMounted` y `Router_Create(parent, kind)` (usa `parent.createChild(kind)` primero con fallback a `CreateObject` + `Router_Mount`); `Router_Mount` devuelve `boolean` y registra cualquier fallo en consola `:8085` en vez de silenciarlo. | Elimina fallos silenciosos de creacion/montaje en todos los overlays/pantallas lazy. |
| `components/MainScene.brs` | 1) Restaura `m.sheet.observeField("chosen", "onSheetChosen")` y `m.sheet.observeField("closed", "onSheetClosed")`. 2) Vincula `m.profiles = m.top.findNode("profiles")` en `init()`. 3) Agrega `Shell_OverlayVisible(node, kind)` (exige nodo real + `visible` + `Router_IsMounted`) y lo aplica en `overlayOpen()`, `focusCurrent()` (incluyendo `ProfilePin` antes de `ProfilePicker`), `Launch_Done`, `Deep_Try` y `onKeyEvent`. 4) Migra todos los `*_Ensure` a `Router_Create` con log en fallo y fallback en `showProfiles()` a `Profile_Enter(profiles[0].id)` si `ProfilePicker` no estuviera disponible. 5) Agrega `onScreenReady()` para reaplicar `focusCurrent()` tras `screen.Show()` y emitir telemetria de arranque `shell ready ...`. 6) Preserva `storeIndexReady`/`storeFiles` preindexados y crea `stVer`/`stVerBig` antes de `Mask_Global()`. | Elimina el deadlock de overlay fantasma, asegura foco tras `screen.Show()`, restaura `ActionSheet` y aporta diagnostico directo en `:8085`. |
| `components/Auth.brs` | `Auth_Open` invoca `Auth_Ensure()` y verifica `Shell_IsReal` + `Router_IsMounted`; si falla en onboarding cae a `Profile_Startup()`. | Evita deadlock si alguna configuracion habilita `Auth_ShouldGate()`. |
| `components/Playback.brs` | `Player_Ensure()` crea `PlayerScreen` via `Router_Create(host, "PlayerScreen")` y valida `Router_Mount(host, node)`. | Hereda contexto de render/escena de inmediato y evita fallos silenciosos al abrir video. |
| `source/main.brs` | 1) `Main_IsLowMemEvent(msg.GetInfo())` filtra `roDeviceInfoEvent` para disparar `scene.memWarning = true` solo cuando `generalMemoryLevel` existe y es distinto de `"normal"` (`low`/`critical`). 2) `Index_BootStoreFiles()` preindexa `cachefs:/` y `tmp:/` en el Main Thread (`roFileSystem` legal y rapido) antes de `CreateScene("MainScene")`. 3) Dispara `scene.screenReady = true` inmediatamente despues de `screen.Show()`. | Elimina falso `memory warning` en arranque, elimina el spam de 48 `ReadAsciiFile` desde el primer milisegundo y garantiza reaplicacion de foco post-`Show()`. |
| `components/Store.brs` | Agrega `St_IndexReady()`; permite actualizar `m.global.storeFiles` en `St_FileIndexSet` (incluyendo desde Tasks) solo cuando la ruta realmente cambia; `St_ReadFile` omite el escaneo `St_FilePaths` en Render Thread cuando `St_IndexReady()` es `true` y `known = ""` (y limpia entradas obsoletas si una lectura conocida devuelve vacio). | Cero llamadas `ReadAsciiFile` a archivos inexistentes en Render Thread sin romper escrituras de Tasks ni fallback a `roRegistrySection`. |
| `components/views/Hero.xml` | `<Poster id="imdb" visible="false" ... />`. | Evita badge `IMDb` huerfano antes del primer `Hero.render()`. |
| `tests/test_device_profile.brs`, `tests/test_store.brs` | +11 verificaciones unitarias para `Router_IsLowMemoryEvent`, `Router_IsMounted`, `Router_Mount`, `St_IndexReady` y `St_FileIndexed`. | Cubre regresiones de filtrado de eventos de memoria y guardas del router/store. |

---

## 4. Verificacion estatica y pruebas ejecutadas

Comando ejecutado: `npm ci --ignore-scripts && npm run ci`

| Gate / Prueba | Resultado | Detalle |
| --- | --- | --- |
| `bsc --project bsconfig.json` | PASS | 0 errores de compilacion/sintaxis. |
| `npm run bs1140` | PASS | `BS1140 actuales: 0`, `Otros errores bsc: 0`. |
| `bslint` (`npm run lint:style`) | PASS | 0 errores (27 warnings `BSLINT1005`/`BSLINT1006` preexistentes, 0 nuevos). |
| `locale/*.json` | PASS | 11 archivos, 1339 claves consistentes con `en.json`. |
| Colisiones XML | PASS | 52 componentes, 444 usos, `0` colisiones. |
| Grafo de scripts | PASS | 52 XML, `UtilPure` sin dependencias, `UtilApp` con `I18n+UtilPure`, sin `BS1140` ignorado. |
| Gate estatico Fase 3A | PASS | `0` `<Video>` en XML, `0` `uiAct`, `0` `Flush()` fuera de `Store.brs`. |
| Suites unitarias (`brs-node --no-sg`) | PASS | **11 suites, 900 verificaciones** (`+11` respecto al build `9de870e2`). |
| Empaquetado (`tools/package.mjs`) | PASS | `dist/nuvio-roku.zip`: **1,322,364 bytes (1.26 MiB)**, 380 archivos (incluye `manifest`, `web/index.html`, `web/index-en.html`), `<= 2.0 MiB` y `< 4 MiB`. |

Nota de limite de verificacion local: `brs-node 2.7.3` no renderiza el arbol SceneGraph XML ni ejecuta el bucle de `roSGScreen`, por lo que las pruebas unitarias cubren logica pura, integridad XML/grafo/empaquetado y contratos de `Router`/`Store`/`DeviceProfile`; la verificacion final de render, foco remoto y `roFileSystem` en `source/main.brs` requiere reinstalacion en la Roku TV fisica.

---

## 5. Que esperar al reinstalar en la TV real (`JVC SI32RF`)

Ruta del zip actualizado:
`/home/sistver/orca/workspaces/nuvio-roku/nuvio-roku-neon-lead/dist/nuvio-roku.zip`
SHA-256: `9cdcf824980da501914a9c63db549ea5d7e88d9c8b093ad91ed22adbea3a1cc8`

Comportamiento esperado tras sideloadear y conectar telnet `:8085`:

1. **Consola `:8085` limpia:**
   - **0** lineas `BRIGHTSCRIPT: ERROR: ReadAsciiFile: file open for read failed: pkg:/components/Store.brs(1499)`.
   - **0** eventos `memory warning` / `memory released` al arrancar (salvo que realmente baje memoria).
   - Nueva linea de telemetria tras `start 0.2.2 beta ...`:
     `shell ready page=home area=page profiles=true auth=false overlay=true focus=ProfilePicker#profiles`
2. **Pantalla inicial y navegacion remota:**
   - Aparece `ProfilePicker` (`"¿Quién está viendo?"` con perfil `Principal` y boton `+ Agregar`).
   - D-pad izquierda/derecha mueve el anillo de foco entre `Principal` y `Agregar`.
   - Al presionar `OK` en `Principal`, `ProfilePicker` se cierra/desmonta (`Profile_Unload()`), se carga Home (o `emptyState` con QR y URL `http://192.168.1.78:8888` si aun no hay addons), sin badge `IMDb` huerfano.
   - Izquierda/Back abre `NavRail`, arriba/abajo recorre `Inicio`/`Buscar`/`Biblioteca`/`Ajustes`, `OK` en `Ajustes` abre `SettingsScreen` y `*` (`Options`) abre `ActionSheet` y responde a seleccion/cierre.

---

## 6. Hotfix #2: Falso modal "Actualización disponible - Versión 2.2.2" (`UpdateTask.brs`)

### 6.1 Evidencia observada
Tras instalar `23ecfc18`, la TV mostro `ProfilePicker` y entro al Home en espanol (`"Aún no tienes addons"` + QR de configuracion en `http://192.168.1.78:8888`, captura `/tmp/opencode/roku_screen3.jpg`), pero inmediatamente aparecio el modal bloqueante `"Actualización disponible - Versión 2.2.2"`.

Al consultar los releases publicados en upstream (`Esmequiinn/NuvioTVSmart-Roku`, lectura `gh api`):
- Todos los releases historicos usan `name` como semver canonico (`"0.1.3"` .. `"0.2.1"`, `"0.2.2"`), coincidiendo con `manifest` (`0.2.2`) y `CHANGELOG.md`.
- En el release `0.2.2`, `tag_name` tiene un typo (`"roku-v2.2.2"` en lugar de `"roku-v0.2.2"`), mientras `rel.name` es `"0.2.2"`.
- En `components/tasks/UpdateTask.brs`, `Upd_Check()` parseaba `rel.tag_name` antes que `rel.name`, extrayendo `[2, 2, 2]` y comparandolo contra `roAppInfo.GetVersion()` (`"0.2.2"` -> `[0, 2, 2]`), por lo que `Upd_Newer([2,2,2], [0,2,2])` siempre daba `true` (y ademas fallaba al buscar `## [2.2.2]` en `CHANGELOG.es.md`, cayendo al cuerpo en ingles).

### 6.2 Correccion aplicada
- **`components/tasks/UpdateTask.brs`**:
  - Se extrajo `Upd_SemverParts(text)` (regex `([0-9]+\.[0-9]+(?:\.[0-9]+)*)` via `Re_Get`) para obtener el semver real ignorando prefijos o numeros aislados como anos en titulos.
  - Se agrego `Upd_ReleaseParts(rel)` que prioriza semver valido (`>= 2` segmentos) en `rel.name` frente a `rel.tag_name` (con fallback a `rel.tag_name` cuando `rel.name` no contiene semver, preservando compatibilidad con releases futuros como `0.2.3+` con o sin `name`).
  - Se extrajo `Upd_PickRelease(list, localVer, seenTag, storeMode)` como funcion pura testeable usada directamente por `Upd_Check()`.
- **`tests/test_update.brs`** y **`tests/run.js`**:
  - Nueva suite unitaria con **18 verificaciones** en `brs-node --no-sg` cubriendo `roku-v2.2.2` (`name: "0.2.2"`) vs local `"0.2.2"` (NO avisa), `0.2.3` vs `"0.2.2"` (SI avisa con `"0.2.3"`), fallback cuando solo `tag_name` tiene semver (`roku-v0.2.4`), `draft: true` ignorado, `seenTag` respetado y `storeMode = true`.

### 6.3 Verificacion CI y artefacto actualizado
- `npm ci --ignore-scripts && npm run ci`: PASS (`bsc` 0 errores, `0` `BS1140`, `bslint` 0 errores, `0` colisiones XML, `0` `<Video>` XML, `0` `uiAct`, `0` `Flush()` fuera de `Store.brs`, **12 suites / 918 verificaciones**).
- Nuevo paquete: `/home/sistver/orca/workspaces/nuvio-roku/nuvio-roku-neon-lead/dist/nuvio-roku.zip`
- Tamano: **1,322,687 bytes (1.26 MiB)**, 380 archivos
- SHA-256: `d346b71d726219a00e4dbc2d9e7c56d976ba7ba1ecc841dd52e96e4cec447cd7`
- Al reinstalar en la TV, el modal `"Actualización disponible"` ya no debe aparecer para `0.2.2` y el usuario queda directo en Home/emptyState navegable.

---

## 7. Hotfix #3: Crash de `PlayerScreen` tras error `-5` HEVC, failover/ordenamiento de fuentes compatibles y limpieza de ruido en consola

### 7.1 Evidencia observada en la TV real (`pve:/tmp/roku-session2.log`)
- Con AIOStreams devolviendo fuentes 4K/x265 primero en la JVC SI32RF (720p sin decodificador HEVC):
  - `player error -5 unsupported video format mediaerror :pump:Unsupported video format: ISO/IEC 23008-2 Annex-B, H.265, HEVC`
  - Seguido inmediatamente de crash interno: `Dot Operator attempted with invalid BrightScript Component or interface reference. | PlayerScreen.brs:1617 | PlayerScreen.brs:1028`.
- Causa raiz del crash: en `components/views/PlayerScreen.brs:1026`, `m.top.event = { type: "error", ... }` dispara de forma sincrona `onPlayerEventShell` -> `Play_Fail` -> `closePlayer(false)` -> `Player_Unload()` -> `PlayerScreen.onUnmount()`, que limpia `m.controls = invalid` y desmonta `m.video`; al volver el flujo a `PlayerScreen.brs:1028`, `if m.controls.visible then paintButtons()` desreferenciaba `m.controls` ya `invalid`.
- Un stream 1080p H.264 (Breaking Bad) reprodujo correctamente (`ttff total=5655ms probe=293ms init=4492ms route=native attempts=1`), con `memory warning`/`memory released` limpio sin crash.
- Ruido adicional en consola: `ParseJSON: Unexpected trailing data` en `components/Http.brs(24)` y `ReadAsciiFile: file open for read failed` en `Vod.brs(10)`, `IptvPrefs.brs(238)` (18x), `CatalogTask.brs(284/416)`, `PosterCacheTask.brs(41/129)` y `ServerTask.brs(578/580)`.

### 7.2 Cambios aplicados
1. **Proteccion contra crash en `components/views/PlayerScreen.brs`**:
   - Bandera `m.unmounted` en `init()` / `onUnmount()` y limpieza explicita de `m.video = invalid` / `m.top.video = invalid`.
   - En `onState_Run()`: guardas de `m.unmounted`/`m.video`/`m.controls`/`m.buffering`/`m.pauseScreen`; en `state = "error"` se adjuntan `code` y `detail` en el evento y se retorna inmediatamente tras emitir `m.top.event = ...` (evitando tocar `m.controls.visible` tras `onUnmount()`). Guardas equivalentes en `onPosition_Run()`, `togglePlay()`, `vPos()` y `state = "finished"`.
2. **Failover automatico y recuperacion ante formato no compatible (`components/Playback.brs`)**:
   - `Play_IsUnsupportedFormat(code, message, detail)` detecta codigo `-5` o cadenas `unsupported video format` / `HEVC` / `H.265` / `23008-2` / `AV1` / `VP9`.
   - Ante formato no compatible, `onPlayerEvent` omite reintentos inutiles (`nextAttempt`) sobre la misma URL HEVC y dispara `Play_Fail(..., allowUnsupported = true)` -> `Failover_Next` / `Failover_Pick`, probando automaticamente hasta `failoverCount` fuentes compatibles (`not Stream_Unplayable` y `not Audio_Unplayable`, sin repetir `tried`).
   - Si no hay mas fuentes compatibles, cierra el player limpiamente, vuelve a `StreamsScreen` (ya ordenado con compatibles arriba) y muestra el aviso claro via `Toast_Show` / `playbackFailureText` (ahora sensible tambien al `detail` del error del decodificador).
3. **Ordenamiento e indicador en fuentes manuales (`components/Streams.brs`, `components/views/StreamsScreen.brs`, `components/Playback.brs`)**:
   - `Streams_CompatOrder(list)` (invocado por `syncStreams()`) coloca las fuentes compatibles primero (ordenadas por audio) y pospone las fuentes `Stream_Unplayable` (4K/HEVC/x265/10bit/HDR/DV segun capacidades del Roku) al final con `incompatible = true`, conservando la opcion manual si el usuario baja hasta ellas.
   - `StreamsScreen.brs` antepone el badge rojo `"No compatible"` en las tarjetas marcadas `incompatible = true`.
   - `Autoplay_Pick` tambien respeta `rokuSafe` al reutilizar `file` recordado y nunca auto-selecciona en modo `manual`.
4. **Limpieza de ruido en logs**:
   - `components/Http.brs`: `Http_SafeJsonParse` recorta y verifica delimitadores JSON `{...}` / `[...]` antes de llamar `ParseJson`, evitando `Unexpected trailing data` con respuestas HTML/texto.
   - Guardas `fs.Exists(...)` / `St_IndexReady()` antes de `ReadAsciiFile` en `components/Vod.brs`, `components/IptvPrefs.brs` (+ `St_FileIndexSet` en `components/tasks/IptvTask.brs`), `components/tasks/CatalogTask.brs`, `components/tasks/PosterCacheTask.brs` y `components/tasks/ServerTask.brs` (con `Http_SafeJsonParse` en `Srv_IptvState`).
5. **Pruebas unitarias (`tests/test_playback_failover.brs`, `tests/test_streams.brs`, `tests/test_http_swr.brs`, `tests/run.js`)**:
   - +26 nuevas verificaciones cubriendo `Play_IsUnsupportedFormat`, `Failover_Pick` (4K/HEVC/TrueHD omitidos -> elige 1080p H.264 -> 720p H.264 -> `-1`), `Streams_CompatOrder`, modo manual y `Http_SafeJsonParse` con HTML/trailing data.

### 7.3 Verificacion CI
- `unset NUVIO_CONFIG_FILE && npm ci --ignore-scripts && npm run ci`: PASS (`bsc` 0 errores, `0` `BS1140`, `bslint` 0 errores, `0` colisiones XML, `0` `<Video>` XML, `0` `uiAct`, `0` `Flush()` fuera de `Store.brs`, **13 suites / 944 verificaciones**, overlay `Config.brs` OK).
