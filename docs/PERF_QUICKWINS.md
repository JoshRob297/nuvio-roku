# PERF_QUICKWINS — Quick wins de rendimiento (Rama `JoshRob297/nuvio-roku-ds-perf`)

Base: `Esmequiinn/NuvioTVSmart-Roku` v0.2.2 (`a4f130e`). Cambios acotados sobre el hilo de renderizado, regex y servidor local.
No se tocaron archivos de otros workers (`MainScene.brs`, `PosterItem.*`, `PosterCacheTask.brs`, `Mask.brs`, tests/CI/tooling).

## 1. Cambios aplicados

### a) `Dbg_Log` sin I/O sincrono en Render Thread
Archivo: `components/Util.brs` (`Re_Get` arriba, `Dbg_IsTask` L1000, `Dbg_LogFile` L1013, `Dbg_Log` L1026).

- Se elimino `AppendFile` + lectura/recorte de `cachefs:/nuvio_debug.log` desde el hilo UI.
- `Dbg_Log(text)` conserva firma y formato (`HH:MM:SS texto`):
  - Siempre imprime a consola (`print msg`) para `telnet <IP> 8085`.
  - En hilo UI (Scene/Group): guarda las ultimas 120 lineas en `m.dbgBuf` (buffer acotado, `Shift` al exceder) y no toca disco.
  - En hilo Task (`m.top.isSubtype("Task")`, via `Dbg_IsTask()`): conserva el append a archivo con el recorte de 256 KB/128 KB existente (`Dbg_LogFile`), por lo que los logs de `IptvTask`, `ProbeTask`, `TsPipeTask`, `SubtitleTask`, `ServerTask`, etc. siguen disponibles en `/log` y `DiagnosticsPanel`.
- **Tradeoff/limite:** los logs generados desde el hilo UI (MainScene, Playback, LiveScreen, PlayerScreen, PlayerExtras) ya no se persisten en `cachefs:/nuvio_debug.log`; quedan en consola y en memoria por instancia. `/log` y `DiagnosticsPanel` muestran solo los logs de Tasks (mas los errores de `SettingsScreen.Set_Log`, que no se modifico). Si se necesita persistir logs UI para soporte, el siguiente paso es un `DbgLogTask` con cola/debounce o un toggle de debug explicito.

### b) Progreso de playback asincrono/debounced
Archivos: `components/Playback.brs` (L1924-2030) y `components/Store.brs` (`St_SaveProgress` L571-581), nuevo `components/tasks/ProgressSaveTask.brs` + `.xml`.

- `onPlayerPosition()` (cada ~10 s) ahora llama a `saveProgress_Periodic()` en lugar de `saveProgress()` sincrono.
- `saveProgress_Periodic()`:
  - Mantiene `m.lastSaved` y decision de guardado igual que antes (cloud, continueWatching, current < 10, tipos live, >95%).
  - Para progreso normal y cloud spot: encola un request al Task persistente `ProgressSaveTask` (`Progress_Queue`), que hace el `FormatJson`/`WriteAsciiFile`/registry fuera del Render Thread.
  - El Task tiene debounce de 120 ms (drena eventos recientes y procesa el ultimo), limpia `m.stCache`/`m.stMemo` por request para no leer cache obsoleto entre VMs, y ejecuta `St_SaveProgress` o el equivalente de `Cloud_SaveSpot`.
  - Si `CreateObject("roSGNode", "ProgressSaveTask")` fallara, hay fallback sincrono (`Progress_QueueFallback`) para no perder la funcionalidad.
  - El umbral >95% (remover progreso / marcar visto / next-up) se ejecuta una sola vez por episodio con `m.ctx.endCleared`, evitando I/O sincrono repetido cada 10 s en el final del video.
- `saveProgress()` sincrono se conserva para checkpoints explicitos: pausa, cierre de reproductor, cambio de fuente (`source`), siguiente episodio (`next`, `nextNow`, `pickEpisode`), error/fallo, `closePlayer(true)` y cloud. Esto evita perdida grave al salir/saltar/pausar.
- **Proteccion contra carreras:** `Progress_Entry()` sella `updated = AsSeconds()` en el momento de capturar la posicion; `St_SaveProgress()` ignora entradas cuyo `updated` sea menor que el de la entrada existente para el mismo `metaId`. Asi un save periodico en vuelo no puede sobrescribir con posicion vieja un checkpoint sincrono mas nuevo.
- **Tradeoff/limite:** durante reproduccion la ultima posicion puede perderse como maximo ~10 s si se apaga el canal bruscamente (mismo limite que ya existia); al cerrar/pausar/saltar se hace flush sincrono. `ProgressSaveTask` es un Task persistente por MainScene (queda vivo hasta cerrar el canal); se crea perezosamente en el primer guardado periodico.

### c) Cache de `roRegex` compilados
Archivos: `components/Util.brs` (helper `Re_Get` L11-20 y reemplazos en `Num_Exact`, `Json_FixIds`, `Str_OneLine`, `Str_FirstLine`, `Addon_ImdbId`, `Str_Glyphs`), `components/Streams.brs` (`Str_Lines`, `Stream_Chips`, `Stream_Size`, `Badge_Color`, `Badge_Compile` prefijo, `Autoplay_Exclusion` finder, `Autoplay_Prefer` audio).

- `Re_Get(pattern, flags)` cachea instancias de `roRegex` en `m.reCache` (lazy, `if m.reCache = invalid then m.reCache = {}`, asi funciona en cualquier componente/task que incluya `Util.brs` y `Streams.brs`), con tope de 64 entradas; si excede, compila sin cachear para evitar crecimiento infinito.
- Solo se cachean patrones estaticos. Los patrones dinamicos (regex de usuario en `Autoplay_Pick`, badges de usuario en `Badge_Compile`, exclusion combinada en `Autoplay_Exclusion`, etc.) siguen instanciandose por llamada.
- `Stream_Unplayable`, `Audio_RankWith`, `Lang_Variant`, `Sub_DetectSdh`, `Sub_DetectForced` ya tenian su propio cache en `m` y se dejaron como estaban.
- Todos los XML que incluyen `Streams.brs` o `Store.brs` incluyen tambien `Util.brs` (verificado).

### d) Duplicado en `Playback.brs`
Archivo: `components/Playback.brs` L905-910 (`syncStreams`).

- Eliminado `m.player.sourceCards = sourceCards()` duplicado (quedaba fuera de indentacion dentro del mismo `if`); se conserva una sola llamada y la asignacion de `sourceIndex`.

### e) `ServerTask` copia byte a byte
Archivo: `components/tasks/ServerTask.brs` L48-56.

- Reemplazado el loop `for i = 0 to n - 1: client.data.Push(chunk[i])` por `client.data.Append(chunk.Slice(0, n))` (o `Append(chunk)` si `n >= chunk.Count()`), usando `ifArraySlice`/`ifArray.Append` de `roByteArray` (Roku OS moderno; el manifiesto no fija minimo y el parque reportado usa OS 16). Se conserva el mismo comportamiento: buffer de 8192 bytes por `Receive`, acumulacion hasta que `Srv_Parse` devuelva request completo, mismo limite de tamano y cierre.
- Verificacion en `brs-node 2.7.3`: `roByteArray.Slice` + `Append` preservan conteo y bytes (ver tests).

### f) Revision de `Store.brs` (escrituras sincronas calientes) — documentado, sin refactor grande
- `St_SaveProgress` ya no se invoca periodicamente desde el hilo UI (va a `ProgressSaveTask`); solo queda sincrono en checkpoints explicitos/raros.
- `St_Set()` sigue haciendo para claves pequenas: `St_WriteFile("reg_"+key)` (`FormatJson` + `WriteAsciiFile` a cachefs/tmp) **y** `roRegistrySection.Write` + `Flush()` sincrono en el hilo UI. Esto afecta a preferencias (`St_SetPref`/`St_SavePrefs`), historial de busqueda, links, subdelay, watched/library, `syncdirty`, `cloudSpots`, etc. No se refactorizo para no ampliar el riesgo ni chocar con otras tareas; siguiente paso recomendado: un `StoreWriterTask` con cola/debounce por clave o eliminar la doble escritura archivo+registry en una migracion controlada.
- `St_RemoveProgress`, `St_SetWatched`, `St_SaveLink`, `St_SaveSubDelay`, `St_SetLibrary*`, `St_MarkDirty` siguen siendo sincronos desde UI. Se recomienda priorizar `St_MarkDirty` (se dispara con progreso/settings) y `St_SaveProgress` de `NextUp_Save` en una segunda fase si las mediciones en TV muestran stalls.

## 2. Verificacion ejecutada

Entorno: sin Roku fisico. `bsc` y `brs-node` via `npx`.

1. **Sintaxis/alcance con `brighterscript 0.73.10`** (config temporal fuera del repo `/tmp/opencode/bsconfig-dsperf.json`, sin commitear):
   ```
   npx --yes brighterscript@0.73.10 --project /tmp/opencode/bsconfig-dsperf.json
   ```
   Resultado: **0 errores de sintaxis**; **98 errores `BS1140`** (`Cannot find function`), exactamente la misma linea base documentada para v0.2.2 en `INFORME_NEON_FORK_VS_SCRATCH.md` (seccion 2.3). No aparecen errores nuevos en `ProgressSaveTask`, `Util.brs`, `Streams.brs`, `Playback.brs` ni `ServerTask.brs` por los cambios introducidos.

2. **Pruebas unitarias temporales con `brs-node 2.7.3 --no-sg`** (archivos fuera del repo en `/tmp/opencode/`):
   - `/tmp/opencode/dsperf-regex-test.brs` (incluye `Util.brs` + `Streams.brs`): cache de `Re_Get` reutiliza instancia, tope de 64 entradas, `Stream_Chips` sin cambios para 4K/REMUX/DV/HEVC/DD+ y 1080p/HDR10+/H.264/AAC, `Str_OneLine`, `Str_FirstLine`, `Badge_Color`, `Num_Exact`, `Stream_Size`: **pass=10 fail=0**.
   - `/tmp/opencode/dsperf-dbg-buffer-test.brs`: `Dbg_Log` no lanza excepcion, buffer UI acotado a 120 lineas y conserva las ultimas; `roByteArray.Slice` + `Append` copian bytes correctamente: **pass=3 fail=0**.

3. **Revision manual:** firmas de `Dbg_Log`, `saveProgress`, `St_SaveProgress`, `Stream_*`, `Re_Get` conservadas; call sites existentes de `saveProgress()` siguen compilando; `ProgressSaveTask` sigue el patron de Task persistente con `observeField(field, port)` ya usado por `PartyTask`; scripts incluidos en `ProgressSaveTask.xml` replican los de `StoreIndexTask.xml` (`Config`, `I18n`, `Util`, `Store`) minimizando el riesgo de alcance.

## 3. Riesgos y limites conocidos

- **Roku fisico no disponible:** no se midieron tiempos reales de arranque, stalls de `onUiWatch`, `Perf_Log("saveProgress")`, ni memoria. Los `Perf_Log("saveProgress", pt)` ahora miden el costo de encolar (deberia bajar de ms de disco a sub-ms); confirmar en TV.
- **`ProgressSaveTask` persistente:** un Task adicional por MainScene (creado solo al primer guardado periodico). Verificar en gama baja que el costo de VM/CPU es aceptable y que el Task se mantiene vivo durante toda la reproduccion; su memoria incluye `Util.brs` + `Store.brs` como otros Tasks existentes.
- **`Dbg_Log`:** perdida de logs UI en archivo `/log`/`DiagnosticsPanel` (mitigado con consola y buffer en memoria; logs de Tasks siguen en archivo). Validar si soporte necesita un `DbgLogTask` con debounce.
- **`roByteArray.Slice` en `ServerTask`:** depende de `ifArraySlice` (soportado en OS moderno; verificar en el parque minimo si se soporta Roku OS antiguo). Alternativa si hiciera falta: mantener loop solo para `n` pequeno o usar `roByteArray` con buffer temporal.
- **Saves sincronos restantes en checkpoints:** pausa/close/switch/next siguen escribiendo en hilo UI una vez por evento; es intencional para evitar perdida de datos. Si en TV se nota stutter al pausar/cambiar fuente, mover tambien a `ProgressSaveTask` con flush.
- **Carreras de guardado:** mitigadas con `updated` y el chequeo en `St_SaveProgress`; si dos guardados ocurren en el mismo segundo con posiciones muy distintas (p. ej. seek instantaneo + tick periodico en el mismo segundo), el peor caso es perder como maximo ese tick (<=1 s de diferencia de posicion) no un salto grande.

## 4. Pendiente medir en TV real

1. `onUiWatch` (`stall >2000ms`): contar stalls durante 5 min de scroll + 10 min de reproduccion antes/despues.
2. `Perf_Log("saveProgress")`: confirmar que desaparecen eventos `slow saveProgress` (>500 ms) durante reproduccion.
3. `AppLaunchComplete` (no afectado directamente por estos quick wins, pero verificar que el XML nuevo no agregue peso/tiempo notable).
4. Memoria (`roAppMemoryMonitor.GetChannelAvailableMemory`) con `ProgressSaveTask` activo y tras cerrar el reproductor.
5. `DiagnosticsPanel` y `http://<IP>:8888/log`: validar que siguen mostrando logs de Tasks y confirmar decision sobre logs UI.
6. `ServerTask`: probar pagina de configuracion movil (`/`, `/api/state`, `/api/action`) con POST de cuerpo >8 KB para validar `Slice`/`Append` en dispositivo.
