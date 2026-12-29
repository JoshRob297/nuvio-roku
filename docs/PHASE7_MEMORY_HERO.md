# Fase 7: memory warning y texturas Hero 853x1204 en sesiones largas (item 28)

- **Fecha:** 2026-12-29
- **Rama:** `JoshRob297/perf-hero-memory` (worktree `/home/sistver/orca/workspaces/nuvio-roku/medusa`)
- **Base:** `97a8922f` (`JoshRob297/nuvio-roku-integration`, con 5A/5B/5C/6A/6B/5C-2/6C/6D/6E)
- **Commits:** `73f1582a` (clamp de texturas Hero/backdrops y resolucion de fondo), `938bed7b` (liberacion de arte oculto, caches y tareas), `6e93545c` (dejar terminar scrobble stop al cerrar player), documentacion en commits posteriores.
- **Alcance:** diagnostico, clamp de texturas grandes, limpieza de retenciones en cierre de Details/Player y en `onMemWarning`, pruebas `brs-node`. Sin TV fisica, sin instalacion, sin push/PR.

## 1. Evidencia real (JVC SI32RF, build 5A+5B, 2 h 31 min)

Copia local en `/tmp/opencode/roku-long-before-6e.log` (sin modificar `pve:/tmp/roku-long.log`):

- Arranque `10:04:19` (linea 144): `profile=low detected=low override=auto ... mem=146672KB limitKb=277504 availKb=147108 used=9%`.
- `12:09:43-44` (lineas 231-234):
  `sdkl [sg.scene.bitmap.big] Warning! Loaded texture (853 x 1204) larger than the UI resolution (1280 x 720) - Hero/Poster: cachefs:/p/5b8ca0978484385be4e0b2751357645e.img`
  `... - Hero/Poster:backdrop cachefs:/p/5b8ca0978484385be4e0b2751357645e.img` (x2 cada uno).
- `12:10:41` (lineas 248-249), justo tras iniciar Gumball:
  `memory warning mem=50872KB`
  `memory released mem=49464KB profile=low` (solo libero 1.4 MB).
- `slow PlayerScreen.Ex_OnSecond 813/668/650/645/641ms` al primer tick tras cargar episodio/subs; `slow write reg_library_n3 1665ms` una vez.

## 2. Causa raiz (citas sobre el codigo previo, base 97a8922f)

### 2.1 Por que `cachefs:/p/...img` de 853x1204 llega a `Hero/Poster:backdrop`

1. `PosterCacheTask` descarga `HDPosterUrl` (poster vertical) a `cachefs:/p/<md5>.img` y renombra el archivo original sin reescalado (`PosterCacheTask.brs:47-123`); el indice/poda solo limita cantidad y edad (`:144-202`).
2. `Poster_Localize` reemplaza `item.HDPosterUrl` por la ruta `cachefs:/p/...` y guarda la URL original en `item.remote` (`MainScene.brs:1241-1250`).
3. `heroData()` tomaba `background = item.background`; si estaba vacio hacia `background = item.HDPosterUrl` (ya localizado a cachefs). `Img_Sized()` solo reescribe URLs de `image.tmdb.org/t/p/` (`UtilPure.brs:43-54`), por lo que la ruta `cachefs:` pasaba intacta al Hero.
4. El Hero asigna ese `background` como `uri` de dos `Poster`: `backdrop` (`Hero.xml:22`) y `bgNext` creado dinamicamente sin `id` (`Hero.brs:22-30`), de ahi los dos nombres del warning: `Hero/Poster:` (bgNext) y `Hero/Poster:backdrop`. `DetailsScreen` tiene su propio `Hero` (`DetailsScreen.xml:18`) alimentado por el mismo `heroData`, explicando las 4 lineas.
5. Aunque ambos nodos declaraban `loadWidth=1280 loadHeight=720 loadDisplayMode="scaleToZoom"`, Roku decodifico la textura a **853x1204** (nativa). Con `scaleToZoom` y un ancho de carga (1280) mayor que el ancho fuente (853), el escalado de carga no acoto las dos dimensiones; el modo documentado para limitar la textura decodificada por ambos ejes es `loadDisplayMode="limitSize"` con `loadWidth/loadHeight` maximos.

### 2.2 Por que el memory warning libera solo 1.4 MB y que retiene memoria

`onMemWarning()` previo ya limpiaba `m.metaCache`, `m.logoCache`, `m.posterMap`, `m.posterOrder`, GIF y `expanded` (presupuestos 80/300/160 en `DeviceProfile.brs:135-168`). Esos contenedores AA eran pequenos (~1.4 MB), por lo que el resto del consumo (~97 MB de caida de `availKb`: 147108 -> 50872) era memoria nativa/texturas y nodos retenidos:

- **DetailsScreen residente:** `MainScene.xml:146` instancia `DetailsScreen` al arranque; `closeDetails()` solo hacia `visible=false` y limpiaba `trailer` (base `Playback.brs:215-228`), sin `onUnmount` ni `Details_Reset`. Quedaban vivos el Hero fullscreen (background/logo/bgNext) y los hijos de `m.lower` (posters de temporadas, hasta ~20 thumbnails 448x252 por temporada, reparto, botones) y `epOpts`.
- **Hero de Home:** `bgNext` mantiene una segunda textura de fondo; `Hero.onPreload` precargaba `w1280`/`w500` fijos mientras el perfil `low` renderizaba `w780`/`w342` (`heroData` usa `DP_ImageSize`), generando descargas/cachefs redundantes y texturas que no se liberaban al tapar Home con Details/Player; `onMemWarning` no tocaba los URIs del Hero.
- **Pantallas ocultas permanentes:** `ListScreen` y `StreamsScreen` se instancian al arranque (`MainScene.xml:147-148`); `showPage()` solo cambia `visible` (`Pages.brs:1-50`) y `closeStreams()` solo `visible=false` (base `Playback.brs:1215-1221`), reteniendo `bg`, `logo`, `poster`, grid y chips. `searchRows`, `discoverRows`, `libraryRows` conservan contenido al salir de su pagina.
- **Player/tareas:** `Player_Unload` solo desobservaba `position/state`, hacia `STOP` y `Router_Detach` (base `Playback.brs:82-107`); no cancelaba `ProbeTask`, `m.extrasTasks` (PlayerDataTask creadas en `Extras_Run`), `m.prefetch.task`, `m.scrobbleTask` ni `m.stallTimer`. `PlayerScreen.onUnmount` no desobservaba timers/`loadLogo`/`panel`/`focusedChild` ni limpiaba hijos de `videoHost`; `PlayerExtras.Ex_Reset` hacia `m.subTask = invalid` sin `STOP/unobserve`.
- **Backdrops con `scaleToZoom`:** `ExpandedCard` art, `DetailsScreen` arte de opciones, `PlayerScreen` (`postBg/loadBg/pauseBg/stillBg`), `AmbientMode`, `StreamsScreen`/`ListScreen` y logos sin `loadWidth` (`StreamsScreen` logo, `ListScreen` poster, `AmbientMode` logo) podian decodificar a resolucion nativa, replicando el warning/VRAM en otros titulos.
- **Sobre `Ex_OnSecond` y `reg_library_n3`:** en la base actual `Ex_OnSecond_Run()` (`PlayerExtras.brs:260-279`) ya es ligero (solo stats visible, cuenta next/still y auto-oculta skip); los 641-813 ms del primer tick coinciden con el arranque de episodio/subs/capitulos y presion de GC/render, no con trabajo evitable en la funcion. `slow write reg_library_n3` proviene de `St_WriteFileRun` en Task (`Perf_Log("write " + name)`) y no bloquea el Render Thread; se deja documentado, no se cambio Store.

## 3. Cambios aplicados

### 3.1 Clamp de texturas y resolucion de fondo (commit `73f1582a`)

- **Helpers puros nuevos en `UtilPure.brs:57-165`:**
  - `Art_HeroDims(profile, ui)`: tope de textura para arte de Hero/backdrop segun UI y perfil:
    `low`: 960x540 max (854x480 si UI `sd`); `mid`: 1280x720 max; `high`: hasta UI `fhd`/`4k` 1920x1080, capado a la UI real (`hd` -> 1280x720).
  - `Art_ImageSize(kind, profile)`: paridad con `DP_ImageSize` (`low` w342/w780, mid/high w500/w1280) para que Hero renderice y precargue la misma URL.
  - `Art_IsLocal`, `Art_Uncache`, `Art_HeroBg`: el fondo del Hero nunca usa `cachefs:`/`tmp:/`; prefiere `item.background`/`meta.background`, luego `Img_Background(imdb)` para `tt*`, luego `item.remote` original, y por ultimo el poster remoto.
  - `Art_ClampNode(node, w, h)`: aplica `loadDisplayMode="limitSize"`, `loadWidth`, `loadHeight` antes de asignar `uri`.
- **Hero (`Hero.xml:22`, `Hero.brs:22-30,170-240,379-404`):**
  - `backdrop` y `bgNext` clampeados con `Art_HeroDims`/`Art_ClampNode` (`limitSize`), en vez de `scaleToZoom` 1280x720.
  - `render()` y `onPreload()` usan `Art_ImageSize` segun perfil (coinciden con `heroData`).
  - `Hero_Release` (exportada en `Hero.xml`) libera URIs de backdrop/bgNext/logo, `m.local`, `m.pending`, timers y `cacheJobs`.
- **`MainScene.heroData()` (`MainScene.brs:1954-1962`):** construye el fondo con `Art_HeroBg`; si `item.background`/`meta.background` apuntan a cachefs los descarta, y para `tt*` sin fondo usa `Img_Background` en vez de cargar el poster vertical como backdrop.
- **Otros backdrops/artes grandes clampeados:**
  - `ExpandedCard.xml:19` + `ExpandedCard.brs:73-80` (`limitSize` + dims por perfil).
  - `DetailsScreen.brs:1078` (arte de opciones de episodio con `Art_HeroDims`/`Art_ClampNode`).
  - `PlayerScreen.xml:52,56,72,148` + `PlayerScreen.brs:35-36` y `PlayerExtras.brs:34,49` (`postBg/loadBg/pauseBg/stillBg` con `limitSize`).
  - `StreamsScreen.xml` (`bg` limitSize, `logo` con `loadWidth/loadHeight`), `ListScreen.xml` (`backdrop` limitSize, `poster` con `loadWidth/loadHeight`), `AmbientMode.xml` (`art`/`pre` limitSize, `logo` con `loadWidth/loadHeight`).
- **Pruebas:** `tests/test_phase7.brs` (50 verificaciones puras de `Art_HeroDims`, `Art_ImageSize`, `Art_IsLocal`, `Art_Uncache`, `Art_HeroBg`, `Art_ProfileOf`), registrada en `tests/run.js`.

### 3.2 Liberacion de retenciones y `onMemWarning` real (commit `938bed7b`)

- **`MainScene.onMemWarning()` (`MainScene.brs:2093-2160`) y `Memory_TrimHidden()` (`:788-822`):**
  - Cancela/desobserva `heroTask`, `logoTask`, `prefetchTask`, `cardTask`; detiene `heroTimer`, `expandTimer`, `searchTimer`; limpia `prefetchQueue` y `hero.preload`.
  - Libera caches AA ya existentes (`metaCache`, `logoCache`, `posterMap`, `posterOrder`), GIF/expanded y `Shell_CleanupHidden`.
  - `Memory_TrimHidden()` purga arte oculto: `Details_Reset` si Details no visible, `StreamsScreen.Purge()` si streams cerrado, `ListScreen.config={}` si oculto, contenido de `searchRows/discoverRows/libraryRows` fuera de su pagina, `Hero_Release` si Home esta tapado/pagina distinta, y `Player_ArtPurge()` en Player activo.
  - `Hero_RestoreIfNeeded()` (`:824-834`) se llama al final de `focusCurrent()`: al volver a Home desde Player/Details reasigna `m.hero.data` con el fondo remoto clampeado.
  - `Profile_TrimMemory()` tambien invoca `Memory_TrimHidden()` (recorte proactivo con cooldown 15 s).
- **Details/Playback (`Playback.brs`):**
  - `Details_TasksStop()` (`:291-326`) desobserva y detiene `metaTask`, `commentTask`, `trailerTask`; se usa en `openDetails`, `closeDetails`.
  - `closeDetails()` (`:328-368`) ahora llama `Details_Reset` y limpia campos pesados de `m.ctx` (`seasons`, `pool`, `streams`, `subs`, `tried`, `attempts`, `subsIds`, `meta`, `episodeMeta`, `trailer`, `playingStream`, `metrics`) y `extrasData`.
  - `DetailsScreen.Details_Reset()` (`DetailsScreen.brs:75-107`, exportada en `DetailsScreen.xml`) detiene trailer, limpia `lower/buttonRow/epOpts`, listas y nodos, invalida `data/extra/buttons/status/trailer` y llama `Hero_Release`.
  - `Player_Unload()` (`Playback.brs:126-211`) ahora detiene `streamTask`, `subtitleTask`, `probeTask`, `extrasTasks`, `prefetch`, `stallTimer` y `scrobbleTask`, limpia campos pesados del nodo (`info`, `sources`, `sourceCards`, `extraSubs`, `segments`, `parental`, `recs`, `nextInfo`, `logo`), llama `Player_ArtPurge` y `Router_Detach`. Helpers `StopProbeTask` (`:82`), `StopExtrasTasks` (`:96`), `StopPrefetchTask` (`:114`).
  - `closePlayer_Run()` y `openDetails()` cancelan las mismas tareas; `fetchStreams()` detiene un prefetch no reutilizado; `Extras_Start()` detiene tareas de la generacion anterior; `scrobble()` detiene la tarea previa; `closeStreams()` (`:1355-1370`) purga `StreamsScreen`.
- **PlayerScreen/PlayerExtras:**
  - `Player_ArtPurge()` (`PlayerScreen.brs:1919-1946`, exportada en `PlayerScreen.xml`) limpia URIs de posters pesados solo cuando su contenedor esta oculto (`loadBg`, `pauseBg`, `postBg`, `stillBg`, logos, `nextThumb`), elimina `srcPanel` oculto y vacia `epPanel` oculto.
  - `onUnmount()` (`PlayerScreen.brs:1948-2030`) desobserva simetricamente timers (`hide/pause/seek/clock/buf/hold/ex/post/subSync/parental`), `loadLogo`, `logo`, `pauseLogo`, `postLogo`, `stillLogo`, `panel.chosen/closed`, `top.focusedChild`, y campos del `Video`; detiene tareas `Ex_StopChapters/AutoSync/Embedded/SubTask`, limpia `videoHost` y llama `Player_ArtPurge`.
  - `Ex_StopSubTask()` (`PlayerExtras.brs:91-104`) desobserva y detiene `m.subTask`; se usa en `Ex_Reset()` (`:105-190`) y `onUnmount`.
- **Pantallas:** `StreamsScreen.Purge()` (`StreamsScreen.brs:56-72`, exportada en `StreamsScreen.xml`) limpia `bg`, `logo`, grid, chips y `resumeRow`; `ListScreen.render()` (`ListScreen.brs:18-42`) limpia `poster.uri` cuando no hay poster.

## 4. Limites y riesgos

1. **Sin prueba en TV fisica:** el clamp `limitSize` se apoya en la documentacion Roku; en la JVC 720p el perfil `low` decodifica fondos a <=960x540 (y logos `w342`) y puede verse leve suavidad al escalar a 1360x765/1920x1080; en `mid/high` los topes suben a 1280x720/1920x1080. Validar visualmente Hero, ExpandedCard y fondos de Player.
2. **`limitSize` y aspect ratio:** el arte de fondo se asume 16:9 en nodos 16:9 (Hero backdrop/bgNext, Player backgrounds, opts art). Un poster vertical remoto que aun caiga como fondo de Hero (solo items sin `background`, sin `meta.background` y no `tt*`) se mostrara estirado en vez de recortado; el caso `tt*` ya usa `Img_Background` 16:9. Si molesta en TV, para ese fallback se puede preferir un placeholder en vez del poster.
3. **Purga en warning:** durante un `memory warning` con Player activo, `Player_ArtPurge` vacia fondos ocultos (`pauseBg`, `postBg`, `stillBg`, `loadBg` segun visibilidad); si el usuario pausa/termina el episodio despues del warning, esas pantallas pueden verse sin imagen de fondo hasta el siguiente episodio (el reproductor y textos siguen funcionando). Es intencional para liberar VRAM en emergencia.
4. **Home y search/discover/library:** `Memory_TrimHidden` conserva `homeRows` (Home cache) y solo limpia paginas ocultas; volver a Search/Discover/Library tras un warning puede requerir reescribir/rebuscar porque se descarto su contenido en RAM.
5. **Tareas detenidas:** las Task canceladas (`MetaTask`, `LogoTask`, `PlayerDataTask`, `ProbeTask`, `TrailerTask`) pueden tardar en responder `STOP`; sus observers se desregistran antes y sus callbacks verificar `m.*Task = invalid`/`isSameNode`, por lo que eventos tardios se ignoran. No se agregan campos `cancel` nuevos a tareas que no lo tenian para no tocar sus contratos XML.
6. **`Ex_OnSecond`:** no se modifico porque el cuerpo actual es minimo; si en TV siguen los `slow PlayerScreen.Ex_OnSecond` de 600-800 ms en el primer tick, medir con el clamp de texturas aplicado y revisar carga simultanea de subs/capitulos (no atribuible a la funcion en si).
7. **`reg_library_n3`:** `slow write reg_library_n3 1665ms` es escritura de Task/Store (`St_WriteFileRun`), fuera del Render Thread; no se cambio en esta fase.

## 5. Verificacion local (CI exacta)

Comando: `unset NUVIO_CONFIG_FILE; npm run ci` en `JoshRob297/perf-hero-memory` (tras commits `73f1582a`/`938bed7b`):

- `bsc --project bsconfig.json`: 0 errores, 27 advertencias BSLINT preexistentes (0 nuevas).
- `bs1140`: `BS1140 actuales: 0 (baseline/deuda inicial: 0)`, `Otros errores bsc: 0`, `Gate BS1140 OK (0 errores)`.
- `bslint`: 0 errores, 27 advertencias BSLINT preexistentes (54 sumando bsc + bslint, 0 nuevas).
- Estaticos:
  - `locale`: 11 archivos, 1395 claves consistentes con `en.json`.
  - `ids XML`: 54 componentes, 445 usos, 0 colisiones.
  - `grafo scripts`: 54 XML, `UtilPure` sin dependencias, `UtilApp` con I18n+UtilPure, sin BS1140 ignorado.
  - `fase 3A estatico`: 0 `<Video>` XML, 0 `uiAct`, 0 `Flush` fuera de `Store.brs`.
  - `fase 3B estatico`: `MainScene.xml` 16 scripts (<=16), 0 `storeFiles`/`storeIndexReady`, i18n particionado.
  - `empaquetado`: `1421088` bytes (1.36 MiB) < 4 MiB, overlay `Config.brs` OK.
- Suites `brs-node --no-sg`: **26 suites, 1997 verificaciones**, 0 fallos; `test_phase7.brs`: **50 verificaciones**, `test_phase6e.brs`: 117, `test_device_profile.brs`: 113.

## 6. Checklist de validacion en TV (JVC SI32RF 720p, Roku OS 16.0.4)

1. Instalar el zip de la rama (via APi/owner, no desde este worker) y abrir telnet `:8085`.
2. Confirmar arranque: `profile=low detected=low override=auto ... availKb=...`; anotar `Dbg_Mem()` inicial (`start ... availKb` y `Diagnostico > Memoria libre`).
3. **Sesion larga:** navegar Home (varias filas y titulos), abrir/cerrar Details 5+ veces, reproducir 10+ episodios (o 2-3 series), abrir/cerrar player, abrir listas de subtitulos, volver a Home entre episodios.
4. Buscar en log `sg.scene.bitmap.big`: **0 lineas** (antes 4 con `Hero/Poster` y `Hero/Poster:backdrop` de 853x1204).
5. Buscar en log `memory warning`: **0 lineas** esperadas; si aparece, verificar `memory released` con una caida de `mem=` mayor que los ~1.4 MB previos (por liberacion de `Hero_Release`/`Details_Reset`/`StreamsScreen.Purge`/`Player_ArtPurge`) y que la UI siga navegable.
6. Medir `Dbg_Mem()`/`Diagnostico Memoria libre` al inicio, tras 5 cierres de Details, tras 10+ episodios y al volver a Home; comparar con la base (146 MB inicial -> 50 MB en warning tras 2 h 31 min).
7. Revisar visualmente en `low`: Hero backdrop/bgNext sin bandas ni arte deformado; en titles con `tt*` sin background debe cargar `images.metahub.space/background/medium/<id>/img`; ExpandedCard/Player pause/post/still/streams/list sin arte distorsionado.
8. Probar `memory warning` forzado (debug `scene.memWarning = true` o presion de memoria) con Player activo y con Details abierto/cerrado: confirmar que no hay crash, que al cerrar Player/Details el Hero de Home reaparece (`Hero_RestoreIfNeeded`) y que Home sigue respondiendo sin recargar todo.
9. Verificar que no aparecen `slow PlayerScreen.Ex_OnSecond` de forma sostenida tras el primer tick; si siguen, registrar tiempos y acompanar con `availKb` del mismo instante.
10. Regresion funcional 5A-6E: autoSync de subtitulos, capitulos/panel, subs embebidos, track prefs, still-watching 60 s, skip de intro, Home cache/Continue Watching, cambio de perfil; confirmar que no hay regression de reproduccion ni de foco.
