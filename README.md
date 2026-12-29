# Nuviro

**English** · [Español](README.es.md)

Nuviro is an **unofficial fork of Nuvio TV for Roku**, focused on native performance from low-end Roku devices up to powerful Roku models. It is based on [Esmequiinn/NuvioTVSmart-Roku](https://github.com/Esmequiinn/NuvioTVSmart-Roku) and [Nuvio](https://github.com/NuvioMedia).

Current version: **0.3.0** (2026-12-29). Repository: [JoshRob297/nuvio-roku](https://github.com/JoshRob297/nuvio-roku). "Nuviro" is the working product name for this fork; the repository and package name remain `nuvio-roku`.

> **Not affiliated with Nuvio, NuvioMedia or Roku.** Nuviro is an independent community fork. It is not endorsed by or connected to the Nuvio team, NuvioMedia or Roku. Nuvio and Nuvio TV names and logos belong to their respective owners. The channel does not host, store or distribute any content: everything comes from addons and services you configure yourself.
>
> **License: GPL-3.0.** The source code corresponding to the published builds is this repository (see [LICENSE](LICENSE)). Upstream copyright and attribution belong to the NuvioTVSmart-Roku/Nuvio authors and contributors.
>
> **Sideload edition only.** Nuviro is distributed as a Roku developer-mode zip; there is no Nuviro Roku Channel Store listing. If a store edition is ever published, it must remain the regular edition without IPTV or P2P features; IPTV editions are sideload-only. There is no P2P client in the channel: torrent/magnet links only play when already cached in your TorBox or Premiumize account.

Nuviro keeps the Nuvio-style addon experience (catalogs, metadata, streams, subtitles, library, Continue Watching, profiles, Trakt/Simkl/MDBList, phone setup page, optional IPTV sideload edition) and adds the engineering work described below.

## What Nuviro adds over upstream 0.2.2

### Performance and architecture

- **Lazy shell and zero `<Video>` at startup**: screens, overlays and the player are created on demand; `MainScene.xml` is reduced from 33 to 16 scripts and the player `<Video>` is created when playback starts. No `<Video>` tags remain in component XML.
- **Asynchronous Store and network**: hot writes go through `StoreWriteTask`, progress saves through `ProgressSaveTask`, no synchronous `Flush()` on the render thread; unified HTTP with cancellation and SWR caches for manifests and home catalogs; stream/debrid results are emitted incrementally.
- **`DeviceProfile` low/mid/high**: fail-closed codec/display capability detection, manual performance override, adaptive image sizes, request/byte budgets for network features, and proactive degradation on memory pressure.
- **No `uiAct` render storm**: focus updates no longer write a global field at animation rate; poster cards avoid the per-card mask pass and GIF loading is bounded.
- **IPTV home snapshot**: the IPTV channel rows on Home load from a compact task-written cache, keeping `LiveScreen` lazy.
- **Partitioned i18n**: secondary components receive only the translation keys they need instead of a full dictionary copy.

### Memory and Hero textures (Phase 7)

- Hero, backdrop and large art textures are clamped with `limitSize`: 960x540 on `low`, 1280x720 on `mid`, up to 1920x1080 on `high`.
- Hidden art, caches, tasks and observers are released when closing Details/Player, switching episodes, leaving hidden pages or receiving a `memory warning`; the Home Hero is restored when returning.
- Scrobble stop tasks are allowed to finish after the player unloads instead of being cut off mid-request.

### Subtitles

- **Delay per video and per subtitle URL**: a manual offset is tied to the specific subtitle track, resets when changing tracks, and ignores legacy offsets for a different URL.
- **AutoSync for external subtitles**: timing is estimated from temporal activity (not text or language) against the text track embedded in MKV/WebM or progressive MP4/MOV, using HTTP Range requests in a background task. It supports constant offset plus small drift/fps correction, with strict confidence gates, cancellation and a 30-day cache.
- **Opt-in own render for embedded text subtitles**: MKV/WebM (`S_TEXT/UTF8`, ASS/SSA, WebVTT) and progressive MP4 (`tx3g`, `wvtt`) text tracks can be drawn with Nuviro's own subtitle layer, with native Roku rendering as fallback. The toggle is off by default (experimental).
- **Per-title audio and subtitle preferences**: each profile remembers the last manual audio and subtitle choice (including subtitles off) for up to 300 titles, restores it on reopen, and offers "Forget preferences for this title".
- **5B sync fixes**: offset persistence keyed by video+URL, stale native track cleanup on source change, orphan subtitle task cancellation, and 0.1 s subtitle tick only while an external subtitle is active.

### Chapters and derived skip

- Container chapters are parsed from MKV/WebM (`Chapters`) and MP4/MOV (`chpl`) in a lightweight task, cached by base URL, and shown in a chapter panel with the current chapter highlighted.
- Derived skip intervals (intro/recap/credits/outro) are classified and merged with introdb/AniSkip segments using upstream priority rules.

### Nuvio parity and quality of life

- **Network diagnostics** in Settings: latency and download speed to the internet, plus TTFB/speed against the last played stream, with cancellation and per-profile byte/time budgets.
- **Copy settings to another profile**: clone preferences from one profile to another.
- **Always backdrop with logo on horizontal posters**.
- **"Are you still watching?"**: 60-second countdown that resets on navigation keys and closes the player safely on timeout.
- **"Continue watching" / Next up improvements**: Continue Watching row refresh is incremental and per-profile, and Next up uses the cached episode list before falling back to Cinemeta.

### Trakt episode mapping (Phase 6D-1 MVP)

- Pure episode-mapping core (`EpisodeMap`) with title, air date, same-number, anchor and index matching, plus compact per-device caches (`episodes_cache`, `epmap_cache`).
- Trakt writes (scrobble, mark watched/unwatched) and reads (playback progress, history, Next up) translate between addon and Trakt numbering for split/absolute anime and reordered seasons; uncertain `index`-only matches are rejected on writes (fail-closed) and only Trakt is mapped.
- Per-refresh budget: 2 new shows on `low`, 3 on `mid`/`high`.

### Known limitations

- **AutoSync** works only with direct, seekable HTTP sources that support `206` + `Content-Range`. HLS/DASH, `.ts` pipe sources, localhost proxies and bitmap subtitles are rejected. MKV files without reference cues fall back to a bounded cluster scan and may report unavailable. AutoSync depends on the embedded reference track being close enough to the external subtitle.
- **Own embedded subtitle rendering** is experimental and opt-in. Long MKV/MP4 movies can hit the `low` profile request/byte budget and fall back to native rendering. Fragmented MP4 (`moof`/`mvex`), PGS/VobSub and other bitmap formats are not supported; ASS styling is reduced to plain text with line breaks.
- **Episode mapping** currently covers Trakt only. MDBList/TMDB mapping (including ratings) and Simkl mapping are planned as Phase 6D-2/6D-3. Shows over 1,000 episodes are skipped; `index`-only matches are not written to Trakt.
- **No published A/B benchmark yet.** CI validates pure logic with mocks and static gates, and some memory/log checks were done on a single 720p Roku TV; SceneGraph behavior, real network services and playback still need validation on physical devices.
- **Branding is in progress**: the manifest title is Nuviro, but some in-app strings and translations still say "Nuvio TV" for compatibility with upstream work.
- Roku hardware limits still apply: only direct HTTP links play, codecs depend on the Roku model, HEVC/4K/HDR need capable hardware, and Roku cannot render emojis.

## Install (sideload)

Nuviro is installed with Roku Developer Mode. A release zip is published on the fork's [Releases](https://github.com/JoshRob297/nuvio-roku/releases) page once the release is cut.

1. Download `nuvio-roku.zip` from the fork Releases page. Do not unzip it.
2. On your Roku remote press `Home` x3, `Up` x2, `Right`, `Left`, `Right`, `Left`, `Right`. Accept the developer agreement, set a password and let the Roku restart. Note the Roku IP address.
3. On a computer or phone on the same Wi-Fi, open `http://YOUR_ROKU_IP`, sign in as `rokudev` with your password.
4. Choose **Upload**, pick the zip and select **Install with zip** (or use the Roku Installer app / `plugin_install` with the developer mode zip).
5. To update, repeat steps 3 and 4 with the new zip. Profiles and addons are kept.

Only one developer-mode channel can be installed at a time. The channel appears on the Roku home screen as **Nuviro**.

### Build a local sideload zip

The repository does not ship real keys. `components/Config.brs` in git is intentionally empty (478 bytes). The packaging tool can replace it only inside the generated zip with a local overlay:

```bash
npm ci --ignore-scripts
NUVIO_CONFIG_FILE=/home/sistver/.config/nuvio-roku/Config.brs npm run package:local
```

The output is `dist/nuvio-roku.zip` (ignored by git). `package:local` fails closed if `NUVIO_CONFIG_FILE` is missing, empty or invalid, and never prints the overlay contents. See [docs/RELEASE_CONFIG.md](docs/RELEASE_CONFIG.md) for details. IPTV editions remain sideload-only: add `edition=iptv` (and optionally `lite=1`) to `manifest` before packaging; never enable them for a store edition.

## Your own keys (Config.brs)

Public Nuviro builds must use credentials owned by the fork/owner, not upstream Nuvio credentials. The keys live in a local overlay **outside git**, for example:

```text
/home/sistver/.config/nuvio-roku/Config.brs
```

Use `chmod 600` on that file and pass it with `NUVIO_CONFIG_FILE` (or `--config`). Never commit it, never paste key values into logs or issues, and keep `components/Config.brs` in the repository empty.

The overlay must define these global functions (all returning strings; empty means disabled):

| Function | What it is for | How to obtain it |
| --- | --- | --- |
| `Config_NuvioServer()` | Base URL of the Nuvio backend service used by default for Nuvio account login/sync. Not a secret key. Nuviro discovers `backend_url` and `publishable_key` by requesting `<url>/.well-known/nuvio`. | Your own Nuvio-compatible server/service URL (or leave empty to configure a server from the phone page). |
| `Config_NuvioWeb()` | Base URL of the Nuvio web app used to build QR login redirect paths (`/link`, `/tv-login`). Service URL, not a key. | Your own Nuvio-compatible web URL. |
| `Config_TmdbKey()` | Present for compatibility but **not used by the current code**. The TMDB key is entered in Settings > Integrations, on the phone page, or synced from the Nuvio account into `integ.tmdbKey`. | Leave empty; get a free TMDB API key at [themoviedb.org](https://www.themoviedb.org) and enter it in Settings if needed. |
| `Config_TraktClientId()` | Trakt OAuth client id for device-code login (`api.trakt.tv/oauth/device/code`). | Create an app at [trakt.tv/oauth/applications](https://trakt.tv/oauth/applications) with redirect URI `urn:ietf:wg:oauth:2.0:oob`. |
| `Config_TraktClientSecret()` | Trakt OAuth client secret used during token exchange. Both Trakt values are required for login. | Same Trakt app as `Config_TraktClientId()`. |
| `Config_SimklClientId()` | Simkl OAuth PIN client id. | Create an app at [simkl.com/settings/developer/](https://simkl.com/settings/developer/). Note: `components/Account.brs` sends `app-name=nuviotv-roku`; change that literal if you register your own Simkl app name. |
| `Config_MdbClientId()` | MDBList OAuth client id for Device Code login (`/oauth/device-authorization/` + device_code token grant). Required for QR/device login; an MDBList API key can still be entered manually in Settings. | Create a Device Code app at [mdblist.com/developer/](https://mdblist.com/developer/). |

**Security note:** a Roku channel zip is client-side code. Any value in `Config.brs` (including Trakt/Simkl/MDBList client secrets) can be extracted from the zip or observed in traffic; it is client identification, not encryption. Never place server-side secrets in the channel, and rotate credentials if a build leaks them.

## Build and test

Requirements: Node 22+ and npm 10+ (tested locally with Node 26.1.0 / npm 11.13.0).

```bash
# Install pinned tooling without running package lifecycle scripts
npm ci --ignore-scripts

# Full CI without any overlay or secrets
unset NUVIO_CONFIG_FILE
npm run ci

# Local sideload zip with your own overlay
NUVIO_CONFIG_FILE=/home/sistver/.config/nuvio-roku/Config.brs npm run package:local
```

`npm run ci` runs `bsc` (0 errors), the `BS1140` gate (0 errors), `bslint` (0 errors, 27 pre-existing style warnings), static checks and all `brs-node` suites, then builds the repo-config zip.

Current baseline for 0.3.0:

- **28 suites, 2,265 verifications, 0 failures** (pure logic with mocks, no Roku hardware required).
- Static gates: 11 locales with 1,395 consistent keys, 54 XML components with 0 ID collisions, 0 `<Video>` tags in XML, 0 `uiAct` references, 0 `Flush()` outside `Store.brs`, `MainScene.xml` with 16 scripts.
- Package: **1,435,592 bytes (1.37 MiB), 381 files**, limit 4 MiB, repo `Config.brs` empty (478 bytes). An overlay release zip is slightly larger because it embeds the local `Config.brs`.

More details: [docs/CI_TESTING.md](docs/CI_TESTING.md), [docs/RELEASE_CONFIG.md](docs/RELEASE_CONFIG.md), [docs/RELEASE_0.3.0.md](docs/RELEASE_0.3.0.md).

## Credits and license

- Upstream Roku channel: [Esmequiinn/NuvioTVSmart-Roku](https://github.com/Esmequiinn/NuvioTVSmart-Roku), based on [Nuvio](https://github.com/NuvioMedia) and [NuvioMedia/NuvioTVSmart](https://github.com/NuvioMedia/NuvioTVSmart). Nuvio names and logos belong to their owners.
- Upstream contributors credited by the Roku channel include [@BenedettiLucca](https://github.com/BenedettiLucca), [@JoshRob297](https://github.com/JoshRob297), [@Tvpstone](https://github.com/Tvpstone) and [@mackay508](https://github.com/mackay508).
- Nuviro fork additions (Phases 0-7 and 6D-1): lazy/performance architecture, memory and Hero texture work, subtitle sync/embedded rendering, chapters, Nuvio parity items and Trakt episode mapping.
- Licensed under the [GNU General Public License v3.0](LICENSE). Source code for published builds is this repository; redistribution must keep the license and attribution.
