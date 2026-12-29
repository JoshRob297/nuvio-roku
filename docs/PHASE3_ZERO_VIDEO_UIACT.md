# Fase 3A: 0 `<Video>` al arranque, 0 `Flush()` en UI y retiro de `uiAct`

- **Rama base:** `JoshRob297/nuvio-roku-integration` HEAD `e3b56e9a` (Fases 0, 1, 2A, 2B, 2C).
- **Worker:** `deepseek-player-zero-video`.
- **Fecha:** 28 de diciembre de 2026.
- **Alcance:** player lazy/unload, persistencia de pantalla/perf por cola async, retiro de `m.global.uiAct`, tests y gates estaticos. Sin cambios en `Iptv.brs`, `LiveUi.brs`, `IptvPrefs*`, `tasks/IptvTask.*`, `package.json`, `bsconfig.json`, `.github/workflows/*`, `manifest`, `images/**`, `I18n.brs`, `Http.brs`, `tasks/CatalogTask.*`, `tasks/StreamTask.*` ni `docs/PHASE3_IPTV_LINT.md`.

## 1. PlayerScreen lazy y 0 `<Video>` al arranque

### Inventario de `<Video>` en XML

| Archivo | Antes | Despues |
|---|---:|---:|
| `components/views/PlayerScreen.xml` | 1 (`<Video id="video">`, linea 47) | **0** (reemplazado por `<Group id="videoHost" />`, linea 48) |
| Resto de `components/**/*.xml` | 0 | **0** |
| **Total XML** | **1** | **0** |

Verificacion estatica permanente en `tests/run.js` (`checkPhase3Static`, lineas 216-267): falla si aparece cualquier etiqueta `<Video` en XML de `components/`, si `MainScene.xml` instancia `<PlayerScreen>` o si hay referencias `uiAct`.

Al arranque solo se instancian los nodos declarados en `MainScene.xml`: no hay `PlayerScreen` ni `<Video>`. El unico `<Video>` del reproductor se crea dinamicamente dentro de `PlayerScreen.init()` al llamar `Player_Ensure()`:

- `components/MainScene.xml`: eliminado `<PlayerScreen id="player" visible="false" />`; `<Group id="screenHost" />` movido despues de `StreamsScreen` (linea 164) para conservar el z-order original del reproductor (encima de Home/Details/List/Streams y debajo de ActionSheet/overlayHost/Toast/loading).
- `components/views/PlayerScreen.xml`: `<Video ...>` sustituido por `<Group id="videoHost" />` (linea 48); declarado `<function name="onUnmount" />` en `<interface>` (linea 35).
- `components/views/PlayerScreen.brs:1-12`: `init()` crea el `Video` hijo de `videoHost` bajo demanda con los mismos campos (`1920x1080`, `enableUI=false`, `enableTrickPlay=false`, `focusable=false`).
- `components/views/PlayerScreen.brs:1633`: `onUnmount()` detiene todos los timers (`hide/pause/seek/clock/buf/hold/ex/post/subSync/parental/seekGuard`), quita observadores del `Video`, ejecuta `control="stop"` y `content=invalid`, y limpia colas/referencias de UI.
- `components/Playback.brs:5-66`: helpers de ciclo de vida:
  - `Player_IsOpen()` (`:5`) responde `false` si `m.player` es `invalid`.
  - `Player_Ensure()` (`:10`) crea `PlayerScreen` bajo demanda, lo monta en `m.screenHost`, observa `event` -> `onPlayerEventShell`, obtiene `node.video`, observa `position`/`state` -> `onPlayerPosition`/`onPlayerVideoState`, aplica `globalCaptionMode` segun preferencias y persiste `m.player`/`m.playerVideo`.
  - `Player_Unload()` (`:41`) deja `m.player`/`m.playerVideo` en `invalid`, detiene el pipe, desobserva y limpia `position`/`state` del `Video` (`control="stop"`, `content=invalid`), desobserva `event` del nodo y ejecuta `Router_Detach(node)` (invoca `onUnmount()` y remueve el nodo del arbol).
- `components/MainScene.brs:26-27`: `m.player` y `m.playerVideo` arrancan `invalid`; se eliminaron los `observeField` de `init()` (lineas 209-211 originales), ahora los registra `Player_Ensure()`.
- `components/Playback.brs:1405` (`showPlayer`): llama `Player_Ensure()` antes de poblar/activar el reproductor; `launchAttempt()` (`:1558`) retorna si `m.player`/`m.playerVideo` son invalidos; `closePlayer_Run()` (`:2322`) llama `Player_Unload()` en todas sus ramas tras ocultar el reproductor (incluida la ruta de error) y `fallbackFromReuse()` tambien descarga el nodo al ocultarlo.
- Proteccion de accesos: todos los usos de `m.player`/`m.playerVideo` en `components/Playback.brs` usan `Player_IsOpen()`, `Player_Ensure()` o guardas `invalid`; en `components/MainScene.brs` se reemplazo `m.player.visible` por `Player_IsOpen()` y se protegio `m.player`/`m.playerVideo` en `applyTheme()`, `onPlayerEventShell()`, `Shell_CleanupHidden()`, `overlayOpen()`, `focusCurrent()`, `cancelBusy()`, `Deep_Try()`, `reloadWhenIdle()`, `onServerChanged()` y `onProgressTimer()`. `components/Party.brs` (`Party_Create`, `Party_Indicator`, `Party_Open`, `Party_Sync`, `Party_OnPlaying`, `onPartyState`) y `components/Menus.brs:24` se guardaron con `Player_IsOpen()`/`invalid` porque tambien leian `m.player` (archivos fuera de la lista inicial pero no de 3C). `Play_Pos()`/`Play_Dur()` (`Playback.brs:2700-2710`) devuelven `0.0` sin `m.playerVideo`.
- Nodos estaticos `m.details`, `m.list`, `m.streamsScreen`, `m.sheet`: siguen siendo hijos eager de `MainScene.xml` (nunca se descargan en esta fase) y se agregaron guardas `invalid` en las rutas de `Playback.brs`/`MainScene.brs` que participan en abrir/cerrar reproductor y foco (`openDetails`, `closeDetails`, `Details_Extra`, `renderDetailButtons`, `runDetailAction`, `Shuffle_Play`, `EpAct_Run`, `Org_Open`, `Related_Open`, `openStreams`, `closeStreams`, `onStreamsEvent`, `onTrailerFound`, `openTrailer`, `Comment_Open`, `onDetailsVisibleShell`, `onPlayerEventShell`, `applyTheme`, `focusCurrent`, `overlayOpen`, `onServerChanged`, `Shell_CleanupHidden`, `Continue_Play`). En `closeStreams`/`syncStreams` se valida `m.streamsScreen`.

## 2. 0 `Flush()` sincronos en Render Thread

- `components/UtilPure.brs` queda con **0 `Flush()`**. Se retiraron `Screen_Save`, `Perf_SetMode` y `Perf_Learn` de `UtilPure.brs` (lineas 829-867 originales) para respetar la frontera `UtilPure` sin dependencias de `Store`; conservan nombre y firma publica pero viven en `components/Store.brs`.
- `components/UtilPure.brs:824-856`: `Screen_Mode()`, `Perf_Mode()` y `Perf_Light()` consultan overrides en memoria (`m.screenModeOverride`, `m.perfModeOverride`, `m.perfAutoOverride`) antes del registro para que un cambio de modo se refleje de inmediato en la sesion aunque la escritura a disco sea asincrona.
- `components/Store.brs:83-93`: `St_OpKey()` namespacia operaciones `reg`/`regdel` por `op.section` (`r:<section>:<key>`); sin seccion mantiene el formato previo (`r:<key>`) por compatibilidad con tests existentes.
- `components/Store.brs:172-212`: `StoreWrite_Run()` aplica `op.section` (default `nuviotv`) y agrupa secciones tocadas; el `Flush()` se ejecuta exclusivamente dentro de `if needFlush and St_IsTask()` (`:207-211`) para todas las secciones pendientes.
- `components/Store.brs:222-255`: nueva API de cola (`St_QueueSectionReg`, `St_QueueSectionRegDelete`) y reimplementacion de firmas publicas:
  - `Screen_Save(key, mode)` (`:233`): actualiza `m.screenModeOverride`, encola `nuviotv_screen` con `St_QueueSectionReg` y envia con `St_TaskSend()`.
  - `Perf_SetMode(mode)` (`:240`): actualiza overrides en memoria, encola `nuviotv_perf/mode` y, si aplica, encola borrado de `nuviotv_perf/auto`; envia con `St_TaskSend()`.
  - `Perf_Learn()` (`:249`): marca `m.perfAutoOverride`, invalida cache de `Perf_Light` y encola `nuviotv_perf/auto = "1"` con `St_TaskSend()`.
- `components/tasks/StoreWriteTask.brs/.xml`: no requirio cambios; ya serializa/coalesce las ops del request y ahora `StoreWrite_Run` maneja secciones extra. `ack` sigue reportando `seq`/`maxOp` y `St_PendingSync` sigue evictando pendientes.
- Excepciones de `Flush()` restantes, todas en `components/Store.brs` y fuera de Render Thread:
  - `:209` `StoreWrite_Run` solo si `St_IsTask()`.
  - `:282` `St_Get` rama migracion legacy cuando `St_IsUi()` es falso (Task).
  - `:318`, `:324` `St_Set` tras `if St_IsUi() ... return` (Task).
  - `:348` `St_Remove` tras `if St_IsUi() ... return` (Task).
- Gate estatico en `tests/run.js` (`checkPhase3Static`): falla si existe `Flush(` en cualquier `.brs` fuera de `components/Store.brs`. Nota: `Screen_Save`/`Perf_SetMode`/`Perf_Learn` ahora requieren que el XML del componente incluya `Store.brs`; los callers actuales (`MainScene.xml` y `LiveScreen.xml`) ya lo incluyen.

## 3. Retiro de `m.global.uiAct`

- `git grep -n uiAct -- components source` = **0 resultados activos**. Las unicas menciones quedan en documentacion historica (`docs/ARQUITECTURA_ROKU_LOWEND.md`, `docs/INTEGRACION_FASE2B_2C.md`, `docs/SHELL_LAZY.md`, `docs/PERF_RENDER_MEMORY.md`) y en este informe.
- `components/MainScene.brs:110`: eliminado campo `uiAct` de `m.global.addFields(...)`.
- `components/MainScene.brs:1163-1175`: `onUiWatch()` ya no lee `uiAct`; conserva el contador local `m.uiStalls`, el diagnostico `m.lastAct` y el timer `m.uiWatch` (solo activo en perfiles no `low`). No se agrego flag global nuevo.
- Eliminadas todas las escrituras `m.global.setField("uiAct", ...)` en 14 views: `PlayerScreen.brs` (33), `PlayerExtras.brs` (11), `StreamsScreen.brs` (9), `ListScreen.brs` (6), `NavRail.brs` (5), `ReminderCard.brs` (3), `RecentSearches.brs` (3), `LiveWatch.brs` (3), `DiscoverBar.brs` (3), `Toast.brs` (2), `SourcesPanel.brs` (2), `Avatar.brs` (2), `ActionSheet.brs` (2) y `NavRail.paint` (1 condicional).
- `components/views/PosterItem.brs:39-41`: `noteAct()` queda no-op documentado (sin `hasField`/`setField` sobre `m.global`) para conservar compatibilidad de llamadas internas sin costo de copia profunda.
- El diagnostico de stalls de `onUiWatch` sigue funcionando con `m.lastAct`; no habia otro consumidor funcional de `uiAct` (confirmado por grep previo).

## 4. Tests y CI

- `tests/run.js`: nueva validacion estatica `checkPhase3Static()` (lineas 216-267) y suite `test_section_queue.brs` registrada en linea 308.
- `tests/test_section_queue.brs` (21 verificaciones): namespacing de claves por seccion en `St_OpKey`, cola con coalesce por `section+key`, operaciones `reg`/`regdel`, `St_OpsPrune` y overrides en memoria de `Screen_Mode`/`Perf_Mode`/`Perf_Light`.
- `npm ci --ignore-scripts && npm run ci`:
  - `bsc`: 0 errores.
  - `bs1140`: 0 `BS1140`, 0 otros errores.
  - `locale`: 11 archivos, 1,339 claves consistentes.
  - `ids XML`: 52 componentes, 442 usos, 0 colisiones.
  - Grafo scripts: 52 XML, `UtilPure` sin dependencias, `onUnmount` declarado en `PlayerScreen.xml`.
  - Fase 3A estatico: 0 `<Video>` XML, 0 `uiAct`, 0 `Flush()` fuera de `Store.brs`.
  - Suites `brs-node --no-sg`: **10 suites, 865 verificaciones, 0 fallos**.
  - Paquete: **726 archivos, 1,585,053 bytes (1.51 MiB) < 4 MiB**, con `web/index.html` y `web/index-en.html`.

## 5. Riesgos y pendientes

1. **Validacion en TV real pendiente (Fase 4):** la creacion dinamica de `<Video>` en `PlayerScreen.init()` y el montaje/desmontaje de `PlayerScreen` via `screenHost` (reordenado en `MainScene.xml:164`) deben probarse en la Roku fisica; `brs-node --no-sg` no ejecuta SceneGraph ni Video.
2. **Desmontaje dentro del callback `onPlayerEventShell`:** `Player_Unload()` ejecuta `Router_Detach` durante el manejo del evento `event` del reproductor. Si la Roku TV mostrara reentrancia al remover el nodo emisor, mover el detach al siguiente tick (`Timer`) sin cambiar la API; validar en humo real.
3. **`Perf_SetMode`/`Screen_Save`/`Perf_Learn` movidos de `UtilPure.brs` a `Store.brs`:** conservan firma, pero cualquier XML futuro que los invoque debe incluir `Store.brs` (hoy `MainScene.xml` y `LiveScreen.xml` lo hacen). `DeviceProfile.brs` solo usa `Perf_Mode` (permanece en `UtilPure`).
4. **Persistencia async:** `Screen_Save`/`Perf_SetMode`/`Perf_Learn` dependen de `StoreWriteTask`; si la app se cierra en la ventana milimetrica antes del flush de la tarea, el ultimo cambio podria no persistir (el override en memoria si aplica en la sesion). `StoreWrite_Run` en fallback sin tarea (`St_IsTask()=false`) no hace `Flush()` para respetar 0 Flush UI.
5. **`Perf_Learn`/`Perf_Mode`/`Screen_Mode`** aun leen `roRegistrySection.Read()` sincrono (lectura pequena, sin `Flush`); si se quiere cero I/O sincrono absoluto, cachear en `StoreIndexTask` en una fase posterior.
6. **Nodos `m.details`/`m.list`/`m.streamsScreen`/`m.sheet`** siguen eager en `MainScene.xml`; otros archivos (`CloudUi.brs`, `Sheet.brs`) acceden directamente a ellos (preexistente). Se protegieron las rutas de `Playback.brs`/`MainScene.brs` del reproductor; su lazy/unload completo queda para 3B/3C.
7. **`Router_LazyNames`** no incluye `PlayerScreen` (test existente `test_device_profile.brs:21` espera `false`); el ciclo de vida del player se gestiona con `Player_Ensure()`/`Player_Unload()` en `Playback.brs`. Si 3B centraliza todo en Router, actualizar ese test.
8. **`Party.brs` y `Menus.brs`** fueron tocados fuera de la lista inicial de views para proteger `m.player`; no pertenecen a 3C. No se tocaron archivos prohibidos.
9. **`UtilPure` sin `Flush`** verificado; los 5 `Flush()` restantes en `Store.brs` estan justificados por rama Task/no-UI (seccion 2).

## 6. Checklist de humo en Roku TV real

- [ ] Arranque en frio: consola/`Log_Start` sin errores; comprobar via `m.global`/debug que no se crea `PlayerScreen` ni ningun nodo `<Video>` hasta reproducir.
- [ ] Navegacion Home -> Details -> volver: foco, Hero, listas y trailers sin cambios; `Details` sin `<Video>` en arbol hasta pedir trailer.
- [ ] Reproducir pelicula/episodio (fuente directa HLS/MP4): `Player_Ensure` crea nodo y `<Video>`, primer frame OK, controles/foco OK, `closePlayer` descarga nodo y el arbol vuelve a 0 `<Video>`; reabrir reproduce de nuevo.
- [ ] Cerrar desde Back, desde `event=close`, error de fuente y fin de reproduccion: sin crash, foco vuelve a Details/Streams/Home correcto.
- [ ] Salir del player con `streamsScreen` abierto y con lista/menu abierto: z-order y foco correctos (validar reorden de `screenHost`).
- [ ] Trailers (`TrailerPlayer`, `Hero`, `ExpandedCard`), `LiveScreen` y `ActionSheet` siguen creando su Video solo al abrirse y liberandolo al cerrar.
- [ ] Reprogramar fuente (`source`/`switch`), auto-siguiente episodio, Watch Party (crear/unirse/sync), salida de party.
- [ ] Subtitulos internos/externos, audio, `resumeOverride`, seek y `pipeSeek`/TsPipe (si aplica) sin errores en consola.
- [ ] Ajustes -> Pantalla: cambiar modo en Live/Player, salir y reabrir seccion (debe recordar via override/cola async) y reiniciar app (debe persistir desde registro tras el flush de `StoreWriteTask`).
- [ ] Ajustes -> Perfil de rendimiento (`auto`/`light`/`normal`), modo `light` aplica de inmediato, `Perf_Learn` tras 3 stalls persiste `auto=1` (revisar que no haya `Flush` en log/UI thread).
- [ ] Sesion prolongada/`LowGeneralMemory`: sin cierres OOM, `onUiWatch` registra `stall` solo con `m.lastAct` (sin `uiAct`), `StoreWriteTask` activo sin errores de seccion.
