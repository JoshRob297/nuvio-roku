# Fase 2C - Shell ligera, pantallas lazy, `<Video>` unico, i18n y `m.global`

- **Rama:** `JoshRob297/nuvio-roku-ds-shell` (parte de `JoshRob297/nuvio-roku-integration`, HEAD `c03e3a10`).
- **Alcance:** reducir el arranque y la RAM base en Roku TV de gama baja sin tocar `Playback.brs`, `Store.brs`, `Http.brs`, tareas de 2B ni `Util*.brs`.
- **Restriccion de fronteras:** los controladores `components/LiveUi.brs`, `Auth.brs`, `Settings.brs`, `Party.brs`, `Menus.brs`, `Pages.brs`, `RatingsUi.brs`, `Sheet.brs` y las vistas no listadas en el encargo no se editaron. La shell los acomodo con placeholders/envoltorios desde `MainScene.brs`.

## 1. Cambios por archivo

| Archivo | Cambio |
|---|---|
| `source/main.brs:14-17` | Se elimino la lista fija de modelos que elegia `MainSceneBase`; siempre se crea `MainScene`. |
| `components/MainSceneBase.xml` | **Eliminado** (191 lineas duplicadas). La unica escena es `MainScene`. |
| `components/MainScene.xml` | Se quitaron del arbol inicial: `ExpandedCard`, `LiveScreen`, `SettingsScreen`, `ProfilePicker`, `ProfilePin`, `AuthScreen`, `TrackAuth`, `TrailerPlayer`, `PartyJoin`, `PartyPanel`, `AmbientMode`, `UpdatePrompt`, `RatePanel` y `gifLayer`/hijos. Se agregaron `DeviceProfile.brs`, `ui/Router.brs` y los hosts `gifHost`, `expandedHost`, `screenHost` y `overlayHost`. |
| `components/core/DeviceProfile.brs` | Nuevo. `DP_Classify` puro (`low`/`mid`/`high`), `DP_Detect` defensivo con `roDeviceInfo`/`roAppMemoryMonitor`/`Perf_Mode`/`App_Lite`, `DP_Apply` escribe `m.global.perfProfile` como escalar seguro. Ante API ausente o duda cae a `low`. |
| `components/ui/Router.brs` | Nuevo. Registro `Router_LazyNames`/`Router_IsLazy`, hosts, `Router_CanExpand` y pila pura; helpers `Router_Mount`, `Router_Detach` (llama `onUnmount` y hace `removeChild`) y `Router_ChildrenClear`. |
| `components/MainScene.brs` | `init()` reescrito para lazy loading: placeholders `Group` ocultos para campos que controladores prohibidos leen (`profiles`, `settings`, `auth`, `pinPad`, `partyJoin`, `partyPanel`, `ratePanel`), campos reales `invalid` para nodos que solo usa la shell (`expanded`, `ambient`, `updatePrompt`, `trailerPlayer`, `livePage`, `keyboard`, `trackAuth`). Funciones `*_Ensure`/`*_Unload` (`:290-565`), `Shell_CleanupHidden` (`:259`), `Shell_ShowPage` (`:282`), wrappers de eventos (`onSettingsEventShell` `:581`, `onPlayerEventShell` `:601`, `onDetailsVisibleShell` `:610`) y `onMemWarning` (`:1814`) con limpieza de pantallas ocultas y degradacion a `low`. |
| `components/MainScene.brs` (`applyTheme:712-746`) | `m.global.accent/clock24` y perfil `m.perfProfile`; `m.settings.accent` solo si el nodo real existe. |
| `components/MainScene.brs` (`overlayOpen:1267`, `focusCurrent:1286`) | Guardas `invalid`/placeholder y limpieza de nodos ocultos. |
| `components/MainScene.brs` (`onRowFocused:1401`, `scheduleExpand`, `onExpandTimer:2113`, `openExpanded:2139`) | Se elimina la dependencia de `m.global.focusCard`; la expansion se agenda desde `rowItemFocused` de `RowList` (`scheduleExpand`) y se resuelve con `activeRows()`/`getRowItem()`. En perfil `low` no se crean campos `expand*`, no se abre `ExpandedCard` y no hay observadores. En `mid`/`high` se conserva la feature con `expandShift`/`expandRow`/`expandIndex`. |
| `components/MainScene.brs` (`Gif_Bind:2548` y `Gif_*`) | `gifLayer` se crea dinamicamente en `gifHost` la primera vez que se usa (solo `mid`/`high`). En `low` no se crean timers ni campos `gifCard`/`gifUrl`; `Gif_Hide`/`Gif_CardArt`/etc. toleran campos ausentes. |
| `components/views/Hero.xml/.brs` | Sin `<Video>` en XML; se quito `I18n.brs` no usado. `Hero_VideoEnsure`/`Hero_VideoDrop` (`Hero.brs:341-377`) crean/eliminan el `Video` bajo demanda en `onTrailer`; `onUnmount` (`:380`) limpia video, `loadStatus` y `PosterCacheTask` de precarga. Se quitaron todas las escrituras `uiAct` del archivo. |
| `components/views/DetailsScreen.xml/.brs` | Sin `<Video id="trailerVideo">`. `Trailer_VideoEnsure`/`Trailer_VideoDrop` (`DetailsScreen.brs:46-81`) crean/eliminan el `Video` solo en `startTrailer`/`stopTrailer`; `onTrailerState` y `endTrailer` toleran `m.video = invalid`; `onUnmount` (`:75`) limpia trailer/timer/observadores. |
| `components/views/ExpandedCard.xml/.brs` | Sin `<Video>` ni `I18n.brs`. `Video_Ensure`/`Video_Drop` (`:29-54`) crean el `Video` solo al reproducir trailer (insertado en indice 1) y lo eliminan al cerrar/terminar/desmontar; `onUnmount` (`:56`). |
| `components/views/TrailerPlayer.xml/.brs` | Sin `<Video>` en XML. `Video_Ensure`/`Video_Drop` (`:7-32`) recrean el reproductor al recibir `trailer`; `onUnmount` (`:34`); conserva `L_Texts` de `I18n.brs`. |
| `components/views/LiveScreen.xml/.brs` | Sin `<Video>` embebido. `Live_VideoEnsure`/`Live_VideoDrop` (`LiveScreen.brs:80-107`) crean el `Video` al instanciar la pantalla (que ahora es lazy) y lo liberan en `onUnmount` (`:109`), junto con timers `preview/clock/watchdog/retry/bar/zap/ov`, tareas `load/guide/art`, observers y flags de carga. Se corrigieron `loadWidth/loadHeight` al tamano real en `artLogo` (`LiveScreen.xml:31`), `artImg` (`:32`) y `barLogo` (`:54`). Se quitaron escrituras `uiAct` de `LiveScreen.brs`; quedan las de `LiveWatch.brs` (archivo no permitido). |
| `components/views/PosterItem.xml/.brs` | Se quito `I18n.brs` del XML (la tarjeta reciclada no copia `m.global.i18n`). `noteAct` (`PosterItem.brs:39-47`) queda compatible y sin escribir `uiAct` salvo `diagUi=true` explicito. Se elimino la escritura `focusCard` (`:333` original) y se conservan `MaskGroup`/caps/`observeField("expandShift")` condicional. `Gif_Update` sale en perfil `low` o sin campo `gifCard`. |
| `components/views/StreamCard.xml/.brs` | Se quito `I18n.brs` del XML y las 3 escrituras `uiAct`; sigue recibiendo textos traducidos en el `ContentNode`. |
| `components/views/SettingsScreen.xml/.brs` | Se quito `I18n.brs` no usado, escrituras `uiAct` y se agrego `onUnmount` (`:501`) que detiene `rowsTimer`, quita observers y limpia `rows`/`nav`. |
| `components/views/ProfilePicker.*`, `ProfilePin.brs`, `AuthScreen.brs`, `TrackAuth.brs`, `PartyJoin.brs`, `PartyPanel.brs`, `AmbientMode.brs`, `UpdatePrompt.brs`, `RatePanel.brs` | Se quitaron escrituras `uiAct` y se agrego `onUnmount` (`ProfilePicker.brs:132`, `ProfilePin.brs:186`, `AuthScreen.brs:154`, `TrackAuth.brs:130`, `PartyJoin.brs:225`, `PartyPanel.brs:424`, `AmbientMode.brs:188`, `UpdatePrompt.brs:57`, `RatePanel.brs:187`) con limpieza de hijos, timers, `loadStatus`, URIs/QR y listas locales. `TrackAuth` incorpora `onMount` para re-observar `tick`/QR si el nodo se desmonta y se vuelve a montar. `ProfilePicker.xml:14` declara `loadWidth=400`/`loadHeight=250` para el glow optimizado. |
| `components/I18n.brs` | Nota de arquitectura; `L()` conserva su contrato y cache por VM (tests existentes). Las tarjetas recicladas ya no incluyen el script. |
| `images/glow.png` | Optimizado de `1600x1000` RGBA (`290,271` bytes) a `400x250` RGBA (`36,931` bytes), manteniendo transparencia y uso en `ProfilePicker`. |
| `tests/test_device_profile.brs` + `tests/run.js` | Nueva suite `brs-node --no-sg` de `DeviceProfile` y `Router` (29 verificaciones). Se agrego una linea en `suites`. |

## 2. Ciclo de vida y fronteras con controladores prohibidos

`Playback.brs` (2B) sigue accediendo directo a `m.player`, `m.playerVideo`, `m.details`, `m.list`, `m.streamsScreen`, `m.sheet` y `m.trailerPlayer`. Para no romperlo:

- `PlayerScreen` (con su unico `Video`), `DetailsScreen`, `ListScreen`, `StreamsScreen` y `ActionSheet` siguen instanciados desde `MainScene.xml`.
- `m.player` y `m.playerVideo` nunca quedan `invalid` al arranque.
- `trailerPlayer` se crea bajo demanda cuando `details.visible` pasa a `true` (`onDetailsVisibleShell`, `:610`), antes de que el usuario pueda pulsar Trailer; su `<Video>` interno nace solo al recibir `trailer` y muere al cerrarse. El nodo se desmonta al ocultarse `details`.
- `ratePanel` se crea en el mismo `onDetailsVisibleShell` (unico origen real de `Rate_Open` en `Playback.brs:320,413`).
- `partyPanel` se asegura en `onPlayerEventShell` cuando el evento del reproductor es `party` (`Playback.brs:1596` llama `Party_Menu`).
- `settings` se asegura en `Shell_OpenSettings` antes de llamar a `openSettings()` (unico llamador esta en `MainScene`). Al cerrarse se desmonta y se reemplaza por un `Group` oculto para que `Menus.goHome` (`m.settings.visible = false`) y `refreshSettings()` sigan siendo seguros.
- `auth`, `partyJoin` y `trackAuth` se aseguran en `onSettingsEventShell` (`:581`) antes de despachar el evento de `Settings` (unica ruta de `Auth_Open("settings")`, `PartyJoin_Open()` y `startLogin()`). `auth` tambien se asegura antes de `Auth_Open("onboarding")` en `init`.
- `profiles` usa un `Group` oculto de marcador para que `Settings.brs:1174` (`m.profiles.visible`) no falle cuando el selector aun no se ha creado o ya se desmonto; `Profile_Ensure` lo sustituye por el `ProfilePicker` real en `showProfiles()`.
- `pinPad` se asegura en `Pin_Open()` y en `Live_Ensure()` (necesario para `Live_PinAsk`/`Live_PinEntered` de `LiveUi.brs`); al salir de Live o cerrar PIN fuera de Live se reemplaza por marcador.
- `livePage` se crea al entrar a `live` (`Shell_ShowPage("live")` o `Live_Select` tras `onRowSelected`). Al salir se desmonta y se pone `invalid`; la proxima entrada crea una instancia fresca y vuelve a registrar `event -> onLiveEvent`. La logica de `Live_Setup` (nav.live, `remindTimer`, `reload`) se replica en `MainScene.init`/`Live_Ensure` sin duplicar observers del timer.
- `keyboard` se crea al entrar a `search`/`discover` y se destruye al salir (`Keyboard_Ensure`/`Keyboard_Unload`, conservando el borrador `m.searchDraft`). `MiniKeyboard` no existe en el repo, por lo que se mantiene el fallback al nodo nativo `Keyboard`.
- `trackAuth` se desmonta pero conserva su referencia (no se sustituye por marcador) porque `Settings.brs:1184-1185` (`TrackAuth_Hide`) escribe `visible` e `info` aunque este oculto; `TrackAuth_Ensure` lo vuelve a montar y llama `onMount`.
- `expanded`, `ambient` y `updatePrompt` solo los consume `MainScene`; se destruyen por completo al cerrarse y se crean de nuevo bajo demanda.

## 3. Inventario de `<Video>`

### Antes (v0.2.2 / integracion `c03e3a10`)

| XML | Nodo | Instancias al arranque |
|---|---|---|
| `components/views/Hero.xml:22` | `video` | 2 (Hero de `MainScene` + Hero embebido en `DetailsScreen`) |
| `components/views/DetailsScreen.xml:23` | `trailerVideo` | 1 |
| `components/views/ExpandedCard.xml:22` | `video` | 1 |
| `components/views/LiveScreen.xml:50` | `video` | 1 |
| `components/views/PlayerScreen.xml:47` | `video` | 1 |
| `components/views/TrailerPlayer.xml:13` | `video` | 1 |
| **Total** | | **7** |

### Despues (Fase 2C)

- **Declaraciones `<Video>` en XML:** 1 (`components/views/PlayerScreen.xml:47`).
- **Nodos `<Video>` instanciados al arranque:** **1** (`PlayerScreen`, oculto hasta reproducir).
- `Hero`, `DetailsScreen`, `ExpandedCard` y `TrailerPlayer` crean su `Video` dinamicamente solo al pedir un trailer y lo eliminan al terminar/cerrar/desmontar.
- `LiveScreen` crea su `Video` en `init` cuando la pantalla se instancia bajo demanda (no existe al arranque) y lo libera en `onUnmount`. Con la pantalla abierta pueden coexistir `PlayerScreen` (aun oculto) + `LiveScreen`; el paso a **0 `<Video>` al arranque** (PlayerScreen lazy) queda pendiente de revision de `Playback.brs` en integracion posterior, tal como indica la frontera 2B/2C.

## 4. `m.global`: campos retirados, condicionales y conservados

| Campo | Estado Fase 2C | Consumidores / notas |
|---|---|---|
| `focusCard` | **Retirado** de `MainScene` y `PosterItem` | No quedan referencias. La expansion usa `rowItemFocused`/`activeRows` (`MainScene.brs:2113`). |
| `expandShift`, `expandRow`, `expandIndex` | **Condicionales**: solo se agregan en `mid`/`high` (`MainScene.brs:123-127`); ausentes en `low` | `PosterItem`/`ExpandedCard` ya comprueban `hasField`. En `low` no se crea `ExpandedCard` ni observadores. |
| `gifCard`, `gifUrl` | **Condicionales**: solo se agregan si `perfProfile != low` (`:136-146`); ausentes en `low` | `PosterItem` y `Gif_*` comprueban `hasField`. |
| `uiAct` | **Compatibilidad**: campo conservado en `MainScene.brs:110`; escrituras eliminadas en las vistas permitidas y `PosterItem.noteAct` solo escribe si `diagUi=true` | Quedan **85** escritores directos en vistas fuera del encargo (`PlayerScreen.brs`, `PlayerExtras.brs`, `ListScreen.brs`, `ActionSheet.brs`, `NavRail.brs`, `LiveWatch.brs`, `DiscoverBar.brs`, `Avatar.brs`, `SourcesPanel.brs`, `StreamsScreen.brs`, `RecentSearches.brs`, `ReminderCard.brs`, `Toast.brs`). Retirar el campo sin tocar esos archivos romperia `setField`. `onUiWatch` ya no depende de el (solo lo agrega al log si existe y aplica `hasField`). |
| `perfProfile` | **Nuevo escalar** en `m.global` via `DP_Apply` | `low`/`mid`/`high`; lo consume `MainScene`/`PosterItem`/`StreamCard`/vistas. |
| `uiLang`, `i18n` | Conservados | `source/main.brs` sigue cargando un solo idioma. Tarjetas recicladas ya no copian `m.global.i18n` porque no incluyen `I18n.brs`. |
| `accent`, `clock24`, `sessionRev`-equivalentes (`stVer`, `stVerBig`), `activity`, `passStar`, `iptvGen`, `syncDirty`, `corners`, `storeIndexReady`, `storeFiles` | Conservados | Requeridos por scripts existentes (incluidos controladores prohibidos y compatibilidad 2B con `Store.brs`). |

No se agregaron diccionarios grandes ni escrituras frecuentes nuevas a `m.global`.

## 5. i18n

- `PosterItem.xml`, `StreamCard.xml`, `Hero.xml`, `ExpandedCard.xml` y `SettingsScreen.xml` dejaron de incluir `I18n.brs`: ninguna tarjeta reciclada ni esas vistas copian el diccionario de ~100 KB por VM.
- `PosterItem` y `StreamCard` ya recibian textos traducidos en su `ContentNode` (`title`, `kicker`, `subtitle`, `sname`, `sdesc`, `chips`, etc.).
- `L()` conserva su cache por VM para las vistas que si traducen (`LiveScreen`, `DetailsScreen`, `PlayerScreen`, `AuthScreen`, `RatePanel`, etc.) y los tests de `test_i18n.brs` siguen pasando.
- Pendiente estructural: mover el diccionario a un `I18nService` singleton con `callFunc` o particionar `locale/*.json` por namespace. No se hizo para no romper el contrato de tests ni tocar los ~20 controladores/componentes que llaman `L()`.

## 6. Verificacion ejecutada

Comandos en el worktree (`npm ci --ignore-scripts` + `npm run ci`):

| Gate | Resultado |
|---|---|
| `bsc` (`npm run lint`) | PASS, 0 errores |
| `npm run bs1140` | PASS, `BS1140 actuales: 0`, `Otros errores bsc: 0` |
| `locale/*.json` | PASS, 11 archivos, 1339 claves |
| IDs XML | PASS, 51 componentes, 443 usos, 0 colisiones |
| Grafo scripts | PASS, 51 XML, sin `Util.brs`, sin `BS1140` ignorado |
| Suites `brs-node --no-sg` | PASS, 8 suites, **778 verificaciones** (749 previas + 29 de `test_device_profile.brs`) |
| Paquete | PASS, `dist/nuvio-roku.zip` **1,579,860 bytes (1.51 MiB)**, 724 archivos, incluye `web/`; objetivo `<= 2.0 MiB` cumplido |
| `<Video>` en XML | 1 (`PlayerScreen.xml`), objetivo de arranque 1 cumplido |

## 7. Riesgos y humo pendiente en TV real

1. **Humo de arranque y perfil:** confirmar en la Roku TV objetivo el log `profile=low|mid|high` y que `GetChannelMemoryLimit()` reporte en KB (los umbrales `90/180 MB` se calibraron con esa unidad; si el firmware devuelve otra unidad, ajustar en Fase 4). Verificar que `low` no cree `expand*`/GIFs y que `mid`/`high` conserven expansion, trailers de Hero/ExpandedCard y GIFs.
2. **Lazy + foco:** abrir/cerrar Ajustes (incluido `closeSettings` por evento y por Back), Auth (onboarding y desde Ajustes), selector de perfiles, PIN de perfil, PIN de IPTV, Watch Party, panel de Party desde el reproductor, RatePanel, AmbientMode, UpdatePrompt, LiveScreen, busqueda (teclado) y Discover. Validar foco al volver, reentrada de Live tras salir (se recrea el nodo), texto conservado del buscador y que no aparezcan overlays vacios (todos los `Ensure` arrancan con `visible=false`).
3. **Trailers:** probar Hero trailer, trailer de Details (autoplay y boton), trailer de ExpandedCard y TrailerPlayer; confirmar que `Video` se crea, reproduce y se destruye sin error de `removeChild`/`unobserveField` en plena reproduccion. En TV real verificar que cerrar Details/Player libera el `Video`.
4. **Playback (2B):** como `Playback.brs` no se toco, hacer humo obligatorio de `m.player`, `m.playerVideo`, `m.details`, `m.list`, `m.streamsScreen`, `m.sheet` y `m.trailerPlayer` en todo el flujo Home -> Details -> fuentes -> Player -> siguiente episodio -> cerrar. Confirmar que `TrailerPlayer` existe cuando `openTrailer` lo usa (se asegura al mostrar `details`) y que `RatePanel` existe cuando `Rate_Open` lo usa.
5. **LiveScreen:** al entrar/salir varias veces validar que se liberan timers/tasks/video y que la reentrada recarga canales/EPG. **Riesgo conocido IPTV:** como `LiveScreen` ya no se instancia al inicio, la edicion `iptv` no inserta la fila "TV en vivo" del Home hasta visitar la pestana Live una vez (`Live_HomeRows`/`Live_HomeInsert` dependen de `m.livePage`). Si se requiere paridad inmediata en la edicion IPTV, habilitar una creacion temprana solo para esa edicion o separar aun mas `LiveScreen` en Fase 3.
6. **Placeholders y controladores prohibidos:** `Settings.brs`, `Auth.brs`, `Party.brs`, `Menus.brs`, `LiveUi.brs`, `RatingsUi.brs` siguen accediendo directo a campos de nodos lazy. Se mitigaron con `visible`/campos equivalentes en placeholders y `Ensure` antes de cada ruta conocida; cualquier ruta secundaria no cubierta puede requerir tocar esos controladores (fuera de la frontera 2C). Humo recomendado de `onSettingsEvent` con todas las filas, `Sync_Handle` con `m.profiles` oculto y `Party_Join` desde codigo.
7. **i18n:** confirmar cambio de idioma (p. ej. `en`/`pt`) y que Ajustes, Hero, ExpandedCard, PosterItem y StreamCard muestran textos traducidos (via `ContentNode`, `Settings_Model` o `L` en vistas que conservan I18n). No hay copia de `m.global.i18n` en tarjetas.
8. **`uiAct` residual:** 85 escritores en vistas no permitidas siguen llamando `m.global.setField("uiAct", ...)`; por eso el campo se conserva. Planificar en Fase 3 retirarlo junto con esas vistas y el diagnostico de stalls.

## 8. Pendientes explicitos para Neon/APi

- `PlayerScreen` lazy (0 `<Video>` al arranque): requiere revisar `Playback.brs` para no dejar `m.player`/`m.playerVideo` invalid al inicio; fuera de frontera 2C.
- Unificar/limpiar acceso directo de `LiveUi/Auth/Settings/Party/Menus/Pages/RatingsUi` a nodos lazy y retirar `m.global.uiAct` (85 escritores en vistas prohibidas + controladores).
- Reducir fan-in de `<script>` en `MainScene.xml` (sigue en 33 por dependencias actuales de `Playback`/controladores; el objetivo de Fase 3 `<= 12` no se logra sin refactor de controladores).
- `I18nService` singleton o particion por namespace para eliminar la copia de `m.global.i18n` en pantallas grandes que aun llaman `L()`.
- Evaluar `splash_min_time`/`ui_resolutions` de `manifest` y ejecutar la bateria de la Seccion 6 de `ARQUITECTURA_ROKU_LOWEND.md` en la TV fisica.
- Retirar los assets/duplicados no usados de `images/s/` y revisar `LiveWatch.brs`/`PlayerScreen.brs` para completar la salida de `uiAct` y la limpieza de observadores en codigo no permitido en 2C.
