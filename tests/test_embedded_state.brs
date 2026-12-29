' Suite Fase 5C-2: estado/politica pura de subtitulos embebidos en PlayerExtras.
sub main()
    m.global = invalid

    ' ---- Clasificacion de metadata de pista integrada ----
    check("meta texto srt", Ex_EmbeddedKindFromText("English (SRT)"), "text")
    check("meta texto ass", Ex_EmbeddedKindFromText("Español [ASS]"), "text")
    check("meta texto webvtt", Ex_EmbeddedKindFromText("Subtitulos WebVTT"), "text")
    check("meta texto tx3g", Ex_EmbeddedKindFromText("Timed Text tx3g"), "text")
    check("meta bitmap pgs", Ex_EmbeddedKindFromText("English (PGS)"), "bitmap")
    check("meta bitmap vobsub", Ex_EmbeddedKindFromText("VobSub Español"), "bitmap")
    check("meta bitmap hdmv", Ex_EmbeddedKindFromText("HDMV imagen"), "bitmap")
    check("meta desconocida", Ex_EmbeddedKindFromText("Español"), "unknown")

    ' ---- Rechazo de fuentes sin Range antes de red ----
    check("url http ok", Ex_EmbeddedUrlReason("https://cdn.example/video.mkv?token=1"), "")
    check("url vacia", Ex_EmbeddedUrlReason(""), "no_range")
    check("url archivo local", Ex_EmbeddedUrlReason("file:///tmp/a.mkv"), "no_range")
    check("url pkg", Ex_EmbeddedUrlReason("pkg:/a.mkv"), "no_range")
    check("url hls", Ex_EmbeddedUrlReason("https://x/live/master.m3u8?t=2"), "hls_unsupported")
    check("url dash", Ex_EmbeddedUrlReason("https://x/manifest.mpd"), "dash_unsupported")
    check("url m4s", Ex_EmbeddedUrlReason("https://x/seg.m4s"), "dash_unsupported")
    check("url ts", Ex_EmbeddedUrlReason("https://x/video.ts"), "unsupported_stream")
    check("url localhost", Ex_EmbeddedUrlReason("http://127.0.0.1:8888/hlsp/p"), "unsupported_stream")
    check("url localhost texto", Ex_EmbeddedUrlReason("http://localhost:9999/x"), "unsupported_stream")

    ' ---- Politica: nativo vs extraccion ----
    textMeta = { found: true, kind: "text", index: 0, number: 2, lang: "spa" }
    unknownMeta = { found: true, kind: "unknown", index: 0, number: 0, lang: "spa" }
    bitmapMeta = { found: true, kind: "bitmap", index: 1, number: 0, lang: "eng" }
    missingMeta = { found: false, kind: "unknown", index: -1, number: 0, lang: "" }
    pOff = Ex_EmbeddedPolicy(textMeta, false, "https://cdn.example/v.mkv")
    check("politica apagada nativo", pOff.mode, "native")
    check("politica apagada reason", pOff.reason, "disabled")
    pBitmap = Ex_EmbeddedPolicy(bitmapMeta, true, "https://cdn.example/v.mkv")
    check("politica bitmap nativo", pBitmap.mode, "native")
    check("politica bitmap reason", pBitmap.reason, "bitmap_meta")
    pText = Ex_EmbeddedPolicy(textMeta, true, "https://cdn.example/v.mkv")
    check("politica texto extrae", pText.mode, "extract")
    check("politica texto reason", pText.reason, "text_meta")
    pUnknown = Ex_EmbeddedPolicy(unknownMeta, true, "https://cdn.example/v.mkv")
    check("politica desconocida sonda", pUnknown.mode, "extract")
    check("politica desconocida reason", pUnknown.reason, "probe_meta")
    pMissing = Ex_EmbeddedPolicy(missingMeta, true, "https://cdn.example/v.mkv")
    check("politica pista ausente nativo", pMissing.mode, "native")
    check("politica pista ausente reason", pMissing.reason, "unknown_track")
    pHls = Ex_EmbeddedPolicy(textMeta, true, "https://cdn.example/live.m3u8")
    check("politica hls nativo", pHls.mode, "native")
    check("politica hls reason", pHls.reason, "hls_unsupported")
    pLocal = Ex_EmbeddedPolicy(textMeta, true, "http://127.0.0.1:8888/stream")
    check("politica local nativo", pLocal.mode, "native")
    check("politica local reason", pLocal.reason, "unsupported_stream")

    ' ---- Metadata de pista desde availableSubtitleTracks ----
    m.video = {
        notificationInterval: 0.25
        availableSubtitleTracks: [
            { TrackName: "e0", Language: "spa", Description: "Español", Track: "1" }
            { TrackName: "e1", Language: "eng", Description: "English (PGS)", Track: "2" }
            { TrackName: "e2", Language: "fra", Description: "Français ASS" }
            { TrackName: "https://addon.example/sub.srt", Language: "spa", Description: "Addon SRT" }
        ]
    }
    m.top = { extraSubs: [{ url: "https://addon.example/sub.srt" }] }
    meta0 = Ex_EmbeddedMeta("e0")
    check("meta e0 encontrada", meta0.found, true)
    check("meta e0 indice", meta0.index, 0)
    check("meta e0 lang", meta0.lang, "spa")
    check("meta e0 numero", meta0.number, 1)
    check("meta e0 kind unknown", meta0.kind, "unknown")
    meta1 = Ex_EmbeddedMeta("e1")
    check("meta e1 indice", meta1.index, 1)
    check("meta e1 bitmap", meta1.kind, "bitmap")
    meta2 = Ex_EmbeddedMeta("e2")
    check("meta e2 indice", meta2.index, 2)
    check("meta e2 texto", meta2.kind, "text")
    metaExt = Ex_EmbeddedMeta("https://addon.example/sub.srt")
    check("meta externo no cuenta como integrado", metaExt.found, false)

    ' ---- Cues propios embebidos: delay y reset funcionan igual ----
    cues = [
        { s: 10.0, e: 12.0, t: "Linea 1" }
        { s: 14.0, e: 15.5, t: "Linea 2" }
    ]
    m.cueIndex = 0
    check("cue embebido con delay 0", Ex_CueAt(cues, 0, 10.5, 0).t, "Linea 1")
    m.cueIndex = 0
    check("cue embebido delay +500 espera", Ex_CueAt(cues, 0, 10.2, 500), invalid)
    m.cueIndex = 0
    check("cue embebido delay +500 aparece", Ex_CueAt(cues, 0, 10.5, 500).t, "Linea 1")
    m.cueIndex = 0
    check("cue embebido delay -500 adelanta", Ex_CueAt(cues, 0, 9.5, -500).t, "Linea 1")
    check("delay embebido misma pista conserva", Ex_DelayForTrack(500, "e0", "e0"), 500)
    check("delay embebido cambia pista reinicia", Ex_DelayForTrack(500, "e0", "e1"), 0)

    ' ---- Defaults Store y limpieza de estado ----
    check("default embeddedOwnRender opt-in false", St_PlayerDefaults().embeddedOwnRender, false)
    m.video = { notificationInterval: 0.25 }
    m.top = { extraSubs: [] }
    m.subLayer = invalid
    m.subUrl = "e0"
    m.cues = cues
    m.cueIndex = 1
    m.embMode = "own"
    m.embTrack = "e0"
    m.embReason = ""
    m.embCodec = "S_TEXT/UTF8"
    m.subTask = invalid
    m.syncTask = invalid
    m.embTask = invalid
    m.subBarOn = false
    m.subPendingSource = "embedded"
    Ex_SubOff()
    check("suboff limpia modo embebido", m.embMode, "")
    check("suboff limpia pista embebida", m.embTrack, "")
    check("suboff limpia cues", m.cues.Count(), 0)
    check("suboff limpia subUrl", m.subUrl, "")
    check("suboff vuelve tick normal", m.video.notificationInterval, 0.25)

    finish()
end sub
