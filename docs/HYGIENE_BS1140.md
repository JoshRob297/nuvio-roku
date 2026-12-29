# Higiene de modulos: cierre de BS1140 y colisiones XML (Fase 2A)

- **Rama de trabajo:** `JoshRob297/nuvio-roku-ds-hygiene` (parte de `JoshRob297/nuvio-roku-integration`, commit `29dd8b19`).
- **Alcance:** eliminar los `98` errores `BS1140`, las `3` colisiones de `id` XML preexistentes y activar el gate estricto en `0`.
- **Restricciones respetadas:** sin cambios de features/branding, sin tocar `main` ni upstream, sin push ni PRs.

---

## 1. Linea base (antes)

Comando ejecutado en el worktree limpio:

```bash
npm ci --ignore-scripts && npm run ci
```

| Gate | Antes |
|---|---|
| `npm run lint` (`bsc`, `ignoreErrorCodes: [1140]`) | PASS (ocultando deuda) |
| `npm run bs1140` | 98 `BS1140`, baseline 98, 0 otros errores |
| `locale/*.json` | PASS, 11 archivos, 1339 claves |
| `ids XML` | PASS con 3 colisiones allowlisteadas |
| Suites `brs-node --no-sg` | PASS, 6 suites, 701 verificaciones |
| `npm run package` | PASS, `dist/nuvio-roku.zip` 1,827,097 bytes (1.74 MiB), 722 archivos |

Distribucion de los `98` `BS1140` (todos `Cannot find function`):

| Archivo | Cantidad | Funcion faltante |
|---|---:|---|
| `components/Util.brs` | 68 | `L` |
| `components/Debrid.brs` | 13 | `Http_Request` |
| `components/Plex.brs` | 6 | `Http_Request` |
| `components/Cloud.brs` | 5 | `Http_Request` |
| `components/Servers.brs` | 3 | `Http_Request` |
| `components/Vod.brs` | 2 | `Catalog_ItemData` |
| `components/Account.brs` | 1 | `Mdb_Token` |

Colisiones XML preexistentes:

- `components/MainScene.xml`: instancia `<ListScreen id="list">` contra `LabelList id="list"` interno de `ListScreen.xml`.
- `components/MainSceneBase.xml`: mismo caso.
- `components/views/PlayerScreen.xml`: instancia `<ActionSheet id="panel">` contra `Group id="panel"` interno de `ActionSheet.xml`.

---

## 2. Causa raiz y solucion

`bsc` valida cada `<component>` XML como un scope BrightScript independiente con los `<script>` declarados en ese XML. `BS1140` aparecia cuando un script incluido llamaba a una funcion global cuyo archivo no estaba en el scope:

1. **`Util.brs` (68 errores de `L`):** `components/Util.brs` mezclaba helpers puros con funciones que llaman a `L()` (`I18n.brs`). `ReminderCard.xml` incluia solo `Util.brs` sin `I18n.brs`; al ser `Util.brs` un unico archivo, bsc marcaba todas las llamadas a `L` del archivo. Se dividio en dos modulos:
   - `components/UtilPure.brs` (883 lineas, 74 funciones): helpers de tipos/strings/Unicode, imagenes/URLs, numeros/JSON, regex cacheada (`Re_Get`), lenguajes puros (`Lang_Norm`, `Lang_Variant`, `Lang_Resolve`, etc.), deteccion de subtitulos, logging en memoria, pantalla/perf basicos. Cero dependencias de `I18n`, `Store`, `Http` o UI; no llama a `L` ni a funciones de `UtilApp`.
   - `components/UtilApp.brs` (173 lineas, 11 funciones): funciones que requieren `L` o dependen de el (`TypeLabel`, `TypePlural`, `Device_AudioSummary`, `Device_Summary`, `Lang_Name`, `Fmt_Clock`, `Sub_FormatLabel`, `Sub_NormalizeTrack`, `Sub_MergeInto`, `Fmt_Date`, `Screen_Hint`). Requiere `I18n.brs` + `UtilPure.brs` en el scope.
   - Se conservan todos los nombres publicos y firmas; no se agrego capa wrapper.
   - `components/Util.brs` se elimino para evitar definiciones duplicadas entre scopes.
   - Incluye `UtilPure.brs` donde hacia falta; `UtilApp.brs` solo en los 15 XML que realmente invocan funciones de aplicacion. Se retiro el include de `Util.brs` en `ProfilePin.xml` (no usaba ninguna funcion de Util; solo `L` de `I18n.brs`).

2. **`Debrid`/`Plex`/`Cloud`/`Servers` (27 errores de `Http_Request`):** `MainScene.xml` y `MainSceneBase.xml` incluyen esos modulos pero no `Http.brs`. Se agrego `pkg:/components/Http.brs` a ambos XML.

3. **`Account.brs` (1 error de `Mdb_Token`):** `Account.brs` se incluye en `PartyTask.xml` y `ServerTask.xml` sin `Mdb.brs`. Se agrego `pkg:/components/Mdb.brs` a ambos.

4. **`Vod.brs` (2 errores de `Catalog_ItemData`):** `Vod.brs` se incluye en `IptvTask.xml`, `MetaTask.xml`, `ServerTask.xml` y `StreamTask.xml` sin `Content.brs` (que define `Catalog_ItemData`). Se agrego `pkg:/components/Content.brs` a esas 4 tareas; como `Catalog_ItemData` usa `TypeLabel`, tambien se agrego `UtilApp.brs` a esas 4 tareas (las 4 ya incluyen `I18n.brs` y `UtilPure.brs`).

No se uso `ignoreErrorCodes` para ocultar nada: se elimino la clave completa de `bsconfig.json`.

---

## 3. Grafo de includes resultante

- `components/UtilPure.brs`: 33 XML (antes `Util.brs` estaba en 34 XML).
- `components/UtilApp.brs`: 15 XML, siempre junto a `I18n.brs` y `UtilPure.brs`:
  - `components/MainScene.xml`, `components/MainSceneBase.xml`
  - `components/tasks/AccountTask.xml`, `CatalogTask.xml`, `DiscoverTask.xml`, `IptvTask.xml`, `MetaTask.xml`, `PartyTask.xml`, `SearchTask.xml`, `ServerTask.xml`, `StreamTask.xml`, `SubtitleTask.xml`
  - `components/views/DetailsScreen.xml`, `LiveScreen.xml`, `PlayerScreen.xml`
- XML que dejaron de incluir utilidades: `components/views/ProfilePin.xml` (solo necesita `Config.brs` + `I18n.brs`).
- `Http.brs` agregado a `MainScene.xml` y `MainSceneBase.xml`.
- `Mdb.brs` agregado a `PartyTask.xml` y `ServerTask.xml`.
- `Content.brs` agregado a `IptvTask.xml`, `MetaTask.xml`, `ServerTask.xml` y `StreamTask.xml` (y `UtilApp.brs` quedó en esas 4).
- Invariante automatizada en `tests/run.js`: todo XML con `UtilApp.brs` debe declarar `I18n.brs` y `UtilPure.brs`; `UtilPure.brs` no puede llamar a `L` ni a funciones de `UtilApp`; no puede quedar `Util.brs` referenciado.

---

## 4. Colisiones XML renombradas

| Archivo | Cambio | Referencias actualizadas |
|---|---|---|
| `components/MainScene.xml` | `<ListScreen id="list">` -> `id="listScreen"` | `components/MainScene.brs:21` (`findNode("listScreen")`, propiedad `m.list` intacta) |
| `components/MainSceneBase.xml` | `<ListScreen id="list">` -> `id="listScreen"` | Comparte `MainScene.brs` |
| `components/views/PlayerScreen.xml` | `<ActionSheet id="panel">` -> `id="actionPanel"` | `components/views/PlayerScreen.brs:46` (`findNode("actionPanel")`, propiedad `m.panel` intacta) |

No se renombraron ids internos que no colisionaban (`LabelList id="list"` en `ListScreen.xml`, `Group id="panel"` en `ActionSheet.xml`, `Poster id="panel"` en `NavRail.xml`, ni los `id="list"` internos de `DiscoverBar`/`RecentSearches`/`SourcesPanel`). Se verifico con busqueda global que no existieran otras referencias externas a los ids renombrados.

---

## 5. Gate, tests y documentacion de cambios

- `bsconfig.json`: eliminado `"ignoreErrorCodes": [1140]`.
- `tools/bs1140.mjs`: `BASELINE = 0`; el gate exige exactamente `0` `BS1140` y `result.status = 0` de `bsc`. Cualquier error falla.
- `tests/run.js`:
  - `KNOWN_XML_COLLISIONS` vaciado (0 colisiones permitidas).
  - `core` usa `UtilPure.brs` + `UtilApp.brs`; se agrego suite `test_util_pure.brs` cargando solo `UtilPure.brs` + `assert.brs` (sin `Config`, `I18n` ni `UtilApp`).
  - Nueva validacion estatica `grafo scripts` (UtilPure sin dependencias, UtilApp con I18n+UtilPure, scripts existentes, sin duplicados, sin `Util.brs`, sin `BS1140` ignorado en `bsconfig.json`).
- `tests/test_util_pure.brs` (nueva, 48 verificaciones): cubre tipos/conversion, ratings/imagenes/URLs, numeros/JSON, texto/Unicode, formatos/addon, funciones puras de `Lang_*`, subtitulos, `Re_Get` (cache, reuso, tope 64), `Screen_Rect`.
- `tests/test_util.brs`: comentario de cabecera actualizado a `UtilPure.brs + UtilApp.brs`.

---

## 6. Resultados despues

Comando ejecutado:

```bash
npm run ci
```

| Gate | Despues |
|---|---|
| `npm run lint` (`bsc`, sin `ignoreErrorCodes`) | PASS, 0 errores |
| `npm run bs1140` | PASS, 0 `BS1140`, 0 otros errores, gate 0 estricto |
| `locale/*.json` | PASS, 11 archivos, 1339 claves |
| `ids XML` | PASS, 52 componentes, 522 usos, 0 colisiones |
| `grafo scripts` | PASS, 52 XML, UtilPure sin dependencias |
| Suites `brs-node --no-sg` | PASS, 7 suites, 749 verificaciones |
| `npm run package` | PASS, `dist/nuvio-roku.zip` 1,827,989 bytes (1.74 MiB) < 4 MiB, 723 archivos |

Verificacion del paquete: contiene `manifest`, `web/index.html`, `web/index-en.html`, `web/index-pt.html`, `components/UtilPure.brs` y `components/UtilApp.brs`; no contiene `components/Util.brs`.

Archivos de codigo/config tocados (resumen):

- Nuevos: `components/UtilPure.brs`, `components/UtilApp.brs`, `tests/test_util_pure.brs`, este documento.
- Eliminado: `components/Util.brs`.
- Modificados: `bsconfig.json`, `tools/bs1140.mjs`, `tests/run.js`, `tests/test_util.brs`, `components/MainScene.brs`, `components/views/PlayerScreen.brs`, y 33 XML de componentes/tareas/vistas (includes de scripts y los 3 ids renombrados).

---

## 7. Estado de `bslint` (evaluacion, no activado en el gate)

Para evaluar `@rokucommunity/bslint 0.8.50` se uso un `bsconfig` temporal con `"plugins": ["@rokucommunity/bslint"]` (sin persistir cambios en el repo):

```bash
# archivo temporal con plugins agregado a bsconfig.json
node_modules/.bin/bslint --project .tmp-bslint.json
```

Resultado actual con reglas por defecto: **531 errores + 25 warnings**.

| Codigo | Cantidad | Severidad | Nota |
|---|---:|---|---|
| `BSLINT3014` | 523 | error | estilo (comas en AA) preexistente |
| `BSLINT3005` | 3 | error | estilo (`then` en bloque) preexistente |
| `BSLINT3007` | 2 | error | estilo (parentesis en condicion) preexistente |
| `BSLINT3017` | 1 | error | estilo (salto de linea final) preexistente en `PlayerDataTask.brs` |
| `BSLINT1003` | 2 | error | `Iptv.brs:818`: `start1`/`stop1` sin asignar en todas las rutas |
| `BSLINT1005` | 19 | warning | variable asignada sin usar |
| `BSLINT1006` | 6 | warning | parametro sin usar |

- Los 132 `BSLINT1001/1002` que se documentaban antes ya no aparecen tras resolver los `98` `BS1140` (eran simbolos/funciones sin resolver del mismo acoplamiento de scopes).
- Quedan solo **2 errores de logica preexistentes** (`BSLINT1003` en `Iptv.brs:818`) mas warnings de variables/parametros sin uso y 529 errores de estilo.
- **No se activo `bslint` en `npm run ci`** para no bloquear la integracion por ruido masivo de estilo ajeno a esta fase.
- Ruta recomendada para Fase 2: (1) corregir los 2 `BSLINT1003` en `Iptv.brs`; (2) activar `bslint` con reglas de estilo apagadas o en `warn` para vigilar strictness (`assign-all-paths`, `consistent-return`, etc.); (3) decidir por separado si se hace un barrido de estilo (`BSLINT3014`/`3005`/`3007`/`3017`) o se fija configuracion que lo ignore.

---

## 8. Riesgos y pendientes para TV real

- **Sin validacion SceneGraph real:** `brs-node --no-sg` no instancia XML ni prueba `findNode`. En la Roku TV se debe humear: abrir `ListScreen` desde `MainScene` (buscar/categoria) y abrir el `ActionSheet` del `PlayerScreen` (subtitulos/audio/fuentes) para confirmar que los ids renombrados (`listScreen`, `actionPanel`) resuelven sin `invalid`.
- **Mayor bytecode en 4 tareas:** `IptvTask`, `MetaTask`, `ServerTask` y `StreamTask` ahora cargan `Content.brs` (y `UtilApp.brs`) para resolver `Catalog_ItemData`/`TypeLabel`. El fix es real y elimina un crash latente si `Vod.brs` llamaba a `Catalog_ItemData` en esas tareas, pero aumenta el scope; validar memoria/arranque en TV y considerar mover `Catalog_ItemData`/helpers de poster a un modulo mas pequeno en Fase 2/3 si molesta.
- **`Http.brs` en `MainScene`:** agrega ~165 lineas al scope de UI para que `Debrid`/`Cloud`/`Plex`/`Servers` resuelvan `Http_Request`. Es necesario mientras esos modulos sigan dentro de `MainScene`; con la reduccion de fan-in de Fase 2C/3 deberia revisarse.
- **Fan-in no reducido todavia:** `MainScene.xml`/`MainSceneBase.xml` pasan de 29 a 31 `<script>` (split de Util + `Http.brs`). El objetivo de <= 12 scripts sigue siendo tarea de Fase 2C/3.
- **`MainSceneBase.xml`:** se actualizo por paridad con `MainScene.xml` (incluye `UtilPure`/`UtilApp`, `Http.brs` y `id="listScreen"`), aunque su consolidacion/eliminacion corresponde a Fase 3.
- **`bslint`:** queda pendiente de activacion controlada en Fase 2 (ver seccion 7); no afecta el gate actual.
- **Documentacion previa:** `docs/CI_TESTING.md` conserva cifras historicas de Fase 0/1 (98 `BS1140`, 3 colisiones, `Util.brs`); actualizar al integrar esta rama si Neon lo considera necesario.
