# Fase 6C: preferencias de audio y subtitulo por titulo y por perfil

- **Rama:** `JoshRob297/feat-track-prefs` (worktree Orca `gudgeon`), base `JoshRob297/nuvio-roku-integration` en `b730c0df` (Fases 5A/5B/5C/6A/6B/5C-2 integradas).
- **Alcance:** paridad ligera con `TrackPreferencesStore` de NuvioTVSmart adaptada al fork Roku: recuerda por perfil y por video la ultima eleccion manual de audio y de subtitulo (integrado, externo/addon o apagado) y la restaura al abrir el reproductor. Sin descargas nuevas, sin red adicional, sin `<Video>` nuevos, sin `Flush()` fuera de `Store.brs`, sin `uiAct`, `MainScene.xml` sigue con 16 scripts.
- **Referencia upstream (solo lectura):** `/tmp/opencode/nvts/js/data/local/trackPreferencesStore.js` (`audio_lang/name/track_id`, `sub_type=INTERNAL|ADDON|DISABLED`, `sub_lang/name/track_id/is_forced`, `sub_addon_id/url/name`, tope 500 entradas por perfil).

---

## 1. Clave de video

`Tp_VideoKey(kind, videoId, metaId, season, episode)` en `components/UtilPure.brs`:

| Caso | Formato |
|---|---|
| Pelicula | `movie|<videoId>` (o `movie|<metaId>` si `videoId` falta) |
| Serie/episodio con temporada/episodio validos | `series|<metaId>|<sN>|<eN>` (fallback a `videoId` si falta `metaId`) |
| Serie sin temporada/episodio | `series|<videoId o metaId>` |

`Playback.Player_TrackKey()` construye la misma clave con `m.ctx.kind`, `m.ctx.videoId`, `m.ctx.metaId`, `m.ctx.epSeason` y `m.ctx.epEpisode`; se envia en `player.info.videoKey` y en cada evento `trackPref`, de modo que guardar y restaurar usan exactamente el mismo identificador. No se modifica el `subDelay` de 5B, que sigue viviendo en `subdelay_<pid>.json` y usa `videoId` + `Sub_UrlKey(url)`.

---

## 2. Modelo de datos y almacenamiento

Archivo JSON por perfil: `trackprefs_<profileId>` via `St_ReadFile`/`St_WriteFile` (mismo mecanismo que `subdelay_<pid>`; **no** se usa `roRegistrySection`). `trackprefs_` se agrego a `St_HotFile`, por lo que las escrituras de UI se encolan en `StoreWriteTask` (sin `Flush()` ni escritura sincrona nueva). `St_DeleteProfile()` limpia `trackprefs_<pid>`.

```json
{
  "movie|tt123": {
    "updatedAt": 1767000000,
    "subtitle": {
      "type": "internal",
      "manual": true,
      "lang": "es",
      "name": "espanol",
      "codec": "srt",
      "index": 0,
      "embMode": "own",
      "forced": false,
      "sdh": false
    },
    "audio": {
      "manual": true,
      "lang": "es",
      "name": "espanol 5.1",
      "codec": "eac3",
      "channels": "5.1",
      "index": 1
    }
  },
  "series|tt999|s1|e2": {
    "updatedAt": 1767000100,
    "subtitle": {
      "type": "external",
      "manual": true,
      "url": "https://sub.example/a.srt?token=...",
      "lang": "es",
      "name": "release a",
      "addon": "addonx",
      "source": "addon",
      "codec": "srt",
      "index": 0
    }
  }
}
```

- **Subtitulo apagado:** `{type:"off", manual:true}`.
- **Subtitulo interno:** idioma normalizado, nombre/titulo normalizado (o `TrackName` si no hay titulo), codec/formato si existe, indice entre pistas internas como fallback y `embMode` (`own`/`native`) como pista de politica 5C-2. Al restaurar, `Ex_SubSelect` reevalua la politica con el toggle actual de `embeddedOwnRender` y con AutoSync existente; el modo guardado no fuerza nada si el toggle cambio.
- **Subtitulo externo/addon:** URL completa (sin fragmento `#`, conserva query/token porque se necesita para recargar), idioma, nombre/release, addon/provider, sourceType, codec e indice externo como desempate.
- **Audio:** idioma normalizado, nombre/titulo, codec detectado (mismos patrones que `Audio_Codec`), canales si existen (`Channels`/texto `5.1`, `stereo`, etc.), indice de pista.
- **Cota:** maximo 300 videos por perfil (`Tp_MaxEntries()`); al insertar/actualizar se refresca `updatedAt` y se elimina la entrada mas antigua (FIFO/LRU por timestamp, desempate lexico). Cada cambio de audio o subtitulo conserva el otro campo de la misma entrada.
- **Privacidad:** la URL del subtitulo se guarda solo en el JSON local del perfil; nunca se imprime en logs. Los logs nuevos (`track pref ...`) solo incluyen `kind`, `type`, `reason` e `index`, nunca URL, token ni nombre del archivo. `Tp_Serialize`/`Tp_Deserialize` se usan en pruebas y permiten round-trip con tokens.

### Funciones puras (`components/UtilPure.brs`, seccion `Tp_*`)

- Clave: `Tp_VideoKey`, `Tp_UrlBase`.
- Normalizacion/captura: `Tp_AudioPrefFromTrack`, `Tp_SubPrefInternal`, `Tp_SubPrefExternal`, `Tp_SubPrefFromSelected`, `Tp_NormalizeAudioPref`, `Tp_NormalizeSubPref`, `Tp_SubPrefOff`.
- Matching: `Tp_MatchAudio`, `Tp_MatchSubtitle`, `Tp_AudioRestoreAction`, `Tp_SubRestoreAction`.
- Persistencia pura: `Tp_GetPref`, `Tp_SetPref`, `Tp_ForgetPref`, `Tp_SanitizeMap`, `Tp_SanitizeEntry`, `Tp_Serialize`, `Tp_Deserialize`, `Tp_MaxEntries`.

---

## 3. Matching (prioridades)

### 3.1 Audio

1. El idioma guardado debe coincidir (normalizacion ISO2/ISO3/variantes de `Lang_Norm`/`Lang_MatchScore`); si no hay idioma guardado no se filtra.
2. Nombre/titulo normalizado exacto (case-insensitive, espacios colapsados) vale mas que codec; si ambos nombres existen y difieren, la pista se descarta para no elegir otra.
3. Codec y canales suman prioridad; si la metadata del candidato viene vacia se permite fallback por idioma.
4. Indice guardado solo desempata o actua cuando no hay atributos suficientes; si hay empate sin indice valido -> `ambiguous` (no se aplica) y se cae al comportamiento actual (`auto`).
5. `Tp_AudioRestoreAction`: `manualChosen`/`done` -> `skip`; sin preferencia -> `auto`; sin pistas -> `wait`; match -> `select`; ausente -> `auto`.

### 3.2 Subtitulos integrados

1. Solo candidatos `sourceType="internal"`.
2. Idioma + nombre/titulo + codec con las mismas reglas que audio; nombre distinto descarta; metadata vacia permite fallback por idioma.
3. Indice entre pistas internas como desempate inequivoco; empate sin indice -> `ambiguous`.
4. `internalReady` es falso mientras Roku aun no expone `availableSubtitleTracks` (invalid o array vacio antes de iniciar reproduccion); la restauracion espera sin marcar `subPrefDone`.

### 3.3 Subtitulos externos/addon

1. URL exacta (`Sub_UrlKey`: conserva query/token, quita fragmento) -> prioridad maxima.
2. Misma URL base sin query/fragmento (token renovado) -> siguiente.
3. Mismo nombre/release + idioma compatible -> siguiente (cubre cambio de host/firma con token nuevo).
4. Nombre distinto o idioma incompatible -> no match (`missing`); nunca cruza un externo con una pista interna.
5. `index` externo solo desempata empates; sin coincidencia y con `extraLoaded=true` -> fallback al comportamiento actual. Si `extraLoaded=false` -> `wait` acotado hasta que termine `SubtitleTask`.

---

## 4. Captura de eleccion manual

- **Audio:** `PlayerScreen.choosePanel("audio")` llama `Player_ManualAudio(trackId)`, que marca `userAudioChosen`, `audioApplied=true`, `audioRestoreDone=true`, aplica la pista, construye la preferencia con `Tp_AudioPrefFromTrack(track, index)` y la envia por el campo `PlayerScreen.trackPref` (`{op:"save", kind:"audio", videoKey, pref}`).
- **Subtitulo externo/interno:** las rutas manuales del panel (`subsLang` -> `track:` / `reload:` custom) llaman `Player_ManualSub(url)`; marca `userSubChosen`, `subPrefDone`, `subsApplied`, `subsMatchedPrimary`, guarda `Tp_SubPrefFromSelected(items, url, Ex_SubPrefEmbMode(url))` y luego ejecuta `Ex_SubSelect(url)`. En `reload:` no-custom se guarda la preferencia externa y despues se emite `subsReload` por el campo `event` existente (sin pisar `subDelay`).
- **Subtitulo apagado:** `subs` -> `off:` llama `Player_ManualSubOff()`; guarda `{type:"off", manual:true}` y llama `Ex_SubSelect("")`.
- **Automatico no pisa manual:** las selecciones automaticas por `subLang/subLang2/forcedSubs/audioLang` no emiten `trackPref`. Ademas `Tp_SetPref(..., manual=false)` y toda preferencia con `manual=false` se ignoran (no escriben ni refrescan timestamp). `St_SaveTrackPref` solo persiste con `manual=true`.
- **Persistencia sin colisiones de eventos:** se agrego el campo `PlayerScreen.trackPref` (`alwaysNotify=true`), observado en `Playback.Player_Ensure` -> `onPlayerTrackPref`, independiente del campo `event` usado por `subDelay/subsReload/...`. Por eso guardar una preferencia nunca pisa el `subDelay` de 5B.

---

## 5. Restauracion

- `Playback.showPlayer()` lee `St_TrackPrefsMap()` (archivo local del perfil activo), obtiene `subPref`/`audioPref` para `Player_TrackKey()` y los pasa en `player.info`.
- **Audio:** `applyAudioPreference()` (observer de `availableAudioTracks`) hace una sola pasada: si hay preferencia y `audioRestoreDone=false`, ejecuta `Tp_AudioRestoreAction`; si la pista existe y `Audio_Playable`, la aplica y termina; si no existe/no es decodable, cae al comportamiento actual (`audioLang/audioLang2` y correccion de pista actual). Una eleccion manual previa (`userAudioChosen`) gana y no se restaura nada.
- **Subtitulo:** `applySubtitlePreference_Run()` (observers de `availableSubtitleTracks`, `extraSubs`, `extraSubsLoaded` y reintento en `onState("playing")`) evalua `Tp_SubRestoreAction` antes de la logica automatica:
  - `off`: `Ex_SubSelect("")` una vez; marca `subsMatchedPref/Primary` para que `forcedSubs`/idioma preferido/`onExtraSubs` no lo re-activen.
  - `internal`: espera `internalReady` (pistas disponibles o reproduccion iniciada), busca la pista equivalente y llama `selectSubtitle(url)`.
  - `external`: si la lista ya tiene match lo selecciona; si aun no cargo la lista (`extraSubsLoaded=false`) espera; cuando `SubtitleTask` termina (`onSubsLoaded` marca `extraSubsLoaded=true` o `onExtraSubs` la actualiza) busca por URL/nombre/idioma; si no existe cae al comportamiento actual una sola vez (`subPrefDone=true`), sin bucles.
  - `manualChosen`/`done` -> `skip`; una accion manual durante la carga prevalece y actualiza la preferencia.
- **Flags por apertura:** `subPrefDone`, `audioRestoreDone`, `subsLoadedPending` se reinician en `init`/`onInfo`; la restauracion se difiere hasta que hay pistas/lista/estado de reproduccion, nunca se repite por tick ni por frame.
- **AutoSync/5C-2:** la seleccion restaurada llama al mismo `Ex_SubSelect` existente, por lo que respeta `autoSyncSubs`, `embeddedOwnRender`, politicas bitmap/HLS/DASH/Range y fallback nativo sin cambios. No se agregaron peticiones de red; solo lectura local de Store.

---

## 6. Olvido ligero

En el panel de Subtitulos (`openSubs`) aparece la fila `Olvidar preferencias de este título` solo si hay `subPref` o `audioPref` cargados. Al pulsarla se emite `trackPref = {op:"forget", videoKey}` -> `St_ForgetTrackPref(key, "")` borra la entrada completa del perfil; localmente se limpian `subPref/audioPref` y se marcan flags para que la restaure no vuelva a aplicarse en esta apertura. No se agrega UI pesada ni se toca Ajustes. i18n: 1 clave nueva en los 11 locales y en la particion `PlayerScreen`.

---

## 7. Logs acotados

- `track pref save kind=audio|subtitle type=...`
- `track pref forget`
- `track pref audio restore reason=<name|codec|lang|index> index=<n>`
- `track pref audio restore fallback=auto reason=...`
- `track pref sub restore type=off|internal|external reason=...`
- `track pref sub restore type=... fallback=auto reason=...`

Ningun log incluye URL, query, token, nombre de archivo ni headers. La URL con token solo existe en el JSON local `trackprefs_<pid>`.

---

## 8. Pruebas

Suite nueva `tests/test_track_prefs.brs` (145 verificaciones, registrada en `tests/run.js` con `core + Store.brs`), sin red ni IO real:

- `Tp_VideoKey`: pelicula, serie con temporada/episodio, alias `tv`, fallback sin temporada, vacios y no colision movie/series.
- Audio: captura desde pista Roku (idioma/nombre/codec/canales/indice), normalizacion de alias, misma pista, pista reordenada, cambio de idioma, pista inexistente, fallback por indice inequivoco, indice ambiguo, pista unica, sin pistas/sin preferencia, decision `select/auto/wait/skip`.
- Subtitulos: captura interna (con `embMode`), externa con URL y token, normalizacion `off`/alias, matching interno (misma pista, reordenado, cambio idioma, inexistente, indice inequivoco/ambiguo), matching externo (URL con token, token renovado por URL base, nombre+idioma, cambio idioma, release distinta, no cruza interno), decisiones (`off`, `select`, `fallback`, `wait` por `internalReady`/`extraLoaded`, `skip` manual/done).
- Persistencia pura: round-trip JSON con URL con token, saneamiento, poda por tope con eviccion del mas antiguo, refresh de timestamp, `manual=false` ignorado, manual reemplaza, olvido por kind y total, aislamiento de perfiles (`trackprefs_p1` vs `trackprefs_p2`, mapas independientes), `trackprefs_` como hot file, y 5B intacto (`St_SubDelayValue`/`St_SubDelayEntryKey`, sin campo delay en preferencia).

---

## 9. Riesgos y limites conocidos

- **Audio por pipe/alt:** las pistas de `pipeTracks`/`altAudio` no se persisten en esta fase (el cambio de audio de pipe reinicia el intento de reproduccion con otro indice); solo se guardan pistas de `availableAudioTracks`. Documentado como limite.
- **Subtitulos embebidos bitmap/ASS/SSA y fallback 5C-2:** la preferencia guarda la pista interna y su `embMode` de politica, pero al restaurar se reevalua la politica actual; si la pista cae a nativo o bitmap se comporta como hasta ahora. No se garantiza que una pista PGS/VobSub de un release distinto con el mismo nombre sea equivalente si Roku expone metadatos distintos.
- **Lista externa tardia:** la restauracion externa espera a que `SubtitleTask` termine (`extraSubsLoaded`). Si el addon/OpenSubtitles falla por red, la tarea igualemite resultado (vacio) y se aplica fallback una sola vez; si el nodo quedara colgado (fuera del alcance normal de Http/Task), el subtitulo preferido automatico podria no aplicarse hasta el siguiente evento de reproduccion.
- **Cambio de URL/token:** si el addon cambia host, release e idioma a la vez y no conserva la URL base, el match externo no encuentra la pista y cae al comportamiento actual; es la misma limitacion practica de no tener un `trackId` de addon en Roku.
- **Metadata localizada:** el nombre normalizado se guarda en minusculas y se compara exacto; si el mismo archivo cambia de titulo/descripcion entre sesiones y el idioma es ambiguo, puede caer a fallback en vez de arriesgar otra pista.
- **Rendimiento:** `Tp_*` son bucles acotados (pistas <= 48 subtitulos / audio del player, tope 300 videos) y archivo JSON pequeno; no hay red ni IO en `PlayerScreen`. La lectura del archivo se hace una vez en `showPlayer` siguiendo el patron de `St_SubDelay`/`St_Pref`; las escrituras van por la cola async de Store.
- **Copia de perfiles:** `Profile_CopySettings` no copia `trackprefs_<pid>` (las preferencias de pistas quedan aisladas por perfil, igual que `subdelay_<pid>`).

---

## 10. Checklist de prueba en TV (JVC SI32RF 720p, Roku OS 16.0.4, sin tocar TV desde este worker)

Con telnet `:8085` abierto para ver logs `track pref ...` / `sub ...`:

1. **Audio manual:** reproducir pelicula con varias pistas; abrir Audio y elegir una distinta a la preferida por ajustes. Salir y reabrir el mismo titulo: debe aplicarse la pista guardada (`track pref audio restore ...`). Confirmar que en Ajustes > Audio se mantienen los idiomas preferidos para titulos sin preferencia.
2. **Subtitulo interno manual:** activar `Subtitulos integrados con ajuste (experimental)` si se quiere probar `embMode=own`; elegir pista integrada en Subtitulos > idioma > pista. Salir y reabrir: `track pref sub restore type=internal ...`; confirmar que respeta AutoSync/toggle y no hay doble render ni peticion extra.
3. **Subtitulo externo manual:** elegir un SRT/VTT de addon/OpenSubtitles; salir y reabrir: debe seleccionarse por URL/nombre (`type=external`). Probar con URL que incluya `?token=` y confirmar que en telnet no aparece el token (solo `type=external`).
4. **Subtitulos apagados persistentes:** con `forcedSubs` y `subLang` configurados para activar subtitulos, apagar manualmente Subtitulos. Salir y reabrir: deben seguir apagados (`track pref sub restore type=off`), sin activarse forzados ni idioma preferido.
5. **Pista inexistente:** reproducir otra fuente/titulo con la misma clave pero sin la pista guardada; confirmar `fallback=auto reason=missing` y que se aplica el idioma preferido actual una sola vez, sin reintentos ni bucles.
6. **Manual gana a auto:** abrir un titulo con preferencia externa guardada y, mientras carga la lista, elegir rapidamente otra pista/off desde el panel; confirmar que prevalece lo manual y que al reabrir se restaura lo ultimo elegido.
7. **Olvido:** con preferencia guardada abrir Subtitulos > "Olvidar preferencias de este título"; confirmar log `track pref forget`; reabrir el titulo y verificar que vuelve el comportamiento automatico por ajustes.
8. **Perfiles aislados:** perfil A elige audio/subtitulo distintos a perfil B en el mismo titulo; cambiar de perfil y reabrir; cada perfil restaura lo suyo y no se cruzan.
9. **Delay 5B intacto:** sobre subtitulo externo ajustar +/- y Sincronizar linea, salir y reabrir; confirmar que el delay guardado por URL se conserva y que guardar preferencia de audio/subtitulo no lo borra ni lo reinicia.
10. **Poda/rendimiento:** tras muchas reproducciones no debe crecer sin limite `trackprefs_<pid>` (max 300 entradas); consola sin crashes ni `ReadAsciiFile` masivo en `PlayerScreen`; `MainScene.xml` 16 scripts, sin errores nuevos en `:8085`.
