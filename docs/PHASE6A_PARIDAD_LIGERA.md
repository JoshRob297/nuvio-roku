# Fase 6A: Paridad ligera con Nuvio (red, copia de ajustes y backdrop con logo)

- **Rama:** `JoshRob297/mantaray` (worktree asignado por Orca, base `JoshRob297/nuvio-roku-integration` `d4389009`).
- **Alcance:** tres mejoras ligeras inspiradas en NuvioTVSmart 1.3.x sin anadir dependencias, sin `<Video>` nuevos, sin scripts nuevos en `MainScene.xml` (sigue en 16) y sin IO/rede en Render Thread.
- **Referencia upstream (solo lectura):** `/tmp/opencode/nvts` (`networkSpeedTestService.js`, `settingsScreenMethods-17-network-tests.js`, `profileSelectionScreenMethods-09-copy-settings.js`, `profileSettingsCopyService.js`, `homeScreenHelpers-15-create-poster-card-markup.js`, `layoutPreferences.js`).
- **Sin push, sin PR, sin tocar `main` ni TV fisica.**

---

## 1. Diagnostico de red en Ajustes > Avanzado

### 1.1 Entradas UI

En `components/Settings.brs` (`Settings_Model`, seccion `advanced`) se agregaron dos filas:

- `netDiagInternet` — "Probar latencia y velocidad de internet". Mide latencia media (varias muestras) y descarga acotada.
- `netDiagStream` — "Probar velocidad del ultimo stream". Mide TTFB y velocidad contra la URL/headers del ultimo stream reproducido.

Al pulsar OK:

1. Si ya hay una `NetDiagTask` viva (`m.netDiagTask <> invalid`), no se lanza otra.
2. Se abre la hoja existente (`Sheet_Open`, handler `netDiag`) con estado "Midiendo latencia..." / "Midiendo el ultimo stream..." y boton `Cancelar`; `Atras`/OK cancelan.
3. La tarea corre en `NetDiagTask` (Task new, solo `Config.brs` + `UtilPure.brs` + `NetDiagTask.brs`). Al terminar se reabre la hoja con lineas de resultado (latencia/TTFB, host, Mbps, bytes) y botones `Probar de nuevo` / `Cerrar`.
4. Si el usuario cierra la hoja antes de terminar, `onSheetClosed`/`onSheetChosen` llaman `NetDiag_Cancel()`: `unobserveField("result")`, `task.cancel = true`; la tarea ve la bandera en <=50-100 ms, llama `AsyncCancel()` y borra el archivo temporal. No quedan observadores ni Tasks huerfanas.

### 1.2 Hosts, fallbacks y presupuesto

Las funciones puras viven en `components/UtilPure.brs` (seccion `NetDiag_*`) para poder incluirlas en MainScene sin sumar scripts; la logica HTTP asincrona vive en `components/tasks/NetDiagTask.brs`.

| Prueba | Primario | Fallback | Timeout ventana |
|---|---|---|---|
| Latencia | `https://www.google.com/generate_204` (204 sin cuerpo, 2-3 muestras) | `https://www.cloudflare.com/cdn-cgi/trace` (1 muestra) | 3-4 s por muestra |
| Descarga internet | `https://speed.cloudflare.com/__down?bytes=<tope>` (archivo binario directo, sin scrapear HTML) | `https://proof.ovh.net/files/10Mb.dat` (archivo publico de prueba, con `Range`) | 7-8 s |
| Ultimo stream | URL real del ultimo stream reproducido con `Range: bytes=0-<tope-1>` | — | 8-9 s |

- La descarga usa `AsyncGetToFile` a un archivo unico en `tmp:/netdiag_<uuid>.bin`, con `Range` y tope de bytes. Durante la espera se consulta `roFileSystem.Stat(path).size` cada 50 ms; si el servidor ignora `Range` y devuelve 200 completo, al alcanzar el tope se llama `AsyncCancel()` y se corta la descarga (el archivo no crece sin control; tmp no se llena). El archivo se borra siempre al final (exito, error o cancelacion).
- `NetDiag_FetchText` mide latencia con `AsyncGetToString` y solo acepta codigos 2xx/3xx; `wait` en slices de 100 ms revisa cancelacion.
- Presupuestos (`NetDiag_Budget(profile)` en `UtilPure.brs`):
  - `low`: internet 2 MB, stream 2 MB, 2 rondas de latencia (3 s), descarga 7 s, stream 8 s.
  - `normal`/`mid`/`high`: internet 5 MB, stream 4 MB, 3 rondas (4 s), descarga 8 s, stream 9 s.
- Peor caso acotado: si un host no responde se agota su timeout y se prueba el fallback; toda la operacion es cancelable y termina en decenas de segundos como maximo. Si ambos hosts de internet fallan, la hoja muestra "No se pudo medir la conexion" con el motivo; si un bloque falla y el otro funciona se muestran ambos estados.

### 1.3 Ultimo stream en Store

- `St_RememberLastStream(url, headers)` y `St_LastStream()` en `components/Store.brs` persisten `lastStreamUrl` y `lastStreamHeaders` (arreglo de lineas `Nombre: valor`, maximo 24, sin saltos de linea; se descartan entradas sin `:`).
- `Playback.launchAttempt()` llama `Play_RememberLast(s, attempt.url, heads)`. Si el intento es un proxy local (`http://127.0.0.1:*`), se guarda la URL original del stream (`s.url`) y sus headers (`Stream_Heads`). Solo se guardan URL `http(s)://`.
- Se anadio el prefijo `lastStream` a `St_HotFile` para que las escrituras de UI se encole por `StoreWriteTask` (sin IO sincrono en Render Thread).
- Privacidad: la URL completa (que puede incluir token de query) y los headers se guardan en Store para poder repetir la peticion, pero **nunca** se imprimen, registran ni muestran. La UI y el log `netdiag stream ...` solo usan `NetDiag_Host(url)` (host en minusculas, sin credenciales, puerto, ruta ni query) y metricas (`ttfb`, `mbps`, `bytes`, `ms`, `error`).
- Log acotado (Task, va a consola y `cachefs:/nuvio_debug.log`): `netdiag internet latency=<ms>ms latHost=<host> latErr=<code> mbps=<x.x>Mbps dlHost=<host> dlErr=<code> bytes=<n> ms=<n>` y `netdiag stream host=<host> ttfb=<ms>ms mbps=<x.x>Mbps bytes=<n> ms=<n> code=<n>`.

### 1.4 Limites conocidos

- `roUrlTransfer` no expone lectura incremental de bytes; se usa `AsyncGetToFile` + sondeo de `Stat` cada 50 ms. En enlaces muy rapidos que ignoren `Range` puede haber un pequeno sobrepaso del tope entre sondeos (acotado y borrado al instante). Los servidores que respetan `Range` devuelven 206 exacto al tope.
- Mbps se calcula sobre el tiempo total de la peticion (incluye handshake/TTFB), criterio conservador; TTFB se reporta aparte en la prueba del stream.
- `proof.ovh.net/files/10Mb.dat` existe con soporte Range verificado en desarrollo; si el host cambia, el codigo devuelve error claro y el resultado muestra el motivo.
- La prueba del ultimo stream usa los mismos headers que el reproductor (incluido `User-Agent` del cliente), por lo que un servidor que exige cookie/token respondera igual que en reproduccion. Headers `Range`, `Host`, `Connection`, `Content-Length` y `Accept-Encoding` se omiten/sobrescriben para la prueba.

---

## 2. Copiar ajustes a otro perfil

### 2.1 Logica pura y persistencia

En `components/Store.brs`:

- `Profile_CopyPrefs(src, dst, defaults)`: copia al destino el valor efectivo de **todas** las claves de `St_PlayerDefaults()` (incluido `alwaysBackdropLogo`) y de las claves UI `accent`, `rowSize`, `continueWatching`, `captions`. Si el origen no tiene una clave, aplica el default correspondiente (la copia refleja los ajustes efectivos del origen). Preserva en el destino claves ajenas al whitelist (por ejemplo `order`, `hidden`, `titles` ligadas a catalogos/addons del destino) y hace copia profunda para no compartir referencias.
- `Profile_CopyApiKeys(src, dst)`: solo rellena `tmdbKey`, `mdbKey`, `torboxKey`, `premiumizeKey`, `realdebridKey` cuando el origen tiene valor no vacio y el destino lo tiene vacio. Nunca sobrescribe valores existentes ni copia tokens OAuth (`mdbAccess`, `mdbRefresh`, `traktToken`, `traktRefresh`, `traktUser`, `simklToken`, `simklUser`).
- `Profile_CopySettings(srcId, dstId, copyApi = false)`: valida que ambos perfiles existan y sean distintos; escribe solo `prefs_<dst>` y, si `copyApi`, `integ_<dst>` (parcial con claves faltantes). Invalida memos (`prefs`, `integ_<dst>`) y marca `settings` como dirty para el perfil destino (si esta activo via `St_MarkDirty`, si no en `syncdirty_<dst>`).

No se tocan: `addons_<pid>` (o `addons` compartidos), `progress_<pid>`, `watched_<pid>`, `library_<pid>`, `links_<pid>`, `subdelay_<pid>`, `searches_<pid>`, `collections_<pid>`, `collectionsraw_<pid>`, `integ_<pid>` tokens/sesiones OAuth, ni `profiles`/`settings` globales. Las integraciones son por perfil en este fork (`integ_<pid>`), por lo que el toggle de claves API es por perfil y solo rellena faltantes. La config local `components/Config.brs` / `~/.config/nuvio-roku/` no se toca.

### 2.2 UI

- En `Ajustes > Perfiles`, cada perfil abre su menu (`menuProfile`); se agrego "Copiar ajustes a este perfil..." cuando hay mas de un perfil.
- Flujo: elegir perfil origen (se excluye el destino) -> hoja de confirmacion con resumen (que se copia y que no), toggle "Claves API: no copiar / copiar solo faltantes" y botones `Copiar ajustes` / `Cancelar`. Back cancela sin cambios.
- Tras aplicar: mensaje "Ajustes copiados" con nombres de origen y destino; si el destino era el perfil activo se llama `applyTheme()` y se marca `needsReload` para reconstruir inicio al salir de Ajustes.
- PIN: copiar a un perfil no activo no cambia el perfil activo ni requiere PIN; la proteccion PIN existente se sigue aplicando al entrar/seleccionar el perfil destino en el selector. Si el destino es el perfil activo, ya se estaba dentro de esa sesion.

---

## 3. "Siempre backdrop con logo en posters horizontales"

- Nueva preferencia por perfil `alwaysBackdropLogo` (default `false`) en `St_PlayerDefaults()`; se sincroniza por perfil como el resto de `prefs_<pid>` (y la copia entre perfiles la incluye).
- Toggle en `Ajustes > Diseno` junto a `posterLabels`: "Siempre fondo con logo en posters horizontales". Al cambiarlo se llama `applyTheme()`, que actualiza `m.global.alwaysBackdropLogo`; los `PosterItem` visibles observan ese campo global y se repintan sin reconstruir filas ni recargar catalogos.
- Render en `components/views/PosterItem.brs` (sin cambios de XML):
  - Aplica solo a tarjetas horizontales de catalogo/coleccion (`m.landscape`, `itemType` distinto de folder/seeall, sin `channelKey`, sin `cwAt` de Seguir viendo, con `background` no vacio y fuera de `heroCard`). No altera posters verticales, cuadrados, folders, canales, hero ni tarjetas de Seguir viendo.
  - En modo backdrop usa `item.background` como imagen principal (reutiliza campo ya presente; no descarga imagenes extra: sustituye el poster horizontal por el backdrop, y si el backdrop falla cae al `HDPosterUrl`). Oculta el titulo de texto si hay logo (`item.logo`) y muestra un unico `Poster` de logo creado de forma perezosa solo cuando hace falta (compartido por instancia de `PosterItem`, reutilizado/oculto al reciclar). Si no hay logo, muestra el titulo (sin duplicar logo+texto). Conserva badge, kicker/subtitulo y barra de progreso; el logo queda abajo a la izquierda.
  - Con el toggle apagado el comportamiento es exactamente el anterior (poster + overlay de titulo/subtitulo).
- Coste: 1 nodo `Poster` extra solo en tarjetas que ya tienen logo y toggle activo (no se crea en el resto); sin peticiones de red adicionales; `observeField` global sigue el patron existente (`accent`, `expandShift`).

---

## 4. i18n

- 43 claves nuevas en los 11 locales (`cs`, `de`, `en`, `fr`, `hu`, `it`, `nl`, `pl`, `pt`, `ro`, `tr`). `locale/en.json` queda en 1,384 claves y todos los archivos tienen el mismo conjunto y placeholders (`{src}`, `{dst}`).
- Las claves nuevas se usan en `Settings.brs` y `Menus.brs`, que forman parte del scope de `MainScene` (excluido de particiones i18n por diseno). `NetDiagTask` no llama `L()`; no se modifico `assets/i18n_partitions.json` porque no hay XML nuevo con `I18n.brs`.

---

## 5. Pruebas

Suite nueva `tests/test_phase6a.brs` (90 verificaciones, registrada en `tests/run.js`, sin red ni IO):

- `NetDiag_Host`: sin credenciales/puerto/query, http/https, vacio, sin esquema.
- `NetDiag_Mbps`, `NetDiag_AvgMs`, `NetDiag_FmtMbps`, `NetDiag_FmtMs`, `NetDiag_FmtBytes`, `NetDiag_Range`, `NetDiag_Budget` (low vs normal).
- `NetDiag_HeaderSplit` y saneamiento de headers/URL del ultimo stream (`St_LastStreamCleanHeaders`, `St_LastStreamFrom`), limite de 24 headers, rechazo de esquemas no http(s).
- `Layout_BackdropEnabled` y default `alwaysBackdropLogo = false`.
- `Profile_CopyPrefs`: copia de layout/UI, defaults para claves ausentes, preservacion de `order`/`hidden` del destino, no copia de `progress`/`watched`/extras, copia profunda e inmutabilidad; merge del toggle de layout.
- `Profile_CopyApiKeys`: no sobrescribe existentes, rellena faltantes, no copia tokens OAuth ni `mdbShow`, no muta destino.

---

## 6. Checklist de prueba en TV (JVC SI32RF, sin tocar TV desde este worker)

1. **Red - internet**: Ajustes > Avanzado > "Probar latencia y velocidad de internet". Debe mostrar estado "Midiendo latencia..." y luego filas Latencia media (host `www.google.com` o `www.cloudflare.com`), Velocidad de descarga (host `speed.cloudflare.com` o `proof.ovh.net`), Datos recibidos. Confirmar log telnet `netdiag internet latency=... ms ... mbps=...`. Probar con Wi-Fi normal y con red desconectada (error claro, sin colgar; cancelable con Atras).
2. **Red - ultimo stream**: reproducir cualquier titulo 5 s, salir, ir a la prueba de ultimo stream. Confirmar host del stream (sin token/query) y valores TTFB/Mbps/bytes; volver a probar con "Probar de nuevo". Confirmar que en log solo aparece `netdiag stream host=...` sin URL ni headers.
3. **Cancelacion**: lanzar prueba de internet y pulsar Atras mientras mide; verificar que vuelve a Ajustes, que no se queda spinner/tarea y que no aparece una hoja de resultado tardia. Repetir con "Cancelar".
4. **Perfil bajo (`low`)**: forzar Perfil de dispositivo = Ligero y correr ambas pruebas; confirmar en log que no supera ~2 MB (`bytes=` <= ~2.1 MB) y que responde en timeout corto.
5. **Copia de ajustes**: crear perfil B, cambiar en A layout/tema/subtitulos; en Ajustes > Perfiles > B > "Copiar ajustes a este perfil..." elegir A, revisar resumen, aplicar; entrar a B y verificar que hereda layout, subtitulos, color, tamano de fila, toggle backdrop, etc. Confirmar que B conserva su propio Seguir viendo/historial/biblioteca y que el perfil A no cambio. Probar toggle de claves API: con clave TMDB solo en A y vacia en B, copiar con toggle activo rellena B; con clave distinta en B no la sobrescribe. Verificar que tokens OAuth (Trakt/MDBList/Simkl) no se copiaron.
6. **PIN**: perfil destino con PIN; copiar ajustes al perfil no activo sin pedir PIN; al entrar al perfil destino sigue pidiendo PIN.
7. **Backdrop con logo**: activar "Siempre fondo con logo en posters horizontales"; en filas landscape (catalogo con `posterShape=landscape`) debe verse el backdrop con logo (o titulo si no hay logo) y sin poster horizontal; desactivarlo restaura el poster original con overlay. Verificar que posters verticales, Seguir viendo, folders, canales y hero no cambian. Confirmar que el cambio aplica al instante sin recargar catalogos y que persiste al cambiar de perfil.
8. **Regresiones**: CI local verde; sin errores nuevos en log; sin `Flush()` fuera de Store; sin `<Video>` nuevos; `MainScene.xml` sigue con 16 scripts.
