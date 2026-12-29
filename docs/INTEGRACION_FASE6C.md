# Integracion Fase 6C (`feat-track-prefs`) sobre `JoshRob297/nuvio-roku-integration`

- **Fecha:** 2026-12-29
- **Rama:** `JoshRob297/feat-track-prefs` (worktree Orca `/home/sistver/orca/workspaces/nuvio-roku/gudgeon`)
- **Base:** `JoshRob297/nuvio-roku-integration` en `b730c0df`
- **Documento tecnico:** `docs/PHASE6C_TRACK_PREFS.md`

---

## 1. Resumen de entrega

Se implemento la paridad ligera con `TrackPreferencesStore` de NuvioTVSmart para recordar por perfil y por titulo la ultima eleccion manual de audio y subtitulo:

- **Funciones puras** en `components/UtilPure.brs` (`Tp_*`): clave de video (`Tp_VideoKey`), captura/normalizacion de audio y subtitulo, matching por idioma/nombre/codec/canales/URL/indice con fallback acotado, decisiones de restauracion (`Tp_AudioRestoreAction`, `Tp_SubRestoreAction`), saneamiento, poda LRU/FIFO de 300 entradas por perfil y serializacion JSON.
- **Persistencia por perfil** en `components/Store.brs`: archivo JSON `trackprefs_<pid>` con `St_ReadFile`/`St_WriteFile`, `St_TrackPrefsKey`, `St_TrackPrefsMap`, `St_TrackPref`, `St_SaveTrackPref`, `St_ForgetTrackPref`; `trackprefs_` agregado a `St_HotFile` (escritura encolada en `StoreWriteTask`) y limpieza en `St_DeleteProfile`.
- **Reproductor** (`components/views/PlayerScreen.brs/.xml`, `PlayerExtras.brs`, `Playback.brs`): carga de preferencias en `showPlayer` via `Player_TrackKey`, entrega en `info.subPref/audioPref/videoKey`; restauracion diferida una sola vez de audio y subtitulo (off, interno, externo) respetando manual vs auto, `forcedSubs`, idioma preferido, AutoSync, toggle `embeddedOwnRender` y fallbacks 6A/6B/5C; captura de selecciones manuales; evento dedicado `PlayerScreen.trackPref` observado por `Playback.onPlayerTrackPref` para no chocar con `event`/`subDelay`; fila "Olvidar preferencias de este título" en el panel de Subtitulos; `extraSubsLoaded` para esperar la lista externa sin bucles.
- **i18n:** 1 clave nueva (`Olvidar preferencias de este título`) en los 11 locales y en `assets/i18n_partitions.json` (`PlayerScreen`).
- **Pruebas:** nueva suite `tests/test_track_prefs.brs` (145 verificaciones) y registro en `tests/run.js`.
- **Docs:** `docs/PHASE6C_TRACK_PREFS.md` (arquitectura, modelo de datos, matching, captura/restauracion, logs, riesgos, checklist TV) y este documento.

**Sin cambios prohibidos:** no se toco TV fisica, no se instalo nada, no hay push/PR; sin `<Video>` nuevos; `MainScene.xml` conserva 16 scripts; sin `uiAct`; sin `Flush()` fuera de `Store.brs`; sin red nueva; la URL con token solo se guarda en el JSON local del perfil y nunca se registra en logs.

---

## 2. Revision de riesgos

| Riesgo | Mitigacion en 6C |
|---|---|
| Pisar el delay 5B (`subdelay_<pid>`) | Archivo separado `trackprefs_<pid>`; guardado por campo dedicado `PlayerScreen.trackPref` observado aparte de `event` (`subDelay` sigue por `event`); sin campos de delay en la preferencia; test explicito de helpers 5B y clave distinta. |
| Restauracion pisa una eleccion manual durante la carga | Flags `userSubChosen`/`userAudioChosen` + `subPrefDone`/`audioRestoreDone`; `Tp_SubRestoreAction`/`Tp_AudioRestoreAction` devuelven `skip` conmanual; las rutas manuales guardan la nueva preferencia y marcan flags antes de seleccionar; la restauracion espera pistas/lista y corre una vez por apertura. |
| Subtitulos apagados reaparecen por `forcedSubs`/idioma | `off` se aplica antes de la logica automatica, marca `subsMatchedPref/Primary` y `subPrefDone`; `onExtraSubs` no reaplica; test `off` persistente. |
| Auto pisa manual en persistencia | Captura solo en rutas manuales; `Tp_SetPref` ignora `manual=false` y `St_SaveTrackPref` exige `manual=true`; test de auto ignorado y timestamp intacto. |
| Bucle o reintento infinito si la pista ya no existe | `missing`/`ambiguous` -> fallback `auto` una vez (`subPrefDone=true`); `ambiguous` no aplica pista dudosa; externo espera `extraSubsLoaded` solo hasta que termina `SubtitleTask`; indice solo desempata/fallback cuando es inequivoco. |
| Perfiles y datos acotados | Archivo `trackprefs_<pid>` por perfil; tope 300 videos con poda por `updatedAt`; `St_DeleteProfile` limpia el archivo; pure maps independientes probados. |
| Privacidad de URL con token | URL completa solo en JSON local (necesaria para recargar); logs nuevos solo con `kind/type/reason/index`; sin URL en logs; `Tp_Serialize` conserva token en storage y test lo verifica sin exponerlo en consola. |
| Toggle `embeddedOwnRender`/AutoSync 5C-2 | Se guarda `embMode` como pista de politica, pero al restaurar se llama al `Ex_SubSelect` existente que reevalua toggle, politica bitmap/HLS/Range y AutoSync; no se agregan rutas de red ni render nuevo. |
| IO/rede en Render Thread | `PlayerScreen` no llama a Store ni hace IO; matching puro en memoria. `Playback.showPlayer` lee el JSON local una vez con el patron existente `St_ReadFile` (`St_SubDelay`/`St_Pref`); escrituras por cola async `StoreWriteTask` al ser `trackprefs_` hot file. |
| Scripts/XML/i18n | `UtilPure.brs` ya estaba incluido en todos los scopes (sin scripts nuevos); `MainScene.xml` sigue con 16 scripts; solo 2 campos nuevos en `PlayerScreen.xml` (sin nodos); 1 clave en 11 locales + particion `PlayerScreen`; static gate 3B verde. |
| Limpieza de UI/estado | `onUnmount` conserva limpieza de observers/tasks; `trackPref` se desobserva en `Player_Unload`; no hay timers nuevos; fila de olvido solo visible si hay preferencia. |

---

## 3. Archivos modificados/nuevos

| Archivo | Cambio |
|---|---|
| `components/UtilPure.brs` | Seccion pura `Tp_*` (Fase 6C), sin dependencias de I18n/Store/UI. |
| `components/Store.brs` | `trackprefs_` hot; `St_TrackPrefsKey/Map`, `St_TrackPref`, `St_SaveTrackPref`, `St_ForgetTrackPref`; limpieza al borrar perfil. |
| `components/Playback.brs` | `Player_TrackKey`, `showPlayer` carga `subPref/audioPref/videoKey` y `extraSubsLoaded`; observer `trackPref` -> `onPlayerTrackPref`; marcado de `extraSubsLoaded` en `onSubsLoaded`/`Subs_ForStream`. |
| `components/views/PlayerScreen.brs` | Restauracion diferida audio/subtitulo, captura manual, olvido, `onExtraSubsLoaded`, reintento al iniciar reproduccion, helpers de eventos. |
| `components/views/PlayerScreen.xml` | Campos `extraSubsLoaded` y `trackPref`. |
| `components/views/PlayerExtras.brs` | `Ex_SubPrefEmbMode` (politica 5C-2 para guardar `embMode`, sin lanzar Task). |
| `locale/*.json` (11) | Clave `Olvidar preferencias de este título` traducida. |
| `assets/i18n_partitions.json` | Clave agregada a la particion `PlayerScreen`. |
| `tests/test_track_prefs.brs` | Suite nueva 145 verificaciones. |
| `tests/run.js` | Registro de `test_track_prefs.brs`. |
| `docs/PHASE6C_TRACK_PREFS.md`, `docs/INTEGRACION_FASE6C.md` | Documentacion tecnica e integracion. |

---

## 4. Validacion local (CI) e integracion final

- **Merge Fase 6C (`--no-ff`):** `ee46da56` (`JoshRob297/feat-track-prefs` en `4cf05e78` sobre `b730c0df`; 0 conflictos).
- **Docs Fase 6D (cherry-pick de `967c3238`):** `65d09492` (`docs/PHASE6D_EPISODE_MAPPING.md` y `docs/INTEGRACION_FASE6D.md`; 0 conflictos).
- **Endurecimiento lead de integracion (`fix(integration)`):**
  - `components/UtilPure.brs`: en `Tp_ScoreExternalSub` se cerro el falso positivo cuando faltaba `name` en un solo lado (exige coincidencia exacta de `name` si no coincide URL ni URL base), se corrigio la prioridad `url` (1000) > `url_base` (800, +50 si tambien coincide `name`) > `name` (600), y se protegieron endpoints con query params (`/download?id=...`) validando idioma y `name` en `url_base`; en `Tp_MatchAudio` se actualiza `bestTrack` al desempatar por indice; en `Tp_SubRestoreAction` se propaga `res.reason` (p. ej. `ambiguous`) en `fallback`.
  - `components/Playback.brs`: en `onSubsLoaded` se marca `extraSubsLoaded = true` solo cuando termina la tarea activa (`held`), evitando marcarlo prematuramente por una tarea vieja mientras `Subs_ForStream` sigue corriendo.
  - `components/views/PlayerScreen.brs`: `internalReady` usa `Bool_Of(m.started, false) or (type(allInternal) = "roArray" and allInternal.Count() > 0)` para no bloquear fallback si `availableSubtitleTracks` queda `invalid` tras iniciar; `Player_ManualAudio` asigna `m.video.audioTrack = trackId` sin omitirlo si difiere de `currentAudioTrack`; `applyAudioPreference` registra `reason=unplayable` cuando la pista restaurada no es decodable.
  - `tests/test_track_prefs.brs`: +7 verificaciones de regresion (152 en total) cubriendo los casos anteriores.

### CI completo (`unset NUVIO_CONFIG_FILE; npm run ci`)

- `bsc`: 0 errores, 27 advertencias BSLINT preexistentes.
- `bs1140`: `Gate BS1140 OK (0 errores)`.
- `bslint`: 0 errores, 27 advertencias BSLINT preexistentes (54 sumando `bsc` + `bslint`; 0 warnings nuevos en archivos tocados).
- Estaticos:
  - `locale`: 11 archivos, 1,395 claves consistentes con `en.json`.
  - `ids XML`: 54 componentes, 445 usos (0 colisiones).
  - `grafo scripts`: 54 XML, `UtilPure` sin dependencias, `UtilApp` con `I18n+UtilPure`, sin `BS1140` ignorado.
  - `fase 3A`: 0 `<Video>` XML, 0 `uiAct`, 0 `Flush` fuera de `Store.brs`.
  - `fase 3B`: `MainScene.xml` 16 scripts (<=16), 0 `storeFiles`/`storeIndexReady`, i18n particionado.
  - `empaquetado` (repo sin secretos): 1,416,835 bytes (1.35 MiB) < 4 MiB, 378 archivos, overlay `Config.brs` OK (478 bytes).
- Suites unitarias `brs-node --no-sg`: **24 suites, 1,830 verificaciones**, 0 fallos (`test_track_prefs.brs`: 152 verificaciones).

### Paquete local TV (`NUVIO_CONFIG_FILE=/home/sistver/.config/nuvio-roku/Config.brs npm run package:local`)

- **Ruta:** `dist/nuvio-roku.zip`
- **Archivos:** 378 (overlay `Config.brs` activo, 778 bytes)
- **Tamano:** `1417054` bytes (1.35 MiB)
- **SHA-256:** `ce08346bc0d4bd5b688308d4a682a3ab8a7c6243c62e6e8a5b90e324e0b4254e`
- **TV fisica:** no instalada ni tocada desde este worker (pendiente de instalacion por APi).

---

## 5. Riesgos residuales y limites

- Audio por `pipeTracks`/`altAudio` no se persiste (solo `availableAudioTracks`); ver `docs/PHASE6C_TRACK_PREFS.md` seccion 9.
- Backends sin `trackId` de addon dependen de URL/URL base/nombre/idioma; si cambian los tres a la vez, cae a fallback automatico.
- La lectura local del JSON de preferencias sigue el patron existente de `St_SubDelay`/`St_Pref`; no hay IO en `PlayerScreen` ni red adicional.
- Sin validacion en TV fisica desde este worker; el checklist de 10 pasos queda en `docs/PHASE6C_TRACK_PREFS.md` seccion 10.

## 6. Checklist resumida para validacion TV

1. Audio manual persistente por titulo y perfil.
2. Subtitulo interno persistente (con y sin `embeddedOwnRender`).
3. Subtitulo externo persistente por URL/nombre, sin token en logs.
4. `off` persistente aun con `forcedSubs`/idioma preferido.
5. Pista inexistente -> fallback automatico unico sin bucle.
6. Manual durante la carga gana y actualiza preferencia.
7. Olvidar preferencias desde panel de Subtitulos.
8. Aislamiento entre perfiles.
9. Delay 5B conservado tras guardar/restaurar preferencias.
10. Poda <=300 entradas, sin crashes ni regresiones de AutoSync/capitulos/5C-2.
