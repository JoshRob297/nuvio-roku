# Integracion Fase 6B (`deepseek-autosync`) sobre Fase 5C

Fecha: 2026-12-29
Rama: `JoshRob297/feat-deepseek-autosync`
Documento tecnico: `docs/PHASE6B_CHAPTERS.md`

---

## 1. Resumen de entrega

- **Parser de capitulos** (`components/core/SubtitleContainer.brs`): MKV/WebM (`Chapters` ->
  `EditionEntry` -> `ChapterAtom`, `ChapterTimeStart/End`, `ChapterDisplay` multi-idioma con
  preferencia) y MP4/MOV (`chpl` en `moov/udta` o `moov/meta`). `Sub_Parse` devuelve `chapters`
  y `chaptersReason` sin alterar el parseo de subtitulos existente; nuevo `Sub_ParseChapters`
  con presupuesto ligero (sin clusters/`mdat`) y `Sub_ChaptersBudgetFor`.
- **AutoSyncTask** (`components/tasks/AutoSyncTask.brs/.xml`): nuevo campo `mode` (`autosync` |
  `chapters`) y `prefLang`; modo ligero solo-capitulos con cache por URL base (`Ch_CacheKey`,
  TTL 30 dias) en archivo JSON `chapters_cache` (mismo mecanismo `St_ReadFile`/`St_WriteFile`
  que `autosync_cache`, archivo separado para no chocar con las 120 entradas de AutoSync) y logs
  acotados; el modo AutoSync propaga `chapters`/`chaptersReason` y alimenta la cache de capitulos.
- **Skip derivado de capitulos** (`components/core/ChapterSkip.brs`): puerto de
  `normalizeChapters`/`classifyTitle`/`chaptersSkipIntervals`/`mergeSkipIntervals` con duraciones
  5..240 s (credits hasta 900 s), conversion a tipos del fork (`intro`/`recap`/`outro`/`credits`)
  y merge donde capitulos ganan por categoria, API/AniSkip/introdb rellena huecos y peliculas
  conservan API.
- **Reproductor**: `PlayerExtras` lanza el Task de capitulos al iniciar reproduccion HTTP
  directa/seekable (resolviendo `m.video.content.url`/`HttpHeaders` para Debrid con fallback a
  `Ex_Info`, igual que `Ex_StartAutoSync`), mezcla los intervalos con `m.segments` sin duplicar
  overlays, muestra el titulo del capitulo actual y aplica capitulos si llegan por AutoSync;
  `PlayerScreen` agrega
  boton `Capitulos` (solo con >=2) y panel D-pad via `ActionSheet` con OK/Play -> seek y Back ->
  cierre. `ActionSheet` acepta `play` como `OK`. Se limpian observers/task al cerrar/salir.
- **i18n**: 3 claves nuevas en los 11 locales (`Capítulos`, `Capítulo `, `Elige un capítulo`) y
  particion `PlayerScreen`.
- **Pruebas**: nuevas suites `tests/test_chapters.brs` (52) y `tests/test_chapter_skip.brs` (80);
  `tests/run.js` actualizado.

---

## 2. Revision de riesgos

| Riesgo | Mitigacion en 6B |
|---|---|
| Red/IO en Render Thread | Todo el parseo y HTTP Range vive en `AutoSyncTask`; la UI solo crea el nodo, observa `result` y lo cancela con `cancel/STOP` + `unobserveField` |
| Coste extra de red cuando ya corre AutoSync | `Sub_Parse` devuelve capitulos en la misma pasada de `Tracks`/`moov`; AutoSyncTask los incluye en su resultado y cachea |
| Fuente sin Range / HLS / DASH / pipe | `Sub_UrlRejectReason` + sonda 64 KiB; en UI no se lanza Task para pipe/tsSource/URLs locales o `.m3u8/.mpd`; rechazo limpio con logs, sin tocar skip actual |
| Presupuesto en low-end | Modo capitulos: low <= 2 peticiones / 192 KiB, sonda 64 KiB con timeout 2500 ms; sin escanear clusters MKV ni `mdat` MP4; tope 500 capitulos |
| Capitulos sin titulo o idioma | Fallback `Capitulo N` en panel; seleccion de display por `prefLangs` (ISO2/ISO3/subtag) y fallback primer display |
| Botones/overlays duplicados | Una sola lista `m.segments`; `Ch_MergeSkipIntervals` deduplica por categoria; un solo `skipBtn`/`nextCard` |
| Tipos AniSkip/introdb pisados | Mapeo consistente (`opening->intro`, `ending/credits->outro` en serie, `credits` en pelicula); capitulos ganan por categoria, API rellena huecos; peliculas conservan API |
| Cache envenenada/URLs con tokens | `Ch_CacheKey` usa solo URL base sin query/fragment (djb2 31-bit); TTL 30 dias; no se cachean listas vacias; logs solo host |
| Panel atascado o foco perdido | Foco inicial en capitulo actual; `ActionSheet` maneja D-pad/Back; `choosePanel` cierra panel y restaura `m.top`; `Player_RefreshChaptersPanel` conserva indice de foco |
| Spawn de scripts en MainScene | No se agrego nada a `MainScene.xml` (sigue 16); `ChapterSkip.brs` se incluye en `PlayerScreen.xml` y `AutoSyncTask.xml` |
| i18n | 3 claves en los 11 locales; `PlayerScreen` actualizado en `assets/i18n_partitions.json` |

---

## 2b. Reconciliacion con integracion Neon (`ea11afff`)

Se hizo `git merge ea11afff` sobre `JoshRob297/feat-deepseek-autosync` (base `0715d7d5`), con un
unico conflicto en `components/tasks/AutoSyncTask.brs` (`execute`/init de `out`), resuelto
conservando ambos lados:
- se mantiene el despacho `mode="chapters"` al inicio de `execute()` y los campos
  `chapters`/`chaptersReason` del resultado AutoSync;
- se mantienen el chequeo temprano de `m.top.cancel` (sin resetearlo en `execute`, tambien en
  `executeChapters`) y todos los fixes de `ea11afff` en `SubtitleAutoSync`, `SubtitleContainer`
  y `PlayerExtras` (64-bit `Sub_CtxGet`/topes `el.size`/`stts`, multiples `CueTrackPositions`,
  rechazo `127.0.0.1`/`localhost`, `AsTmp_Host` sin `user:pass@`, TLS incondicional,
  `RetainBodyOnError(false)`, `As_Abort` con `m.top.cancel`, cache `autosync_cache` JSON en
  archivo, coercion `Cdbl`/`As_Round`, estado `aligned` y `scale` a 4 decimales).
- El cache de capitulos se migro al mismo mecanismo de archivo JSON (`chapters_cache`, separado de
  `autosync_cache`) usando `St_ReadFile`/`St_WriteFile`, poda TTL 30 dias y tope 60 entradas; no
  usa `St_Get`/`St_Set` ni `roRegistrySection`. Los topes nuevos de capitulos siguen el patron
  seguro 64-bit de `ea11afff` (`if el.size < LIMIT& then cnt = ToInt(el.size, 0)`), evitando
  reintroducir el overflow en archivos >=2 GiB.
- `Sub_ParseMkv`/`Sub_Parse` conservan channels de subtitulos 5C y agregan `chapters`; los tests
  de integracion de `ea11afff` (`test_subtitle_container.brs` 97 y `test_subtitle_sync.brs` 52)
  siguen pasando junto con las suites 6B (52 + 80).

---

## 3. Validacion ejecutada

Comando: `unset NUVIO_CONFIG_FILE; npm run ci`

- `bsc --project bsconfig.json`: **0 errores**.
- `npm run bs1140`: **0** `BS1140` (baseline 0), **0** otros errores bsc.
- `bslint`: **0 errores**; solo warnings preexistentes; nuevos archivos sin warnings.
- Estaticos:
  - `locale`: 11 archivos, **1,348 claves** consistentes con `en.json`.
  - XML: **53 componentes**, **445 usos**, **0 colisiones**.
  - Grafo de scripts: OK (`UtilPure` sin dependencias, `UtilApp` con I18n+UtilPure, 53 XML).
  - Fase 3A: 0 `<Video>` en XML, 0 `uiAct`, 0 `Flush()` fuera de `Store.brs`.
  - Fase 3B: `MainScene.xml` 16 scripts (<=16), particiones i18n completas.
  - Empaquetado: **1,370,916 bytes (1.31 MiB)**, 375 archivos, limite 4 MiB; overlay dummy
    `Config.brs` OK; `components/Config.brs` en git intacto (478 bytes).
- Suites `brs-node --no-sg`: **20 suites, 1,420 verificaciones**, 0 fallos:
  - `test_chapters.brs`: 52
  - `test_chapter_skip.brs`: 80
  - `test_subtitle_container.brs`: 97 (+10 de integracion ea11afff)
  - `test_subtitle_autosync.brs`: 52
  - `test_subtitle_sync.brs`: 52 (+2 de integracion ea11afff)
  - resto de suites previas sin regresiones.

---

## 4. Archivos modificados / nuevos

Nuevos:
- `components/core/ChapterSkip.brs`
- `tests/test_chapters.brs`
- `tests/test_chapter_skip.brs`
- `docs/PHASE6B_CHAPTERS.md`
- `docs/INTEGRACION_FASE6B.md`

Modificados:
- `components/core/SubtitleContainer.brs`
- `components/tasks/AutoSyncTask.brs`
- `components/tasks/AutoSyncTask.xml`
- `components/views/PlayerExtras.brs`
- `components/views/PlayerScreen.brs`
- `components/views/PlayerScreen.xml`
- `components/views/ActionSheet.brs`
- `locale/*.json` (11)
- `assets/i18n_partitions.json`
- `tests/run.js`

---

## 5. Pendiente (TV)

- **TV fisica**: validar en JVC 32" (720p/1.5GB/OS 16) el checklist de 10 puntos de
  `docs/PHASE6B_CHAPTERS.md`: panel D-pad/OK/Play/Back, titulo del capitulo actual, seleccion de
  idioma de display, skip derivado de capitulos en MKV/MP4, convivencia con AniSkip/introdb sin
  duplicar botones, rechazo rapido en HLS/DASH/pipe/sin Range, cache hit en reapertura y logs
  `chapters ok/reject` en telnet `:8085`.
- **MP4 `tref/chap`**: no implementado (solo `chpl`); si un release relevante solo trae capitulos
  por pista de texto, se puede abordar como Fase 6B-2.
- **MKV sin SeekHead** con `Chapters` despues de clusters enormes: devuelve `no_chapters` limpio
  (no se escanea el archivo completo por presupuesto low).
- No se toco TV fisica, no se instalo nada, sin push/PR.
