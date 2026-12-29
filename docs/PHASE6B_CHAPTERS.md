# Fase 6B: Capitulos de contenedor y skip intervals derivados

- **Rama:** `JoshRob297/feat-deepseek-autosync` (continuacion Fase 5C sobre `JoshRob297/nuvio-roku-integration`).
- **Alcance:** parseo puro de capitulos en MKV/WebM (EBML `Chapters`) y MP4/MOV (`chpl` dentro de `moov/udta` o `moov/meta`), modo ligero de extraccion en `AutoSyncTask` (sin escanear clusters ni `mdat`), cache por URL base en archivo JSON `chapters_cache` (mismo mecanismo que `autosync_cache`, TTL 30 dias), clasificacion de titulos y `mergeSkipIntervals` con prioridad upstream, y panel de capitulos D-pad en el reproductor.
- **Sin TV fisica, sin instalacion, sin push/PR.**

---

## 1. Arquitectura

```
Reproductor (PlayerScreen/PlayerExtras, Render Thread)
  |  Ex_OnInfo -> Ex_StartChapters() (solo fuente HTTP directa/seekable, no pipe/tsSource)
  |  AutoSyncTask(mode="chapters", streamUrl, streamHeaders, prefLang) [Task]
  |    |-- cache JSON `chapters_cache`: Ch_CacheKey(url base sin query) -> {ch:[...], t: now} TTL 30d
  |    |-- AsTmp_Open (sonda 64 KiB / timeout corto) + Sub_ParseChapters(src)
  |    |     |-- MKV: EBML -> Segment -> SeekHead/Chapters -> EditionEntry/ChapterAtom
  |    |     |-- MP4: top-level boxes -> moov -> udta/meta -> chpl
  |    |-- {ok, chapters:[{startMs, endMs?, title}], reason, source, stats}
  v
Ex_OnChapters -> Ch_NormalizeChapters
  |-- Ch_SkipIntervals(chapters, durationMs, isMovie) -> {type, start, finish, provider:"chapters"}
  |-- Ch_MergeSkipIntervals(apiSegments, chapterSegs, isMovie) -> m.segments (skip actual)
  |-- Player_OnChaptersChanged -> boton "Capitulos" (>=2 capitulos) + titulo actual overlay
  v
Panel ActionSheet kind="chapters": titulos + Fmt_Time(start), actual marcado (checked/focus),
OK/Play -> Ex_SeekToChapter -> video.seek; Back -> closePanel
```

AutoSync de subtitulos (Fase 5C) sigue igual, pero `Sub_Parse` ahora devuelve `chapters` y
`chaptersReason`; `AutoSyncTask` los propaga en su resultado y los guarda en la cache de
capitulos (`chapters_cache`, archivo JSON separado de `autosync_cache` para no chocar con el
cache de AutoSync de 120 entradas). Si `Ex_OnAutoSync` recibe capitulos y aun no hay lista, los
aplica igual (coste cero).
Si el Task ligero de capitulos falla o la fuente no soporta Range, no se modifica nada: el flujo
actual de skip/overlay/panel sigue funcionando.

Archivos nuevos:
- `components/core/ChapterSkip.brs` — normalizacion, clasificacion, intervalos, merge, cache key/TTL.
- `tests/test_chapters.brs`, `tests/test_chapter_skip.brs` — suites `brs-node`.
- `docs/PHASE6B_CHAPTERS.md`, `docs/INTEGRACION_FASE6B.md`.

Modificados:
- `components/core/SubtitleContainer.brs` — parser de capitulos MKV/MP4, `Sub_ParseChapters`,
  `Sub_ChaptersBudgetFor`, `Sub_Parse` devuelve `chapters`/`chaptersReason`.
- `components/tasks/AutoSyncTask.brs` / `.xml` — campos `mode`/`prefLang`, modo `chapters`,
  cache de capitulos, propagacion de capitulos en AutoSync.
- `components/views/PlayerExtras.brs` — lanza/cancela Task de capitulos, mezcla con segments API,
  titulo del capitulo actual, seek a capitulo, aplica capitulos del resultado AutoSync.
- `components/views/PlayerScreen.brs` / `.xml` — boton "Capitulos" condicional, panel de capitulos,
  label `chapterTitle`, include `ChapterSkip.brs`, limpieza de Task en unmount.
- `components/views/ActionSheet.brs` — `play` equivale a `OK` para activar la fila enfocada.
- `locale/*.json` (11) — claves `Capitulos`, `Capitulo `, `Elige un capitulo`; `assets/i18n_partitions.json`.
- `tests/run.js` — suites nuevas y dependencia `ChapterSkip.brs` en `test_subtitle_sync`.

---

## 2. Parser de capitulos (`SubtitleContainer.brs`)

### 2.1 MKV/WebM
- En la pasada de `Segment` ya existente (primera ventana + `SeekHead`) se reconoce `Chapters`
  (`0x1043A770`) y se parsea `EditionEntry` (`0x45B9`) -> `ChapterAtom` (`0xB6`):
  - `ChapterTimeStart` (`0x91`) y `ChapterTimeEnd` (`0x92`, opcional) en nanosegundos -> ms (`/1e6`).
  - `ChapterDisplay` (`0x80`): `ChapString` (`0x85`), `ChapLanguage` (`0x437C`), `ChapLanguageIETF` (`0x437D`).
  - Multiples displays: se elige el que coincide con `src.prefLangs` (p. ej. `es`/`spa`, `en`/`eng`,
    con normalizacion ISO2/ISO3 y subtag `en-US` -> `en`); si no hay coincidencia, primer display.
  - Si `Chapters` no esta en la primera ventana, se busca por `SeekHead` (posicion relativa a `Segment`).
- `Sub_Parse` devuelve `chapters` ordenados por `startMs` (tope 500) y `chaptersReason`
  (`""` o `no_chapters`). El parseo de subtitulos no cambia si no hay capitulos.

### 2.2 MP4/MOV
- En la misma pasada de `moov` de `Sub_Parse`, se busca `chpl` como hijo directo, dentro de
  `udta`, o dentro de `meta` (saltando el fullbox de 4 bytes).
- `chpl` (Nero): fullbox version/flags (4) + reservado (4) + count (1); cada entrada:
  `start` 64-bit en unidades de 100 ns (`/10000` -> ms), longitud 1 byte y titulo. Si el layout
  sin reservado existe, se tolera como fallback validando longitudes.
- No se implementa la pista de texto referenciada por `tref/chap` (solo `chpl`); suficiente para
  el caso comun de MP4/MOV con capitulos.

### 2.3 Modo ligero (`Sub_ParseChapters`)
- Detecta formato por cabecera (MKV/MP4) y **no** parsea `Tracks`/clusters/`stbl`/`mdat`.
- MKV: `EBML` + `Segment` -> primera ventana (`SeekHead`/`Chapters`) -> fallback `SeekHead`.
- MP4: recorre atomos top-level saltando `mdat` por tamano -> `moov` -> `chpl`.
- Presupuestos `Sub_ChaptersBudgetFor(prof)`:
  - `low`: 2 peticiones, 192 KiB, ventana 64 KiB, sonda 64 KiB / 2500 ms.
  - `mid`: 3 peticiones, 384 KiB, ventana 128 KiB, sonda 64 KiB / 3000 ms.
  - `high`: 3 peticiones, 512 KiB, ventana 256 KiB, sonda 64 KiB / 3000 ms.
- Resultado: `{ok, kind, chapters, reason, info, stats}`. Sin capitulos: `ok:true, chapters:[],
  reason:"no_chapters"` (el Task lo registra como `chapters reject reason=no_chapters`).
- Errores de presupuesto/cancelacion se propagan como rechazo (`budget_requests`, `budget_bytes`,
  `cancelled`).

### 2.4 `AutoSyncTask`
- Campo nuevo `mode` (default `"autosync"`, soporta `"chapters"`) y `prefLang`.
- `executeChapters`: valida URL (rechazo rapido HLS/DASH/TS), consulta cache, sonda + `Sub_ParseChapters`,
  guarda cache solo si hay capitulos, devuelve `{ok, chapters, reason, source, ms, stats}`.
- Modo AutoSync: agrega `chapters`/`chaptersReason` al resultado aunque el sync de subtitulos se
  rechace (p. ej. sin pista de texto), y alimenta la cache de capitulos.
- Cache: `Ch_CacheKey(streamUrl)` = `ch_` + hash djb2 31-bit de la URL base sin query/fragment
  (sin tokens), en archivo JSON `chapters_cache` (via `St_ReadFile`/`St_WriteFile`, igual que
  `autosync_cache` de AutoSync pero en archivo separado para no chocar) con `{ch, t}`, TTL 30 dias
  (`Ch_CacheValid`), poda de expirados y tope 60 entradas (eviccion del mas antiguo).
- Logs acotados: `chapters launch`, `chapters start host=.. profile=..`,
  `chapters ok count=.. ms=.. [source=cache] [req=..]`, `chapters reject reason=.. ms=.. [req=..]`.
  No se loguean URLs completas ni query strings.

---

## 3. Clasificacion y merge (`ChapterSkip.brs`)

### 3.1 Normalizacion
`Ch_NormalizeChapters(list)`: filtra `startMs` numerico `>= 0`, recorta titulo, ordena por
`startMs`, descarta duplicados con el mismo inicio.

### 3.2 Clasificacion de titulos (insensible a mayusculas, numero/guion/cancion)
- `post-credits`: `post-credits`, `post credits`, `postcredits`, `mid-credits`, `after-credits` (y variantes).
- `opening`: `OP`, `Opening`, `OP 2`, `Opening 1: Song`, `Opening Theme`, `Opening Credits`, con separador
  `- : | ( [ / "` o guion en/em. No confunde `Operation`.
- `ending`: `ED`, `Ending`, `ED 1`, `Ending 2 - Song`, `Ed Theme`, `Ending Credits`. No confunde `Education`.
- `credits`: `Credits`, `End Credits`, `Closing Credits`.
- `recap`: `Recap`, `Previously`, `Previously on ...`.
- `intro`: `Intro` exacto.

### 3.3 Reglas de duracion (`Ch_SkipIntervals`)
- Requiere `>= 2` capitulos y `durationMs > 0`.
- `endMs` de cada capitulo = inicio del siguiente (ultimo: `durationMs`).
- Duracion minima 5 s; maxima 240 s (`opening`/`ending`/`recap`), 900 s para `credits`.
- `intro` generico: si existe un `Opening` explicito se descarta; si no, se trata como `opening`.
- `post-credits` se ignora para botones de skip (no se convierte en intervalo).
- Regla de categorias y conversion a tipos del fork:

| Clasificacion | Tipo fork (serie/anime) | Tipo fork (pelicula) | Categoria merge |
|---|---|---|---|
| `opening` | `intro` | `intro` | `opening` |
| `recap` | `recap` | `recap` | `recap` |
| `ending` | `outro` | `credits` | `ending` |
| `credits` | `outro` | `credits` | `ending` |

Cada intervalo lleva `provider: "chapters"` y `{type, start, finish}` en segundos (formato actual
de `m.segments` que consume `Ex_Skip`/`Ex_NextAt`/`Ex_Post`).

### 3.4 `Ch_MergeSkipIntervals(api, chapters, isMovie)` (prioridad upstream)
- Sin capitulos -> devuelve `api`.
- Sin API -> devuelve capitulos.
- Pelicula con API -> se conserva `api` completa (incluye `credits`/`postcredits` de introdb).
- Serie/anime: se recorren primero los capitulos y luego la API; la primera aparicion de cada
  categoria (`opening`, `ending`, `recap`) gana. Los tipos sin categoria (`postcredits`, raros) se
  conservan al final (capitulos y luego API).

### 3.5 Mapeo AniSkip / introdb / fork
- El fork ya mapea la API: introdb `intro/recap/outro` (y `credits/postcredits` en peliculas);
  AniSkip `op/mixed-op -> intro`, `ed/mixed-ed -> outro`, `recap -> recap`.
- Capitulos usa los mismos tipos: `opening -> intro`, `ending/credits -> outro` (serie) para que
  `autoSkipIntro`/`autoSkipRecap`/`autoSkipOutro` y AniSkip encajen por categoria sin pisar el
  tipo correcto; en peliculas `ending/credits -> credits` para que `autoSkipCredits` y `Ex_Post`
  (que busca `seg.type = "credits"`) sigan funcionando.
- Capitulos gana por categoria cuando ambos existen; AniSkip/introdb rellena categorias ausentes
  (p. ej. AniSkip `mixed-op` si el contenedor no marca Opening).
- `autoSkip` no se duplica: hay una sola lista `m.segments` y un solo overlay `skipBtn`/`nextCard`.

---

## 4. Panel de capitulos y overlay

- Boton `chapters` en `buildButtons` solo cuando `m.chapters.Count() >= 2`; icono reutilizado
  `ic_episodes`, hint `L("Capitulos")`. Si los capitulos llegan despues de `onInfo` (Task async),
  `Player_OnChaptersChanged` reconstruye botones conservando el indice de foco.
- Panel: reutiliza `ActionSheet` (`openPanel("chapters", ...)`), filas con titulo o `Capitulo N`
  (sin titulo) y `Fmt_Time(start)`. El capitulo actual se marca con `checked` y el foco inicial
  cae en el. `Ex_Tick` refresca el resaltado si cambia el capitulo con el panel abierto
  (conservando foco con `Player_RefreshChaptersPanel`).
- OK o boton Play sobre una fila (ActionSheet trata `play` como `OK`) -> `choosePanel` ->
  `Ex_SeekToChapter` (`video.seek` o `pipeSeek` en modo pipe) y `closePanel()`. Back/Options cierra.
- Titulo del capitulo actual en overlay de controles (`chapterTitle` en XML, zona superior
  izquierda debajo de `partyLabel`), actualizado en `Ex_SyncChapterTitle` solo cuando cambia.
- Sin `<Video>` nuevo, sin timers nuevos, sin red/IO en Render Thread. El nodo Task se cancela y
  se le quita el observer (`unobserveField("result")`) en `Ex_StopChapters` (reset, cambio de info
  y `onUnmount`).
- Si `skip` esta apagado, no se muestran botones de salto ni auto-skip (comportamiento actual);
  el panel de capitulos sigue disponible. Si la fuente no soporta Range/capitulos, el Task
  rechaza limpio y no altera nada.

---

## 5. Pruebas y CI

Suites nuevas:
- `tests/test_chapters.brs` (52): MKV `Sub_Parse` con cues + chapters y displays multi-idioma
  (`es`/`spa`, IETF `en-US`), fallback primer display, MKV sin capitulos, chapters-only con
  `SeekHead` tras cluster grande (2 peticiones, <=192 KiB), presupuestos, rechazo HLS y
  `budget_requests`, MP4 `chpl` en `udta`/`meta` y `moov` al final, chapters-only sin pista de
  texto, MP4 sin capitulos.
- `tests/test_chapter_skip.brs` (80): normalizacion, clasificacion OP/ED/Recap/Credits/Intro/
  Post-credits y falsos positivos, duraciones 5/240/900 s, `intro` generico, conversion fork
  serie/pelicula, merge capitulos>API, huecos API, pelicula conserva API, categorias AniSkip,
  indice actual, cache key sin query y TTL 30 dias.

Resultado CI se registra en `docs/INTEGRACION_FASE6B.md`.

---

## 6. Limites y riesgos

- **MKV**: solo capitulos matroska estandar (`Chapters/EditionEntry/ChapterAtom`). Si `Chapters`
  esta despues de clusters enormes y no hay `SeekHead`, el modo ligero no lo encuentra (`no_chapters`).
  Multiples ediciones: se usa la primera edicion no vacia.
- **MP4**: solo `chpl` (Nero). No se leen textos de pista `tref/chap`; si un MP4 solo trae
  capitulos por pista de texto, no aparecen. MP4 fragmentado (`moof` antes de `moov`) se rechaza.
- **Displays**: seleccion de idioma con tabla comun ISO2/ISO3; idiomas exoticos caen al primer
  display. Titulos UTF-8 multibyte se leen byte a byte con `Sub_ReadStr` (igual que el resto de
  parsers): acentos UTF-8 pueden verse como caracteres separados en algunos casos.
- **Cache**: clave por URL base del video; si cambia el path/archivo, no hay hit. TTL 30 dias; no
  se guardan listas vacias. `chapters_cache` es archivo JSON separado de `autosync_cache` (mismo
  mecanismo `St_ReadFile`/`St_WriteFile`, sin tocar `roRegistrySection`).
- **Solo fuentes HTTP directas/seekables**: HLS/DASH/MPEG-TS, proxy local/pipe (`127.0.0.1`,
  `localhost`, `/hlsp/`) y `local` no lanzan Task o se rechazan antes de red; `Ex_StartChapters`
  y `Ex_StartAutoSync` priorizan `m.video.content.url`/`HttpHeaders` (Debrid resuelto por
  `ProbeTask`) con fallback a `Ex_Info`. Servidores sin 206 -> rechazo limpio (`no_range`, etc.).
- **Rendimiento low-end**: el Task ligero solo lee cabecera + chapters (<=3 peticiones); en fuentes
  con `Content-Range` lento aplica timeout corto de sonda (2.5-3 s) y no bloquea playback. El
  parseo corre fuera del Render Thread.
- **Panel**: reutiliza `ActionSheet`; si hay muchisimos capitulos (tope 500), el sheet tiene pool
  desde 24 filas y scroll por ventana, sin crear nodos nuevos por tick.

---

## 7. Checklist de validacion en TV (JVC SI32RF 720p, Roku OS 16)

1. MKV de serie con capitulos `Opening`/`Recap`/`Ending`: aparecer boton `Capitulos`; abrir panel,
   moverse con D-pad, elegir capitulo con OK y con Play; verificar `chapters seek ms=..` y salto.
2. Confirmar titulo del capitulo actual en overlay de controles y que no tapa `clock`/`ends`/`meta`.
3. MKV con displays `eng` + `spa` y `uiLang=es`: verificar titulo en espanol; sin preferencia, primero.
4. MP4/MOV con `chpl`: mismo boton/panel; MP4 sin capitulos: no aparece boton ni errores.
5. Capitulos con `End Credits` en pelicula: `autoSkipCredits`/post-play siguen usando `credits`;
   en serie `autoSkipOutro`/boton `Saltar creditos` usan `outro`.
6. Anime con AniSkip e introdb: verificar que `segments` combina sin duplicar boton/overlay y que
   `Opening`/`Ending` de capitulos ganan por categoria, con AniSkip rellenando huecos.
7. Fuente HLS/DASH/pipe o servidor sin Range: sin boton de capitulos, sin crash, logs
   `chapters reject reason=...` en <~1 s, y skip/panel actuales intactos.
8. Apagar `skipIntro`/autoSkip: no aparecen botones de salto; panel de capitulos sigue.
9. Cambiar de fuente/episodio durante el Task: sin crash, resultado viejo descartado (comparacion
   de nodo y `chapterForUrl`).
10. Reabrir el mismo video (cache): `chapters ok ... source=cache`, sin peticiones de red extra;
    revisar telnet `:8085` con logs acotados y sin URLs con tokens.
