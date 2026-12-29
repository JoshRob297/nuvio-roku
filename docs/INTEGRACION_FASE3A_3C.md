# Revision Tecnica e Integracion de Fases 3A y 3C (`JoshRob297/nuvio-roku-integration`)

- **Rama de integracion:** `JoshRob297/nuvio-roku-integration` (base `e3b56e9a`).
- **Orden de integracion ejecutado:** `3A deepseek-player-zero-video` (`d97cf924`, fast-forward) -> `3C deepseek-polish-iptv-lint` (`2468794a` -> `3f6009a7`, unico conflicto en `tests/run.js` resuelto) -> correcciones criticas de revision del lead (`08ba9095`) -> este informe.
- **Lead tecnico:** Neon (`orca_session_id:eaeb65ec-2aa2-4ea0-aabd-6e87fd164012`).

---

## 1. Revision Tecnica por Subagente y Fixes de Integracion

### 1.1 `3A: deepseek-player-zero-video` (`d97cf924`)
- **Frontera de archivos:** Toco `components/Menus.brs` (+1/-1 linea) y `components/Party.brs` (+8/-7 lineas) fuera de su lista inicial; revisado y **aprobado** porque son guardas obligatorias `Player_IsOpen()` / `m.player <> invalid` / `m.playerVideo = invalid` y no tocaron ningun archivo de 3C.
- **Validacion positiva:**
  - `PlayerScreen` lazy con `Player_Ensure()` / `Player_Unload()`, `<Video>` eliminado de `PlayerScreen.xml` (creado dinamicamente en `videoHost`) y `<function name="onUnmount" />` declarado en `PlayerScreen.xml:35`: **`0` nodos `<Video>` en todo `components/**/*.xml`**.
  - Re-entrancia segura en `onPlayerEventShell` -> `closePlayer_Run` -> `Player_Unload()` (desobserva `event`, `position`, `state`, detiene `Video`, llama `Router_Detach` y limpia `m.player`/`m.playerVideo`).
  - `m.global.uiAct` retirado de las 14 vistas restantes y de `MainScene.brs` (**`0` referencias `uiAct`**), con gate estatico `checkPhase3Static()` en `tests/run.js`.
  - `Screen_Save`, `Perf_SetMode` y `Perf_Learn` movidos de `UtilPure.brs` a `Store.brs` (**`0` `Flush()` fuera de `Store.brs`**, todos en hilo `Task`).
- **Dos defectos criticos detectados y corregidos en `08ba9095`:**
  1. **Z-order roto de `NavRail` sobre `LiveScreen` / `SettingsScreen`:** 3A movio `<Group id="screenHost" />` despues de `NavRail`, `DetailsScreen`, `ListScreen` y `StreamsScreen` para poner `PlayerScreen` encima. Pero `LiveScreen` y `SettingsScreen` tambien se montan en `screenHost` y tienen fondos opacos `1920x1080`, por lo que habrian tapado el `NavRail`. **Corregido** restaurando `<Group id="screenHost" />` antes de `<NavRail id="nav" />`, agregando `<Group id="playerHost" />` despues de `StreamsScreen` y antes de `ActionSheet`, montando `PlayerScreen` en `m.playerHost` y registrando `PlayerScreen` -> `playerHost` en `Router.brs` + `test_device_profile.brs`.
  2. **Serializacion JSON indebida en `nuviotv_perf` y `nuviotv_screen`:** `StoreWrite_Run` escribia `FormatJson(op.value)` en `roRegistrySection` para `St_QueueSectionReg`, guardando `"\"light\""`, `"\"1\""` y `"\"fit\""` (con comillas literales) cuando `Perf_Mode()`, `Perf_Light()` y `Screen_Mode()` leen cadenas planas (`"light"`, `"1"`, `"fit"`). Esto rompia la persistencia de modo ligero y aspecto tras reiniciar la app. **Corregido** agregando `raw: true` en `St_QueueSectionReg` para escribir `Str_Of(op.value)` sin comillas en `StoreWrite_Run` (+ asercion en `tests/test_section_queue.brs`).

### 1.2 `3C: deepseek-polish-iptv-lint` (`2468794a` -> `3f6009a7`)
- **Frontera de archivos:** Cumplida al 100%; cero choques con 3A excepto 1 linea en `tests/run.js`.
- **Validacion positiva:**
  - **Paridad IPTV Home sin `LiveScreen`:** `IptvPrefs.brs`, `IptvTask.brs` (modo `"home"`) y `LiveUi.brs` construyen y leen `cachefs:/iptv_home_<pid>.json` fuera del hilo UI (con validacion de perfil y firma `Iptv_HomeSig()`), refrescando desde `LiveScreen` y acciones del Home, y dejando `LiveScreen` 100% lazy (cubierto por 22 checks en `test_iptv_home.brs`).
  - **`bslint` activo en `bsconfig.json`, `package.json` y `.github/workflows/ci.yml`:** reglas reales de strictness en `error` (`assign-all-paths`, `unsafe-path-loop`, `unsafe-iterators`, `consistent-return`), warnings reales visibles (`unused-variable`, `unused-parameter`, `unreachable-code`, `case-sensitivity`, `no-regex-duplicates`), solo estilo preexistente apagado; los 2 `BSLINT1003` reales de `Iptv.brs:785-786` quedaron corregidos (`start1 = 0`, `stop1 = 0`).
  - **Poda de `images/s/` verificada manualmente:** auditoria exhaustiva contra todas las llamadas literales y dinamicas (`Replace("/images/", "/images/s/")` en `StreamsScreen`, `ActionSheet`, `PartyPanel`, `NavRail`, `DetailsScreen`, `PlayerScreen`, `PlayerExtras`, `SettingsScreen`, `MetaTask`): los 66 iconos conservados cubren el 100% de las referencias activas; 346 variantes huerfanas eliminadas (`-222,627` bytes).
  - `manifest:10` actualizado a `splash_min_time=0`.

---

## 2. Evidencia Final de CI (`08ba9095`)

Comando ejecutado: `npm ci --ignore-scripts && npm run ci`.

| Gate | Resultado | Evidencia |
|---|---|---|
| `npm run lint` (`bsc` + plugin `bslint`) | **PASS** | `0` errores (`0` `BS1140`) |
| `npm run bs1140` | **PASS** | `0` `BS1140`, `0` otros errores |
| `npm run lint:style` (`bslint`) | **PASS** | `0` errores, warnings informativos `1005`/`1006` |
| `locale/*.json` | **PASS** | `11` archivos, `1,339` claves consistentes |
| `ids XML` | **PASS** | `52` componentes, `443` usos (`0` colisiones) |
| `grafo scripts` | **PASS** | `52` XML, todos los `onUnmount`/`onMount` declarados, `UtilPure` 0 deps |
| `fase 3A estatico` | **PASS** | **`0` `<Video>` en XML, `0` `uiAct`, `0` `Flush()` fuera de `Store.brs`** |
| Suites `brs-node --no-sg` | **PASS** | **11 suites, 889 verificaciones** |
| `npm run package` | **PASS** | `dist/nuvio-roku.zip`: **380 archivos, `1,320,880` bytes (`1.26 MiB`) < `4 MiB`**, incluye `web/index*.html` |

---

## 3. Decision de Secuencia: Probar en TV Fisica Antes de Lanzar 3B

**Veredicto del lead:** **PROBAR PRIMERO EN LA ROKU TV FISICA DEL OWNER CON EL ZIP ACTUAL (`1.26 MiB`) ANTES DE LANZAR 3B (`deepseek-i18n-fanin`).**

Motivos tecnicos:
1. Ya acumulamos 7 fases integradas (CI, quick wins, render/memoria, `0 BS1140`, Store/SWR/HTTP, shell lazy, `0` `<Video>` al arranque, `0` `Flush()` en UI, `0` `uiAct`, IPTV Home cacheado, `bslint` y poda de assets de `1.78 MiB` a `1.26 MiB`) sin una sola ejecucion en hardware real.
2. `3B` (romper el fan-in de 33 scripts de `MainScene.xml` y refactorizar `I18n.brs` a `I18nService` + retirar `m.global.storeFiles`) es el refactor estructural de mayor riesgo de regresiones en SceneGraph; ejecutarlo sin linea base ni humo en la TV del owner dificultaria aislar cualquier bug.
3. La primera corrida en TV entregara telemetria real (`profile=low|mid|high`, `GetChannelMemoryLimit()`, `AppLaunchComplete`, `ttff`, RAM libre) para calibrar `DeviceProfile` y medir si `3B` sigue siendo necesario y en que prioridad.

### 3.1 Ruta exacta del `.zip` y comando de sideload

- **Generar/verificar paquete localmente en el worktree:**
  ```bash
  cd /home/sistver/orca/workspaces/nuvio-roku/nuvio-roku-neon-lead
  npm run package
  ```
- **Archivo `.zip` listo para sideload:**
  `/home/sistver/orca/workspaces/nuvio-roku/nuvio-roku-neon-lead/dist/nuvio-roku.zip` (`1,320,880` bytes / `1.26 MiB`, 380 archivos).
- **Sideload por navegador o `curl` (con Developer Mode activo en la Roku TV):**
  - Navegador: abrir `http://<IP_ROKU_TV>` -> usuario `rokudev` -> subir `dist/nuvio-roku.zip` -> *Install*.
  - CLI (`curl`):
    ```bash
    curl --digest -u rokudev:<PASSWORD_DEV> -F "mysubmit=Install" \
      -F "archive=@/home/sistver/orca/workspaces/nuvio-roku/nuvio-roku-neon-lead/dist/nuvio-roku.zip" \
      http://<IP_ROKU_TV>/plugin_install
    ```
- **Consola de logs en vivo (sin disco en UI):** `telnet <IP_ROKU_TV> 8085` (y web movil en `http://<IP_ROKU_TV>:8888`).

### 3.2 Checklist breve de humo para la TV del owner (10-15 min)

1. **Arranque y telemetria:** anotar tiempo de arranque, confirmar sin flash negro molesto (`splash_min_time=0`), y capturar de telnet `:8085` la linea `start ... profile=low|mid|high ... limit=... used=...%`.
2. **Navegacion y z-order:** abrir Home, pulsar Izquierda para abrir `NavRail`, abrir **Ajustes** y pulsar Izquierda (verificar que `NavRail` aparece **encima** de Ajustes y no tapado), cambiar `Rendimiento` a `Ligero`, cerrar/reabrir la app y confirmar que `Ligero` persiste tras reinicio.
3. **Scroll, tarjetas e iconos:** recorrer 5+ filas en Home, Buscar (confirmar carga de `MiniKeyboard` y que no hay iconos en blanco en `NavRail`, Ajustes, Detalles ni `ActionSheet`).
4. **Flujo de reproduccion y `PlayerScreen` lazy:** abrir Detalles -> Fuentes -> Reproducir una pelicula/episodio (confirmar `PlayerScreen` se ve encima de Detalles/Fuentes y `ActionSheet` de subtitulos/audio/fuentes aparece encima del video), anotar linea `ttff total=...ms route=...` en `:8085`, pausar, salir y reabrir otro titulo (verificar 0 freezes y que el progreso se guardo).
5. **Trailers y memoria:** probar 1 trailer desde Detalles, navegar 5 ciclos Home -> Detalles -> Player -> Home y revisar en `:8085` si hubo `memory warning` / `memory released` o `stall >2000ms` (0 crashes).
6. **Web movil `:8888` y (si usa IPTV) fila Home:** abrir `http://<IP_ROKU_TV>:8888` desde el telefono para confirmar `web/index*.html`, y en edicion IPTV comprobar fila de canales en Home y apertura/cierre de `LiveScreen` con `NavRail` visible encima.

---

## 4. Fronteras Confirmadas para Fase 3B (`deepseek-i18n-fanin`, post-humo TV)

Una vez validado el humo en TV (y absorbido cualquier hotfix de hardware), `3B` puede ejecutarse con estas fronteras sobre el HEAD de `JoshRob297/nuvio-roku-integration`:

- **Propiedad exclusiva de 3B:**
  - `components/MainScene.xml` (reducir fan-in de 33 `<script>` a `<= 16` sacando logica de controladores/red que no debe vivir en el scope raiz, empezando por desacople de `Http`/`Debrid`/`Plex`/`Cloud`/`Servers` o pantallas dedicadas).
  - `components/I18n.brs` + nuevo `components/services/I18nService.*` (singleton/particion para eliminar copia profunda de `m.global.i18n` ~100 KB en pantallas grandes, conservando `L()` y 11 `locale/*.json`).
  - `components/MainScene.brs` + `components/Store.brs` + `components/tasks/StoreIndexTask.*` (retirar `m.global.storeFiles` y `storeIndexReady` de `m.global` si la cache local + `StoreWriteTask` lo cubren por completo).
  - Tests nuevos en `tests/test_i18n_service.brs` + registro en `tests/run.js`, y doc `docs/PHASE3B_I18N_FANIN.md`.
- **Restricciones de 3B:** mantener `0` `BS1140`, `0` colisiones XML, `0` `<Video>` en XML, `0` `uiAct`, `0` `Flush()` fuera de `Store.brs`, `bslint` en 0 errores y `.zip <= 1.5 MiB`; no hacer push a `upstream` ni abrir PRs.
