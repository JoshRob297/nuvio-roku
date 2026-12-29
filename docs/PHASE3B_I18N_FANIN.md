# Fase 3B - Reduccion de fan-in de `MainScene.xml`, i18n particionado y salida de `storeFiles`

- **Rama:** `JoshRob297/nuvio-roku-ds-i18n-fanin` (base `JoshRob297/nuvio-roku-integration` HEAD `7d2197f1`).
- **Alcance:** reducir compilacion/VM de `MainScene`, eliminar la copia completa de `m.global.i18n` en pantallas/tareas secundarias y retirar `m.global.storeFiles`/`storeIndexReady`.
- **Sin cambios en:** `components/Config.brs`, `components/Playback.brs`, `components/PlayerScreen.*`, `components/Streams.brs`, `components/views/StreamsScreen.brs`, `components/Http.brs`, `components/tasks/CatalogTask.*`, `components/tasks/StreamTask.*`, `components/tasks/StoreWriteTask.*`, `components/tasks/ProgressSaveTask.*`, `docs/INTEGRACION_POLISH_TV.md` ni overlay de Config.
- **Nota de frontera:** `source/main.brs` se toco de forma minima e imprescindible para (1) quitar `storeIndexReady`/`storeFiles` de `m.global` y (2) construir las particiones `i18n_<Componente>` antes de crear la escena. Sin ese archivo no es posible retirar los campos globales ni preparar i18n antes de los `init()` de los hijos de `MainScene`.

---

## 1. Metricas antes / despues

| Metrica | Antes (`7d2197f1`) | Despues | Evidencia |
|---|---:|---:|---|
| `<script>` en `components/MainScene.xml` | **33** | **16** | `components/MainScene.xml:10-25` |
| Referencias `storeFiles` / `storeIndexReady` en `components/` + `source/` | **18** | **0** | check `fase 3B estatico` en `tests/run.js` |
| Lecturas directas `m.global.i18n` en componentes | `components/I18n.brs:10` en cada VM que llama `L()` | **0** en componentes (solo helper `I18n_ServiceTable`) | `components/services/I18nService.brs`, `tests/run.js` |
| XML con `I18n.brs` | 40 (MainScene + 39 componentes/tareas) | 40 (MainScene conserva tabla completa; 39 usan particion) | `assets/i18n_partitions.json` |
| Entradas de diccionario copiables por VM secundaria | 1339 (~77.5 KB texto `en.json`, hasta ~117 KB en otros idiomas) | 1-194 segun namespace; vistas 18 con 500 claves totales (max 172 en `PlayerScreen`) | `assets/i18n_partitions.json` (46,575 bytes JSON) |
| `m.global` con diccionarios grandes | `i18n` (~77-117 KB) + `storeFiles` | solo `i18n` completo para MainScene + 39 particiones pequenas (~63 KB sumadas en texto) | `source/main.brs:6-31` |
| `.zip` local con Config overlay | 1,325,210 bytes / 380 archivos (baseline del worktree) | **1,327,531 bytes / 370 archivos** (1.27 MiB) con Config overlay | `npm run package:local` |

---

## 2. Fan-in de `MainScene.xml` (33 -> 16)

### 2.1 Modulos de red/controladores sacados del scope raiz

Se sacaron de `MainScene.xml` los modulos que no deben vivir en la VM raiz:

- `Http.brs`, `Debrid.brs`, `Cloud.brs`, `Servers.brs`, `Plex.brs`: siguen existiendo para las `Task` que ya los incluian (`AccountTask`, `CloudTask`, `ProbeTask`, `StreamTask`, `ServerTask`, `CatalogTask`, entre otras). `MainScene` ya no compila `Http_Request` ni las funciones de red Debrid/Plex/Cloud/Servers.
- La UI de `MainScene` solo necesitaba helpers puros de esos modulos (`Deb_Key/Name/Connected/Active/Num`, `Cloud_Providers/Connected/Size`, `Srv_Kinds/KindName/List/Save/Find/Put/Remove/GridKey/FromKey`). Viven como bloque compacto en `components/Settings.brs:1390-1551` y conservan nombres/firmas.
- `Ratings.brs` se movio a `components/Store.brs:1967-2060` (persistencia en Store; `Rate_Keys` usa `Rate_NumId` local para no depender de Debrid). Se actualizo `components/tasks/AccountTask.xml` (ya no incluye `Ratings.brs`).

### 2.2 Consolidacion de controladores de UI (misma VM de MainScene, menos archivos `<script>`)

Se fusionaron archivos que solo incluia `MainScene.xml` (o task + MainScene) en bundles de dominio, sin cambiar firmas ni anadir VMs:

| Archivo fusionado | Destino | Motivo |
|---|---|---|
| `HomeBuild.brs` | `components/Content.brs:391` | helpers de filas Home/Continue; `CatalogTask.xml` ya no lo incluye (queda en `Content.brs`). |
| `Discover.brs` + `LiveUi.brs` | `components/Pages.brs:787`, `components/Pages.brs:1196` | controladores de paginas Home/Discover/Live que solo corrian en MainScene. |
| `Sheet.brs` + `Party.brs` + `VodUi.brs` + `RatingsUi.brs` + `CloudUi.brs` | `components/Menus.brs:553`, `:828`, `:1370`, `:1444`, `:1539` | rutas de overlays/menus/acciones que solo incluia MainScene. |
| `Auth.brs` + `Connected.brs` | `components/Settings.brs:1552`, `:1657` | flujos de ajustes/cuentas que solo incluia MainScene. |
| `IptvLists.brs` | `components/IptvPrefs.brs:254` | helpers IPTV; se quito `IptvLists.brs` de `IptvTask.xml`/`ServerTask.xml`/`MainScene.xml` (todos ya incluyen `IptvPrefs.brs`). |

`Mask.brs` se retiro solo de `MainScene.xml` (las vistas lo conservan). El unico uso en `MainScene` era `Mask_Caps(..., force=true)` para los bordes del GIF; se reemplazo por `Gif_Caps()` local en `components/MainScene.brs:2772` (misma salida de 4 caps) y `Mask_Global()` sigue en `Store.brs`.

### 2.3 Lista final de scripts de `MainScene.xml` (16)

1. `Config.brs`
2. `services/I18nService.brs`
3. `I18n.brs`
4. `UtilPure.brs`
5. `UtilApp.brs`
6. `core/DeviceProfile.brs`
7. `ui/Router.brs`
8. `Store.brs`
9. `Content.brs`
10. `Streams.brs`
11. `MainScene.brs`
12. `Pages.brs`
13. `Playback.brs`
14. `Menus.brs`
15. `Settings.brs`
16. `IptvPrefs.brs`

Orden de dependencias respetado (`Config` -> `I18nService` -> `I18n` -> `UtilPure` -> `UtilApp`; `UtilPure` sigue sin dependencias de i18n/Store/Http).

---

## 3. I18nService / particiones de traduccion

### 3.1 Mecanismo

- `components/services/I18nService.brs` (nuevo):
  - `I18n_ServiceField(name)` -> `i18n_<Componente>`.
  - `I18n_ServiceRead(globalNode, field)` lee un campo del nodo global (o mock AA en tests) sin copiar otros campos.
  - `I18n_ServiceTableNamed(globalNode, name)` / `I18n_ServiceTable(globalNode, topNode)`: usa `m.top.subtype()` para leer la particion `i18n_<Componente>`; si no existe cae a `i18n` completa (solo `MainScene` no tiene particion).
  - `I18n_Subset(full, keys)` helper puro de particion.
- `components/I18n.brs:4-10`: `L(text)` ahora hace `m.i18n = I18n_ServiceTable(m.global, m.top)` y mantiene cache por VM e invalidacion por `m.i18n = invalid` (contrato de `test_i18n.brs` intacto). `L_Texts`, `Ui_LangCodes/Names/Resolve` sin cambios.
- `source/main.brs:6-31`: lee `pkg:/assets/i18n_partitions.json` una vez al arranque y agrega a `m.global` un campo `i18n_<Componente>` (AA pequeno) por cada namespace; `m.global.i18n` sigue con la tabla completa para `MainScene`. En idioma `es` (tabla vacia) no se crean particiones.
- `assets/i18n_partitions.json`: 39 namespaces (todos los componentes/tareas con `I18n.brs` excepto `MainScene`), 1981 entradas, 46,575 bytes. Las claves se derivan de los literales `L("...")` de los scripts incluidos por cada XML, de las claves de meses de `UtilApp` y de los textos XML usados por `L_Texts` (`DetailsScreen`, `PlayerScreen`, `ProfilePicker`, `ProfilePin`, `TrailerPlayer`).
- Todos los XML que incluyen `I18n.brs` incluyen ahora `services/I18nService.brs` (40 XML; comprobado por el check estatico).
- `locale/*.json` (11 archivos, 1339 claves) no se tocaron.

### 3.2 Cobertura y mantenimiento

- El check `fase 3B estatico` de `tests/run.js:265-364` verifica que cada componente secundario con `I18n.brs` tenga particion en `assets/i18n_partitions.json`, que la particion no sea el diccionario completo y que ninguna clave literal/`L_Texts` quede fuera. Si se agrega un `L("...")` nuevo, CI falla hasta actualizar la particion.
- No hay llamadas `L()` con argumento dinamico en pantallas/tareas (solo `UtilApp` usa `L(months[mIndex])`, cubierto con las 12 claves de meses). `MainScene` conserva la tabla completa por si el codigo fusionado arma textos dinamicamente.

### 3.3 Memoria esperada

- Antes: cada VM que llamaba `L()` (vistas como `PlayerScreen`, `DetailsScreen`, `LiveScreen`, `NavRail`, `Settings` y tareas) copiaba el diccionario completo en su `m.i18n` al primer uso (77 KB en `en`, ~100+ KB en otros).
- Ahora: `MainScene` copia la tabla completa una vez (comportamiento previo); cada vista/tarea copia solo su particion (2-7 KB tipico; max ~7.3 KB en `ServerTask`), cacheada igual en `m.i18n`.

---

## 4. `m.global.storeFiles` / `storeIndexReady` retirados

### 4.1 Cambios

- `source/main.brs`: se elimino `Index_BootStoreFiles()` y los campos globales `storeIndexReady`/`storeFiles`. El escaneo inicial de arranque ahora lo hace solo `StoreIndexTask` en el hilo Task.
- `components/Store.brs`:
  - El indice vive por VM en `m.stFiles` / `m.stIndexReady` (sin `m.global`): `St_ApplyFileIndex` (`:1481`), `St_FileIndexSet` (`:1503`), `St_IndexSeed` (`:1519`), `St_IndexReady` (`:1527`), `St_FileIndexed` (`:1532`).
  - `St_IndexSeed(files, ready)` fusiona el resultado de `StoreIndexTask` conservando como mas nuevos los cambios locales (acks/escrituras previas), replicando la precedencia anterior.
  - `St_UiFs()` (`:1543`) y `St_FileKnown(name, path)` (`:1555`) permiten comprobar existencia en UI mientras el indice aun no esta listo (o cuando una Task escribe un archivo fuera de `StoreWriteTask`, p.ej. `iptv_home_*` de `IptvTask`) y auto-corrigen el indice con `St_FileIndexSet`; se evitan errores `ReadAsciiFile: file open for read failed`.
  - `St_ReadFile` (`:1588-1626`) siempre intenta el fallback de rutas con `roFileSystem.Exists` cuando el indice no conoce la clave, de modo que escrituras directas de Tasks (`AccountTask`, `IptvTask`, etc.) sigan siendo visibles sin reiniciar y sin spam de logs.
  - En Tasks (`St_IsTask()`) `St_FileIndexSet` solo marca `m.stIdxDirty`; `StoreWriteTask`/`ProgressSaveTask` lo devuelven en `ack.files` y la UI lo aplica con `St_ApplyFileIndex` como antes.
- `components/MainScene.brs`: `init()` inicializa el indice local con `St_IndexSeed({}, false)` (`:122`); `onStoreIndexDone()` (`:734-747`) hace `St_IndexSeed(files, true)` y conserva `St_Bump()`/log de error.
- `components/tasks/StoreIndexTask.brs`: contrato `result: { files, error }` intacto; comentario actualizado para documentar que MainScene guarda el resultado en su Store local.
- `components/IptvPrefs.brs:237-245`: `Iptv_HomeCacheRead()` usa `St_FileKnown(key, path)` (funciona en MainScene con indice, en LiveScreen con VM propia y en Tasks).
- `tests/test_i18n_service.brs` cubre `St_IndexSeed`, `St_FileIndexed`, `St_FileIndexSet`, `St_ApplyFileIndex` y `St_FileKnown` sin `m.global.storeFiles`.

---

## 5. Verificacion ejecutada

### 5.1 CI completo

Comando: `npm ci --ignore-scripts && npm run ci` (sin secretos):

| Gate | Resultado |
|---|---|
| `bsc` (`npm run lint`) | PASS, 0 errores |
| `npm run bs1140` | PASS, `0` `BS1140`, `0` otros errores |
| `bslint` (`npm run lint:style`) | PASS, 0 errores (warnings preexistentes `BSLINT1005/1006`) |
| `locale/*.json` | PASS, 11 archivos, 1339 claves |
| IDs XML | PASS, 52 componentes, 444 usos, 0 colisiones |
| Grafo scripts | PASS, 52 XML, `UtilPure` sin dependencias, `I18nService` presente |
| Fase 3A estatico | PASS, 0 `<Video>` XML, 0 `uiAct`, 0 `Flush()` fuera de `Store.brs` |
| Fase 3B estatico | PASS, MainScene 16 scripts, 0 referencias `storeFiles`/`storeIndexReady`, 0 `m.global.i18n` directo, particiones i18n completas |
| Suites `brs-node --no-sg` | PASS, **15 suites, 1000 verificaciones** (incluye `test_i18n_service.brs`: 27) |
| `npm run package` | PASS, 1,327,312 bytes / 370 archivos |

### 5.2 Paquete local con Config overlay

Comando: `NUVIO_CONFIG_FILE=/home/sistver/.config/nuvio-roku/Config.brs npm run package:local`

- Ruta: `dist/nuvio-roku.zip`
- Archivos: 370
- Tamano: **1,327,531 bytes (1.27 MiB)** (limite 4 MiB, presupuesto 1.5 MiB)
- Config overlay: activo, `components/Config.brs` sustituido en el zip (778 bytes), sin valores de claves en logs.
- SHA-256: `85fd53717c550b18053faa145235f2fddf0f2bd414a5977ddbc733082c97d6ac`

---

## 6. Riesgos, decisiones y pendientes de humo en TV

### 6.1 Decisiones

- Se prefirio particiones deterministas en `assets/i18n_partitions.json` sobre `callFunc` por traduccion: evita serializacion por cada `L()` y funciona en `init()` de vistas hijas sin depender de que el servicio ya este montado. El contrato publico `L()` y los 11 `locale/*.json` quedan intactos.
- Se consolido el fan-in a 16 fusionando controladores que ya compartian VM con `MainScene` y sacando los modulos de red (que las Tasks ya cargan por su cuenta). No se tocaron `Playback.brs` ni las vistas criticas.
- El indice de archivos paso a ser estado local de cada VM de Store; para no perder visibilidad de escrituras directas de Tasks se agrego fallback `roFileSystem.Exists` + auto-curacion del indice.

### 6.2 Riesgos

- **i18n:** si un `L()` usa una clave dinamica nueva fuera de `MainScene`, la particion podria no contenerla y devolveria el texto original. El check estatico cubre literales, `L_Texts` y meses; revisar en PR cualquier `L(variable)`.
- **Store:** `St_ReadFile` ahora hace `Exists` en UI cuando la clave no esta en el indice; es una lectura de filesystem en Render Thread solo en el primer acceso de claves ausentes/escritas por Tasks. No hay escrituras ni `Flush()` en UI.
- **Consolidacion:** los archivos fusionados comparten scope con MainScene (sin cambio de comportamiento); si en el futuro se parte MainScene en varios nodos habra que redistribuir esas funciones.

### 6.3 Humo pendiente en TV fisica

1. **Arranque y navegacion:** Home, NavRail (textos traducidos), Detalles, Buscar/Discover, Biblioteca, Ajustes, Fuentes, Player y LiveScreen; confirmar sin overlays vacios ni errores en `:8085`.
2. **Cambio de idioma:** cambiar a `en`/`pt`/`fr`, reiniciar el canal y verificar textos en Home/NavRail/Detalles/Player/Ajustes y en tareas (`CatalogTask`/`ServerTask` con mensajes de estado).
3. **Persistencia y sync:** guardar progreso/Continue Watching, biblioteca, addons/perfiles, cambiar de perfil y reiniciar: los datos deben persistir y no aparecer `ReadAsciiFile: file open for read failed` en logs.
4. **Cuentas/servidores/cloud:** conectar/desconectar Debrid/Servidores (via `AccountTask`), abrir nube y calificaciones; confirmar que operaciones que antes resolvia el scope raiz siguen funcionando.
5. **IPTV:** carga de lista y fila TV en vivo del Home; abrir/cerrar `LiveScreen`; confirmar cache `iptv_home_<pid>.json` leido sin errores.
6. **Memoria:** medir en telnet `:8085` `start ... profile=... limit=...` y ciclos Home->Detalles->Player->Home; comparar con build previa.
