# CI y testing local

Fundacion de ingenieria del fork `nuvio-roku` v0.2.2 para validar cambios sin Roku fisico.
Todo corre con Node + dependencias fijadas en `package.json` / `package-lock.json`.

## Requisitos

- Node 22+ y npm 10+ (probado localmente con Node 26.1.0 / npm 11.13.0; CI usa Node 22).
- Sin secretos ni variables de entorno: los tests mockean red, registro y preferencias.

## Instalacion

```bash
npm ci --ignore-scripts
# o, en desarrollo:
npm install --no-audit --no-fund
```

## Comandos

| Comando | Que hace |
|---|---|
| `npm run lint` | `bsc --project bsconfig.json`; valida sintaxis/scopes del canal. Ignora `BS1140` como deuda inicial (ver abajo). |
| `npm run bsc` / `npm run typecheck` | Alias de `lint`. |
| `npm run bs1140` | Ejecuta `bsc` sin ignorar codigos y cuenta los `BS1140` reales. Falla si suben de 98 o si aparece cualquier otro codigo de error. |
| `npm test` | `node tests/run.js`: validaciones estaticas + 6 suites `.brs` en `brs-node --no-sg`. |
| `npm run package` / `npm run build` | Genera `dist/nuvio-roku.zip` (sideload Roku). Usa `components/Config.brs` del repo por defecto, o lo sustituye dentro del zip si se define `NUVIO_CONFIG_FILE`. Falla si falta `manifest`, faltan claves obligatorias o el zip llega a 4 MiB. |
| `npm run package:local` | Igual que `package`, pero exige `NUVIO_CONFIG_FILE` (`--require-config`) para evitar generar por error un zip local sin endpoints/claves de release. Ver `docs/RELEASE_CONFIG.md`. |
| `npm run ci` | `lint` + `bs1140` + `test` + `package`, igual que el workflow. |

## Que valida `npm test`

### Validaciones estaticas (Node)

- **`locale/*.json`**: JSON valido, raiz objeto, valores string no vacios, mismas 1339 claves que
  `en.json` en los 11 idiomas y mismos placeholders `{...}` por clave. (Actualmente: 0 problemas).
- **Ids de componentes XML**: detecta ids duplicados dentro de un mismo XML y colisiones entre el
  `id` asignado a una instancia de componente y un `id` interno del componente referenciado
  (`findNode` busca desde el propio nodo). Hay 3 colisiones preexistentes en v0.2.2, tratadas como
  deuda conocida y allowlisteadas en `tests/run.js`; cualquier colision nueva falla:
  - `components/MainScene.xml`: `<ListScreen id="list">` vs `LabelList id="list"` interno.
  - `components/MainSceneBase.xml`: mismo caso.
  - `components/views/PlayerScreen.xml`: `<ActionSheet id="panel">` vs `Group id="panel"` interno.
- **Empaquetado**: ejecuta `tools/package.mjs` a un destino temporal, verifica cabecera zip y
  tamano `< 4 MiB` (actual: 1,793,980 bytes / 1.71 MiB, 717 archivos).

### Suites unitarias (`tests/test_*.brs`)

Cada suite corre aislada con `brs-node 2.7.3 --no-sg`, usando `tests/support/assert.brs` y
`tests/support/mocks.brs` (red `Http_Request`/`Http_FetchJson`, `St_Pref`, `St_AddAddon`,
`St_Integrations`). Suites actuales (694 verificaciones locales):

- `test_addon.brs` (64): `components/Addon.brs` — nombre, extras requeridos, soporte por
  recurso/tipo/prefijo, URLs encoded, catalogo de busqueda, extraccion de URLs de colecciones e
  importacion JSON/remota simulada.
- `test_streams.brs` (157): `components/Streams.brs` — `Stream_Build` (headers proxy, hints,
  subtitulos, badges, chips, label), bytes/tamano, `Badge_Compact/Badge_Compile/Stream_Fusion`,
  `Stream_Chips`, ranking de audio, `Streams_AudioOrder`, `Autoplay_Prefer/Pick/Exclusion`,
  `Stream_Unplayable` con capacidades simuladas.
- `test_util.brs` (235): `components/Util.brs` — conversion de tipos, ratings, imagenes TMDB/GitHub,
  numeros/JSON, texto/limpieza Unicode, formatos de stream/URLs, idiomas (`Lang_*`), subtitulos
  (`Sub_*`), `Fmt_Date`, `Addon_ImdbId`, `Screen_Rect`.
- `test_debrid.brs` (139): `components/Debrid.brs` — proveedores, credenciales, form/magnet/URLs,
  mapeo TorBox cacheado, seleccion de archivos, `Deb_CheckCached` (TorBox con probe y Premiumize),
  device auth TorBox, validacion, parsers y errores con HTTP simulado.
- `test_store.brs` (69): `components/Store.brs` — normalizacion de URLs de addons, claves grandes,
  colores, listas copiadas, perfiles, claves de integraciones, `St_PlayerDefaults`, clamps y paths.
- `test_i18n.brs` (30): `components/I18n.brs` y `Config.brs` — `L()` lookup/fallback/cache/global
  invalido, codigos y nombres de idioma, resolucion de idioma y configuraciones vacias.

Los tests no requieren hardware Roku ni acceso a red.

## Empaquetado

`tools/package.mjs` arma el zip sideload con Node puro (sin dependencias externas, timestamps
fijos para salida reproducible):

- Incluye: `manifest`, `source/`, `components/`, `locale/`, `images/`, `assets/`, `web/`.
- Excluye: `tests/`, `tools/`, `docs/`, `node_modules/`, `.github/` y archivos de tooling.
- Overlay local opcional (`NUVIO_CONFIG_FILE` o `--config`): sustituye `components/Config.brs` unicamente dentro del zip generado, valida existencia/lectura/firma y verifica el contenido empaquetado sin imprimir claves. Ver `docs/RELEASE_CONFIG.md`.
- Valida `manifest` y claves `title`, `major_version`, `minor_version`, `build_version`.
- Falla si el zip resultante es `>= 4 MiB` (`4 * 1024 * 1024`). Salida por defecto:
  `dist/nuvio-roku.zip` (en `.gitignore`); opcional `--out ruta.zip`.

## Deuda y limitaciones conocidas

- **98 errores `BS1140` reales en v0.2.2** (no maquillados): funciones globales no visibles en
  ciertos scopes de componentes XML (`L`, `Http_Request`, `Mdb_Token`, `Catalog_ItemData`), con
  concentracion en `components/Util.brs` (68), `Debrid.brs` (13), `Plex.brs` (6), `Cloud.brs` (5),
  `Servers.brs` (3), `Vod.brs` (2), `Account.brs` (1). `bsconfig.json` ignora `1140` solo para que
  CI pase desde el dia 1; `npm run bs1140` fija el baseline en 98 (`tools/bs1140.mjs`). El numero
  solo puede bajar: al corregir errores hay que actualizar `BASELINE` en `tools/bs1140.mjs`.
  Arreglo real pendiente: alinear imports/scripts por scope XML (p. ej. incluir `I18n.brs`,
  `Http.brs` y helpers de catalogo donde corresponda) y luego quitar `1140` de `ignoreErrorCodes`.
- **3 colisiones de ids XML preexistentes** (ver arriba). Arreglo real en capa de aplicacion:
  renombrar el id de la instancia o del nodo interno; al hacerlo se puede vaciar la allowlist de
  `tests/run.js`.
- **`@rokucommunity/bslint` 0.8.50** queda instalado y fijado, pero no se activa en `bsconfig.json`
  ni en CI: al activarlo reporta ~660 hallazgos de estilo con reglas por defecto, y aun apagando
  estilo quedan 132 `BSLINT1001` + 2 `BSLINT1003`, casi todos derivados de los mismos simbolos no
  resueltos que los 98 `BS1140`. Conviene habilitarlo cuando baje esa deuda.
- **Sin Roku fisico ni SceneGraph**: `brs-node --no-sg` no renderiza XML/SceneGraph, no prueba
  `roSGNode`, foco, video, descarga real, TLS, certificados ni rendimiento de dispositivo. Los
  modulos con estado de UI (`MainScene`, `PosterItem`, etc.) quedan fuera de esta base y siguen
  siendo foco de pruebas manuales en Roku.
- **Mocks, no integracion**: los tests de red/registro usan respuestas simuladas; las formas de
  payload se basan en el contrato actual del codigo, no en llamadas vivas a TorBox/Premiumize/etc.
  Si cambia una API externa, el mock no lo detectara por si solo.

## CI (`.github/workflows/ci.yml`)

En `push` y `pull_request`, sin secretos, con acciones fijadas por SHA de commit:
`actions/checkout`, `actions/setup-node` (Node 22, cache npm), `npm ci --ignore-scripts`,
`npm run lint`, `npm run bs1140`, `npm test`, `npm run package` y subida de
`dist/nuvio-roku.zip` como artefacto (retencion 7 dias).
