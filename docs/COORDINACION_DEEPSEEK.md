# Coordinacion Tecnica del Equipo DeepSeek (`nuvio-roku`)

- **Lead tecnico:** Neon (`orca_session_id:eaeb65ec-2aa2-4ea0-aabd-6e87fd164012`, rama `JoshRob297/nuvio-roku-neon-lead`).
- **Arquitectura de referencia:** `docs/ARQUITECTURA_ROKU_LOWEND.md`.
- **Reglas globales obligatorias para todas las ramas:**
  1. Trabajar exclusivamente en el worktree asignado por Orca; nunca modificar `/home/sistver/proyectos/nuvio-roku` ni la rama `main`.
  2. Prohibido hacer push a `upstream`, abrir PRs publicos o publicar releases/comentarios externos.
  3. No agregar features de producto nuevas ni cambiar branding; foco 100% en ingenieria, rendimiento, memoria y calidad.
  4. Mantener compatibilidad de datos existentes (`roRegistrySection` `"nuviotv"`, `cachefs:/` y `locale/*.json`).
  5. Cada rama debe dejar commits limpios, atomicos y verificados localmente antes de reportar al lead.

---

## 1. Mapa de Ramas, Propiedad de Archivos y Fronteras Anti-Conflictos

| Agente | Dispatch ID | Worktree asignado | Archivos de propiedad exclusiva | Archivos PROHIBIDOS (no tocar) |
|---|---|---|---|---|
| **`deepseek-ci`** | `ctx_7e5177b11a3a` | `/home/sistver/orca/workspaces/nuvio-roku/nuvio-roku-ds-ci` | `package.json`, `package-lock.json`, `bsconfig.json`, `bslint.json`, `.gitignore`, `tests/**`, `tools/**`, `.github/workflows/**` | Todo `components/**`, `source/**`, `locale/**`, `images/**`, `manifest` |
| **`deepseek-perf`** | `ctx_fd7b45f57abe` | `/home/sistver/orca/workspaces/nuvio-roku/nuvio-roku-ds-perf` | `components/Util.brs`, `components/Playback.brs`, `components/Streams.brs`, `components/tasks/ServerTask.brs` (y nuevo `components/tasks/ProgressSaveTask.*` o `LogFlushTask.*` si se crea para sacar I/O del UI thread) | `components/MainScene.brs`, `components/MainScene*.xml`, `components/views/PosterItem.*`, `components/tasks/PosterCacheTask.brs`, `components/Mask.brs`, `package.json`, `bsconfig.json` |
| **`deepseek-render`** | `ctx_3bf40c246287` | `/home/sistver/orca/workspaces/nuvio-roku/nuvio-roku-ds-render` | `components/MainScene.brs`, `components/views/PosterItem.xml`, `components/views/PosterItem.brs`, `components/tasks/PosterCacheTask.brs`, `components/Mask.brs` | `components/Util.brs`, `components/Playback.brs`, `components/Streams.brs`, `components/tasks/ServerTask.brs`, `package.json`, `bsconfig.json` |

Si `deepseek-perf` o `deepseek-render` necesitan tocar un archivo fuera de su lista (por ejemplo `components/Store.brs` o `components/MainScene.xml`), deben **escalar primero al lead** antes de editar para evitar conflictos de integracion.

---

## 2. Especificacion Tecnica y Criterios de Aceptacion por Subagente

### 2.1 `deepseek-ci` (`ctx_7e5177b11a3a`) — Fase 0: Fundacion CI, Tests y Empaquetado

**Entregables esperados:**
1. `package.json` con dependencias fijadas (`brighterscript`, `brs-node`, `@rokucommunity/bslint`) y scripts: `npm run check` (`bsc`), `npm run lint` (`bslint`), `npm test` (runner de pruebas + validaciones estaticas), `npm run package` (generacion `.zip` con verificacion de tamano).
2. `bsconfig.json` apuntando al proyecto Roku (`rootDir: "."`, excluyendo `tests/`, `tools/`, `docs/`, `node_modules/`), arrancando con baseline documentada de `BS1140` (ratchet/contador en script para que los 98 errores actuales solo puedan bajar y nunca subir).
3. Runner en `tests/` que ejecute:
   - Suites unitarias en `brs-node --no-sg` para logica pura: `Addon.brs`, `Streams.brs`, `Util.brs` (helpers puros), `Hlsp.brs` (`Hlsp_Abs`, `Hlsp_Rewrite`, `Hlsp_Sync`), `I18n.brs` (`Ui_LangResolve`) y `Debrid.brs` (funciones puras).
   - Validacion estatica de integridad de `locale/*.json` (JSON valido, claves consistentes).
   - Validacion estatica de colisiones de `id` en XML y conteo de `<Video>` / `<MaskGroup>` (informe informativo).
4. Empaquetador en `tools/` que genere el `.zip` de canal excluyendo `docs/`, `tests/`, `tools/`, `.github/`, `node_modules/`, `package*.json`, `bsconfig.json`, `.git/` y falle si el `.zip` supera `4,194,304` bytes (`4 MB`).
5. `.github/workflows/ci.yml` ejecutando `check`, `lint`, `test` y `package` en push/PR.

**Criterios de revision del lead:**
- `npm test`, `npm run check` y `npm run package` corren en limpio en maquina local sin Roku fisico.
- El `.zip` resultante contiene `manifest`, `source/`, `components/`, `images/`, `assets/`, `locale/`, `web/` y pesa `<= 2.0 MB`.
- Ningun archivo de codigo del canal (`components/`, `source/`) fue alterado en esta rama.

### 2.2 `deepseek-perf` (`ctx_fd7b45f57abe`) — Fase 1A: Hilo de UI, CPU y Red Rapida

**Entregables esperados:**
1. **`Dbg_Log` sin I/O sincrono en Render Thread (`components/Util.brs:1010-1027`):**
   - Detectar si se ejecuta en Render Thread vs Task o desacoplar completamente la escritura de disco: en Render Thread usar buffer circular en memoria (`m.dbgBuf`, tope 200 lineas) + `print` para consola telnet `8085`, sin llamar `AppendFile`, `ReadAsciiFile` ni `WriteAsciiFile` en el hilo UI.
   - Si se mantiene soporte para `/log` en `ServerTask.brs`, documentar como consulta el archivo o buffer sin bloquear UI.
2. **Progreso de playback fuera del Render Thread (`components/Playback.brs:1925-1968`):**
   - Evitar escritura sincrona a disco cada 10 s durante reproduccion en `onPlayerPosition()`.
   - Aumentar el intervalo periodico durante reproduccion (ej. 30 s) y ejecutar la escritura mediante una `Task` dedicada ligera (`ProgressSaveTask`, reutilizable o con cancelacion limpia y `unobserveField`), manteniendo el guardado inmediato al pausar, salir (`closePlayer`) o completar (`>95%`) y sin perder la actualizacion en memoria de `m.lastSaved`.
   - Cuidado: no tocar `components/Store.brs` salvo coordinacion previa; si `ProgressSaveTask` invoca `St_SaveProgress(...)` desde su hilo de `Task`, verificar que `ProgressSaveTask.xml` incluya todos los scripts necesarios para no introducir nuevos `BS1140`.
3. **Cache de `roRegex` compilados (`components/Streams.brs:89-162` y `components/Util.brs`):**
   - Compilar una sola vez y guardar en `m.` (ej. `m.streamRe`, `m.utilRe`) todas las `roRegex` usadas en `Stream_Chips()`, `Stream_Size()` y funciones calientes de `Util.brs` (`Str_Glyphs` en `Util.brs:963-965`, etc.).
   - Verificar que la cache sea segura tanto en Render Thread como en `Task` (inicializacion perezosa por VM en `m.`).
4. **Eliminar duplicacion literal en `components/Playback.brs:907-908`:**
   - Dejar una sola asignacion `m.player.sourceCards = sourceCards()`.
5. **Corregir copia byte a byte en `components/tasks/ServerTask.brs:48-51`:**
   - Reemplazar el bucle `for i = 0 to n - 1 : client.data.Push(chunk[i]) : end for` por append de bloque usando `roByteArray` (asegurando no anexar bytes basura cuando `n < 8192`, por ejemplo con slice/redimension temporal o segundo `roByteArray` de longitud `n`) y agregar limite maximo de tamano de peticion por cliente (ej. 512 KB) para evitar agotamiento de RAM.

**Criterios de revision del lead:**
- Cero llamadas a `AppendFile`/`WriteAsciiFile`/`ReadAsciiFile` dentro de `Dbg_Log` cuando corre en Render Thread.
- `ProgressSaveTask` limpia observadores y no acumula tareas huerfanas si el usuario cierra el player en medio de un guardado.
- `Stream_Chips` y `Stream_Size` producen resultados identicos a `a4f130e6` (verificado con suite de `deepseek-ci`).
- `ServerTask` maneja recepciones parciales (`n < 8192`) sin corromper `chunk` para la siguiente llamada a `Receive(chunk, 0, 8192)`.

### 2.3 `deepseek-render` (`ctx_3bf40c246287`) — Fase 1B: Render, GPU y Memoria

**Entregables esperados:**
1. **`onMemWarning()` real (`components/MainScene.brs:1347-1349`):**
   - Al recibir `memWarning`, liberar de forma segura: `m.metaCache = {}`, `m.metaCacheCount = 0`, `m.logoCache = {}`, `m.posterMap = {}`, detener `Poster_Stop()`, detener y limpiar `m.gifPosters` (`uri = ""`, `visible = false`, timers de GIF detenidos), y activar degradacion ligera en sesion (`m.perfLight = true`) sin hacer `Flush()` sincrono en el Render Thread.
   - Registrar en log la memoria antes/despues con `Dbg_Mem()` (usando `Dbg_Log` ya seguro tras integracion).
2. **Reducir/eliminar `<MaskGroup>` y tormenta de `m.global.uiAct` en `PosterItem` (`components/views/PosterItem.xml`, `PosterItem.brs`, `components/Mask.brs`):**
   - Eliminar todas las escrituras `m.global.setField("uiAct", ...)` en `PosterItem.brs` (`:41, 67, 102, 232, 278, 314, 323`).
   - En `PosterItem.xml:20` y `PosterItem.brs:239-247`: eliminar el `<MaskGroup>` obligatorio en tarjetas de lista (o sustituirlo por `Poster` directo sin `maskUri` ni `Mask_Caps` de 4 esquinas por tarjeta), manteniendo `loadWidth`/`loadHeight` exactos al tamano de la tarjeta y el anillo de foco (`ring`), barras de progreso, badge `watched` y layout `landscape`/`folder`/`seeall` funcionando sin regresiones visuales graves.
   - Asegurar que `Mask.brs` siga siendo compatible con los otros 3 componentes que lo usan (`Avatar.xml`, `ExpandedCard.xml`, `PlayerScreen.xml`) sin romper sus firmas (`Mask_Apply`, `Mask_Caps`, `Mask_On`, `Mask_Circle`, `Mask_NeedCaps`).
3. **Acotar `Gif_Load` (`components/MainScene.brs:2102-2165`):**
   - Desactivar GIFs completamente cuando `Perf_Light()` es verdadero (gama baja / `directfb`).
   - Cuando este activo en hardware capaz, reducir `Gif_FrameCount()` de `30` a `<= 10` frames, limitar descargas concurrentes (cargar en lotes pequenos en lugar de disparar 30 peticiones simultaneas), y liberar `uri = ""` + `unobserveField("loadStatus")` inmediatamente al perder foco o abrir overlay.
4. **Cuota LRU en `PosterCacheTask` y `m.posterMap` (`components/tasks/PosterCacheTask.brs`, `components/MainScene.brs:600-670`):**
   - Reducir el limite de cola por ejecucion en `PosterCacheTask.brs:26` (de `500` a un maximo configurable, default `60` en modo ligero / `120` en normal) y aplicar cuota maxima de archivos en `cachefs:/p/` (ej. max `80` archivos en modo ligero / `160` en normal) con limpieza LRU/antiguedad de archivos sobrantes y borrado de `.part` huerfanos al iniciar.
   - Acotar `m.posterMap` en `MainScene.brs:666-670` (max `150-300` entradas con eviccion en vez de crecimiento infinito) y limpiar `unobserveField("result")` en `onPosterCache`.

**Criterios de revision del lead:**
- `PosterItem.brs` tiene **0** ocurrencias de `uiAct`; no hay `MaskGroup` activo por tarjeta en listas ni 4 `Poster` extra por tarjeta en `directfb`.
- `Mask.brs` conserva compatibilidad total con `Avatar`, `ExpandedCard` y `PlayerScreen`.
- `onMemWarning()` limpia caches sin lanzar excepciones cuando cualquier cache esta en `invalid` y sin llamar `roRegistrySection.Flush()`.
- `PosterCacheTask` respeta `m.top.cancel`, limpia `.part` y no supera la cuota de archivos en `cachefs:/p/`.

---

## 3. Orden de Integracion y Compuerta de Revision Tecnica

Cuando los subagentes reporten finalizacion, el lead revisara los diffs en sus worktrees y aplicara este orden de integracion en una rama de integracion del fork (nunca directo a `main` hasta validacion completa):

1. **Primero `deepseek-ci`:** establece la red de seguridad (`bsc`, `bslint`, `brs-node`, `.zip <= 4 MB`).
2. **Segundo `deepseek-perf`:** se valida con el pipeline de `deepseek-ci` (0 nuevos `BS1140`, tests de `Streams`/`Util`/`ServerTask` en verde).
3. **Tercero `deepseek-render`:** se valida con `deepseek-ci` + `deepseek-perf` (verificando compatibilidad entre `onMemWarning()` y el nuevo `Dbg_Log`, 0 nuevos `BS1140` y pruebas en verde).

### Checklist de revision obligatoria del lead (Neon) por rama

- [ ] Diff limitado estrictamente a los archivos permitidos de la rama.
- [ ] `bsc` sin errores nuevos (y sin subir el conteo base de `98` `BS1140`).
- [ ] `brs-node` pasa todas las suites existentes y las nuevas pruebas de la rama.
- [ ] Sin I/O sincrono nuevo en el Render Thread (`WriteAsciiFile`, `AppendFile`, `ReadAsciiFile`, `Flush`).
- [ ] Sin observadores huerfanos en tareas o nodos dinamicos (`unobserveField` / `unobserveFieldScoped`).
- [ ] Sin regresiones en firmas publicas usadas por otros modulos.
- [ ] `.zip` final `<= 4 MB` (objetivo `<= 2.0 MB`).
- [ ] Sin push a `upstream`, sin PRs publicos, sin cambios de branding ni features fuera de alcance.
