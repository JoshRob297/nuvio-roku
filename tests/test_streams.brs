' Suite unitaria de components/Streams.brs (modulos puros + mocks de preferencias).
sub main()
    m.global = { i18n: {} }
    mockReset()

    ' ---- Stream_Build ----
    raw = {
        name: "Fonte 1080p" + Chr(10) + "WEB-DL",
        title: "Movie 2024 1080p HEVC Atmos",
        url: "https://cdn.example/video.mkv",
        behaviorHints: {
            filename: "Movie.2024.1080p.HEVC.mkv",
            videoSize: 1048576.0,
            videoHash: "abc123",
            bingeGroup: "grp-1",
            proxyHeaders: {
                request: {
                    "Referer": "https://ref.example",
                    "User-Agent": "CustomUA/1.0",
                    "X-Num": 42
                }
            }
        },
        subtitles: [
            { url: "https://x/sub.srt", lang: "en", title: "English" }
        ]
    }
    badgeRules = Badge_Compile([
        { p: "(?i)1080p", i: "img1", n: "FHD", c: "0x112233FF", t: "0xFFFFFFFF" },
        { p: "(?i)hevc", i: "img2", n: "HEVC", c: "0x000000FF", t: "0xFFFFFFFF" }
    ])
    addon = { name: "Torrentio", logo: "https://logo/x.png", order: 2 }
    built = Stream_Build(raw, raw.url, addon, badgeRules, true)

    check("build url", built.url, "https://cdn.example/video.mkv")
    check("build name normaliza lineas", built.name, "Fonte 1080p" + Chr(10) + "WEB-DL")
    check("build desc usa title", built.desc, "Movie 2024 1080p HEVC Atmos")
    check("build addon", built.addon, "Torrentio")
    check("build logo", built.logo, "https://logo/x.png")
    check("build order", built.order, 2)
    check("build binge", built.binge, "grp-1")
    check("build filename", built.filename, "Movie.2024.1080p.HEVC.mkv")
    check("build videoHash", built.videoHash, "abc123")
    check("build videoSize", built.videoSize, "1048576")
    check("build headers solo strings", built.headers, ["Referer: https://ref.example", "User-Agent: CustomUA/1.0"])
    check("build chips", built.chips, ["1080p", "HEVC", "Atmos", "1 MB"])
    check("build label", built.label, "Fonte 1080p  ·  WEB-DL  ·  Movie 2024 1080p HEVC Atmos")
    check("build badges cantidad", built.badges.Count(), 2)
    check("build badges primero", built.badges[0].n, "FHD")
    check("build badges segundo", built.badges[1].n, "HEVC")
    check("build subtitulo normalizado", built.subtitles.Count(), 1)
    sub0 = built.subtitles[0]
    check("build sub url", sub0.url, "https://x/sub.srt")
    check("build sub langKey", sub0.langKey, "en")
    check("build sub label", sub0.langLabel, "Inglés")
    check("build sub provider", sub0.provider, "Torrentio")
    check("build sub sourceType", sub0.sourceType, "stream")
    check("build sub format", sub0.format, "SRT")
    check("build sub release", sub0.release, "English")
    check("build sub id", sub0.id, "stream|Torrentio|https://x/sub.srt")

    rawServer = {
        name: "Server",
        desc: "Descripcion directa",
        url: "u",
        subSourceType: "server",
        subtitles: [{ TrackName: "https://x/f.srt#frag", Language: "es", title: "Español Forzados" }]
    }
    builtS = Stream_Build(rawServer, rawServer.url, { name: "AddonS" }, [], false)
    check("build desc usa desc", builtS.desc, "Descripcion directa")
    check("build sub server sourceType", builtS.subtitles[0].sourceType, "server")
    check("build sub server forced", builtS.subtitles[0].forced, true)
    check("build sub server id", builtS.subtitles[0].id, "server|AddonS|https://x/f.srt")
    check("build sin size en chips", builtS.chips, [])

    rawFallback = { name: "", description: "Linea uno" + Chr(10) + "Linea dos", url: "u2" }
    builtF = Stream_Build(rawFallback, rawFallback.url, { name: "AddonX", logo: "", order: 3 }, [], false)
    check("build desc fallback description", builtF.desc, "Linea uno" + Chr(10) + "Linea dos")
    check("build label fallback addon", builtF.label, "AddonX  ·  Linea uno")
    check("build sin subtitles", builtF.subtitles, invalid)
    check("build headers vacios", builtF.headers, [])
    check("build badges vacios", builtF.badges, [])

    rawDesc = { name: "N", desc: "Desde desc", url: "u3" }
    check("build desc campo desc", Stream_Build(rawDesc, "u3", { name: "A" }, [], false).desc, "Desde desc")

    ' ---- Str_Lines ----
    check("str lines normaliza", Str_Lines("  a" + Chr(13) + Chr(10) + "b" + Chr(13) + "c" + Chr(10) + Chr(10) + "  d  "), "a" + Chr(10) + "b" + Chr(10) + "c" + Chr(10) + "d")
    check("str lines invalido", Str_Lines(invalid), "")
    check("str lines vacio", Str_Lines(""), "")

    ' ---- Stream_Bytes ----
    check("bytes string", Stream_Bytes("12345"), "12345")
    check("bytes string ceros", Stream_Bytes("000123"), "000123")
    check("bytes string letras", Stream_Bytes("12a"), "")
    check("bytes string larga", Stream_Bytes("1234567890123456789"), "")
    check("bytes int", Stream_Bytes(42), "42")
    check("bytes int cero", Stream_Bytes(0), "")
    check("bytes int negativo", Stream_Bytes(-5), "")
    check("bytes double grande", Stream_Bytes(1048576.0), "1048576")
    check("bytes double medio", Stream_Bytes(524288000.0), "524288000")
    check("bytes double chico", Stream_Bytes(2.0), "2")
    check("bytes invalido", Stream_Bytes(invalid), "")

    ' ---- Stream_Size / Fmt_Decimal ----
    check("size hints double GB", Stream_Size("x", { videoSize: 2147483648.0 }), "2.0 GB")
    check("size hints double MB", Stream_Size("x", { videoSize: 524288000.0 }), "500 MB")
    check("size regex GB", Stream_Size("Pelicula 1.5 GB", invalid), "1.5 GB")
    check("size regex coma GiB", Stream_Size("Pelicula 2,5 GiB", {}), "2.5 GB")
    check("size regex MB minuscula", Stream_Size("archivo 700 mb", invalid), "700 MB")
    check("size sin match", Stream_Size("sin tamano", invalid), "")
    check("fmt decimal entero", Fmt_Decimal(2.0), "2.0")
    check("fmt decimal normal", Fmt_Decimal(1.24), "1.2")
    check("fmt decimal redondeo", Fmt_Decimal(1.96), "2.0")
    check("fmt decimal carry", Fmt_Decimal(9.99), "10.0")

    ' ---- Stream_Chips ----
    check("chips 4K DV HEVC Atmos", Stream_Chips("Movie 2160p DV HEVC Atmos"), ["4K", "DV", "HEVC", "Atmos"])
    check("chips 1080p HDR10 DTS-HD", Stream_Chips("Movie 1080p HDR10+ DTS-HD 5.1"), ["1080p", "HDR10+", "DTS-HD"])
    check("chips 720p H264 AAC", Stream_Chips("Movie 720p H.264 AAC"), ["720p", "H.264", "AAC"])
    check("chips SD x264 EAC3", Stream_Chips("Movie SD x264 EAC3"), ["SD", "H.264", "DD+"])
    check("chips 576p AV1 DDP", Stream_Chips("Movie 576p AV1 DDP"), ["SD", "AV1", "DD+"])
    check("chips remux HDR", Stream_Chips("Movie 1440p REMUX HDR10 TrueHD"), ["1440p", "REMUX", "HDR", "TrueHD"])
    check("chips sin coincidencias", Stream_Chips("solo texto"), [])

    ' ---- Badge_Color / Badge_Compact / Badge_Compile / Stream_Fusion ----
    check("badge color 6 hex", Badge_Color("#112233"), "0x112233FF")
    check("badge color 8 hex", Badge_Color("#AA112233"), "0x112233AA")
    check("badge color sin numeral", Badge_Color("aabbcc"), "0xAABBCCFF")
    check("badge color invalido", Badge_Color("#fff"), "")
    check("badge color basura", Badge_Color("zz"), "")
    check("badge color nulo", Badge_Color(invalid), "")

    compact = Badge_Compact({
        Imports: [
            { IsActive: false, Filters: [{ Pattern: "x", Name: "Inactivo" }] },
            {
                isActive: true,
                Filters: [
                    { pattern: "(?i)4k", name: "UHD", imageURL: "https://i/4k.png", tagColor: "#112233", textColor: "#FFFFFF", isEnabled: true },
                    { pattern: "(?i)skip", name: "Off", isEnabled: false },
                    { pattern: "", name: "SinPatron", isEnabled: true },
                    { pattern: "x", name: "", isEnabled: true }
                ]
            }
        ]
    })
    check("badge compact cantidad", compact.Count(), 1)
    check("badge compact pattern", compact[0].p, "(?i)4k")
    check("badge compact image", compact[0].i, "https://i/4k.png")
    check("badge compact name", compact[0].n, "UHD")
    check("badge compact tagColor", compact[0].c, "0x112233FF")
    check("badge compact textColor", compact[0].t, "0xFFFFFFFF")

    compactTop = Badge_Compact({
        filters: [
            { Pattern: "hd", Name: "HD", isEnabled: true }
        ]
    })
    check("badge compact filters directos", compactTop.Count(), 1)
    check("badge compact filters directos nombre", compactTop[0].n, "HD")

    check("badge compact json valido", Badge_Compact(FormatJson({ imports: [{ filters: [{ pattern: "cam", name: "CAM" }] }] })).Count(), 1)
    check("badge compact imports vacio", Badge_Compact(FormatJson({ imports: [] })), [])
    check("badge compact vacio", Badge_Compact("   "), [])
    check("badge compact tipo raro", Badge_Compact(42), [])
    check("badge compact sin filters", Badge_Compact({ imports: [{ isActive: true }] }), [])
    check("badge J case-insensitive", Badge_J({ MixedKey: 7 }, "mixedkey"), 7)
    check("badge J ausente", Badge_J({}, "x"), invalid)
    check("badge J no-AA", Badge_J("x", "x"), invalid)

    rules = [
        { p: "(?i)1080p", i: "a", n: "FHD", c: "0x1", t: "0x2" },
        { p: "(?i)web[ -]?dl", i: "b", n: "WEB", c: "0x3", t: "0x4" },
        { p: "(?i)1080p", i: "a", n: "FHD", c: "0x1", t: "0x2" }
    ]
    compiled = Badge_Compile(rules)
    check("badge compile cantidad", compiled.Count(), 3)
    fusion = Stream_Fusion(["Movie 1080p", "WEB-DL"], compiled)
    check("fusion cantidad", fusion.Count(), 2)
    check("fusion primero", fusion[0].n, "FHD")
    check("fusion segundo", fusion[1].n, "WEB")
    check("fusion sin reglas", Stream_Fusion(["Movie"], []), [])
    check("fusion compiled invalido", Stream_Fusion(["Movie"], invalid), [])
    check("fusion lineas vacias", Stream_Fusion([], compiled), [])

    ' ---- Texto de busqueda y exclusion de autoplay ----
    check("search text", Stream_SearchText({ addon: "A", name: "N" + Chr(10) + "X", desc: "D" + Chr(13) + Chr(10) + "Y", filename: "F.mkv", url: "https://u" }), "A N  ·  X D  ·  Y F.mkv https://u")
    excl = Autoplay_Exclusion("^(?!.*\b(cam|hdcam|ts)\b).*$")
    check("exclusion es regex", type(excl), "roRegex")
    check("exclusion encuentra cam", excl.IsMatch("Movie HDCAM"), true)
    check("exclusion encuentra ts", excl.IsMatch("Movie TS"), true)
    check("exclusion permite normal", excl.IsMatch("Movie 1080p"), false)
    check("exclusion sin lookahead", Autoplay_Exclusion("movie"), invalid)
    excl2 = Autoplay_Exclusion("^(?!.*\b(remux)\b)(?!.*\b(hdr)\b).*$")
    check("exclusion multiple es regex", type(excl2), "roRegex")
    check("exclusion multiple remux", excl2.IsMatch("Movie REMUX"), true)
    check("exclusion multiple hdr", excl2.IsMatch("Movie HDR"), true)
    check("exclusion multiple normal", excl2.IsMatch("Movie"), false)
    presets = Autoplay_Presets()
    check("presets cantidad", presets.Count(), 15)
    check("presets tienen nombre y patron", presets[0].name <> "" and presets[0].p <> "", true)

    ' ---- Ranking de audio ----
    noCaps = { truehd: false, dts: false, eac3: false, ac3: false }
    check("audio truehd sin cap", Audio_RankWith({ name: "Movie TrueHD", desc: "", filename: "" }, true, false, noCaps), 3)
    check("audio dts sin cap", Audio_RankWith({ name: "Movie DTS-HD", desc: "", filename: "" }, true, false, noCaps), 3)
    check("audio eac3 sin cap", Audio_RankWith({ name: "Movie EAC3", desc: "", filename: "" }, true, false, noCaps), 3)
    check("audio ac3 sin cap", Audio_RankWith({ name: "Movie AC3", desc: "", filename: "" }, true, false, noCaps), 3)
    check("audio aac estereo", Audio_RankWith({ name: "Movie AAC 2.0", desc: "", filename: "" }, true, false, noCaps), 0)
    allCaps = { truehd: true, dts: true, eac3: true, ac3: true }
    check("audio con caps completas", Audio_RankWith({ name: "Movie TrueHD DTS EAC3 AC3", desc: "", filename: "" }, true, false, allCaps), 0)
    check("audio stereo 5.1", Audio_RankWith({ name: "Movie 5.1 DDP", desc: "", filename: "" }, false, true, invalid), 3)
    check("audio stereo 2.0 ddp", Audio_RankWith({ name: "Movie 2.0 DDP", desc: "", filename: "" }, false, true, invalid), 0)
    check("audio solo codec sin stereo", Audio_RankWith({ name: "Movie DDP", desc: "", filename: "" }, false, true, invalid), 3)
    check("audio desconocido sin stereo", Audio_RankWith({ name: "Movie solo", desc: "", filename: "" }, false, true, invalid), 1)
    check("audio 2.0 solo", Audio_RankWith({ name: "Movie 2.0", desc: "", filename: "" }, false, true, invalid), 0)
    check("audio 5.1 y 2.0", Audio_RankWith({ name: "Movie 5.1 2.0", desc: "", filename: "" }, false, true, invalid), 2)
    check("audio cap parcial dts permitido", Audio_RankWith({ name: "Movie DTS", desc: "", filename: "" }, true, false, { truehd: false, dts: true, eac3: true, ac3: true }), 0)

    mockReset()
    check("audio unplayable dts", Audio_Unplayable({ name: "Movie DTS", desc: "", filename: "" }), true)
    check("audio unplayable aac stereo", Audio_Unplayable({ name: "Movie AAC 2.0", desc: "", filename: "" }), false)

    mockReset()
    m.testPrefs.audioSafe = false
    m.testPrefs.stereoOnly = true
    ordered = Streams_AudioOrder([
        { name: "DTS", desc: "", filename: "" },
        { name: "solo", desc: "", filename: "" },
        { name: "AAC 2.0", desc: "", filename: "" },
        { name: "DDP 5.1 2.0", desc: "", filename: "" }
    ])
    check("audio order cantidad", ordered.Count(), 4)
    check("audio order primero estereo", ordered[0].name, "AAC 2.0")
    check("audio order segundo desconocido", ordered[1].name, "solo")
    check("audio order tercero mixto", ordered[2].name, "DDP 5.1 2.0")
    check("audio order ultimo codec", ordered[3].name, "DTS")
    check("audio order no-array", Streams_AudioOrder("x"), "x")

    ' ---- Preferencia / pick de autoplay ----
    mockReset()
    m.testPrefs.audioSafe = false
    m.testPrefs.stereoOnly = false
    m.testPrefs.rokuSafe = false
    streams = [
        { filename: "a.mkv", binge: "g1", addon: "A", name: "Movie 1080p", desc: "", url: "u1", torrent: invalid },
        { filename: "b.mkv", binge: "", addon: "B", name: "Movie 4K HDCAM", desc: "", url: "u2", torrent: invalid },
        { filename: "c.mkv", binge: "g2", addon: "A", name: "Movie 720p", desc: "", url: "u3", torrent: invalid }
    ]
    check("prefer rokuSafe off conserva orden", Autoplay_Prefer(streams, [0, 1, 2]), [0, 1, 2])

    capsAll = {
        k4: true, hevc: true, dv: true,
        dvRe: CreateObject("roRegex", "\b(dv|dovi|dolby\s*vision)\b", "i"),
        hdrRe: CreateObject("roRegex", "\bhdr(10)?\+?\b", "i"),
        uhd: CreateObject("roRegex", "2160p|\b4k\b|\buhd\b", "i"),
        hevcRe: CreateObject("roRegex", "\b(x265|hevc|h\.?265|10bit|10-bit|hdr|hdr10|dv|dolby\s*vision)\b", "i")
    }
    m.devCaps = capsAll
    risky = [
        { filename: "", binge: "", addon: "A", name: "Movie REMUX", desc: "", url: "u", torrent: invalid },
        { filename: "", binge: "", addon: "A", name: "Movie WEB", desc: "", url: "u", torrent: invalid },
        { filename: "", binge: "", addon: "A", name: "Movie HDR", desc: "", url: "u", torrent: invalid }
    ]
    m.testPrefs.rokuSafe = true
    check("prefer separa remux al final", Autoplay_Prefer(risky, [0, 1, 2]), [1, 2, 0])
    m.testPrefs.rokuSafe = false

    check("pick streams invalidos", Autoplay_Pick(invalid, {}), -1)
    check("pick sin streams", Autoplay_Pick([], {}), -1)
    check("pick por filename case-insensitive", Autoplay_Pick(streams, { file: "B.MKV" }), 1)
    check("pick por binge", Autoplay_Pick(streams, { binge: "g2" }), 2)
    check("pick binge sin match con noFallback", Autoplay_Pick(streams, { binge: "nope", noFallback: true }), -1)
    check("pick manual", Autoplay_Pick(streams, { mode: "manual" }), -1)
    check("pick modo vacio", Autoplay_Pick(streams, { mode: "" }), -1)
    check("pick scope plugins", Autoplay_Pick(streams, { mode: "first", scope: "plugins" }), -1)
    check("pick first", Autoplay_Pick(streams, { mode: "first" }), 0)
    check("pick first addons A", Autoplay_Pick(streams, { mode: "first", addons: ["A"] }), 0)
    check("pick first addons B", Autoplay_Pick(streams, { mode: "first", addons: ["B"] }), 1)
    check("pick first addons C", Autoplay_Pick(streams, { mode: "first", addons: ["C"] }), -1)
    check("pick regex 720p addons A", Autoplay_Pick(streams, { mode: "regex", regex: "720p", addons: ["A"] }), 2)
    check("pick regex movie addons B", Autoplay_Pick(streams, { mode: "regex", regex: "movie", addons: ["B"] }), 1)
    check("pick regex vacio", Autoplay_Pick(streams, { mode: "regex", regex: "   " }), -1)
    check("pick regex excluye CAM", Autoplay_Pick(streams, { mode: "regex", regex: "^(?!.*\b(cam|hdcam)\b).*movie", addons: ["B"] }), -1)
    check("pick regex excluye CAM y elige normal", Autoplay_Pick(streams, { mode: "regex", regex: "^(?!.*\b(cam|hdcam)\b).*movie" }), 0)

    ' ---- Stream_Unplayable ----
    m.devCaps = invalid
    check("unplayable 2160p en 720p", Stream_Unplayable({ name: "Movie 2160p", desc: "", filename: "", addon: "", url: "" }), true)
    check("unplayable 1080p h264 ok", Stream_Unplayable({ name: "Movie 1080p x264", desc: "", filename: "", addon: "", url: "" }), false)
    check("unplayable HEVC sin cap", Stream_Unplayable({ name: "Movie 1080p HEVC", desc: "", filename: "", addon: "", url: "" }), true)
    check("unplayable DV sin cap", Stream_Unplayable({ name: "Movie 1080p DV", desc: "", filename: "", addon: "", url: "" }), true)

    m.devCaps = capsAll
    check("unplayable 4K con caps", Stream_Unplayable({ name: "Movie 2160p HEVC DV", desc: "", filename: "", addon: "", url: "" }), false)

    m.devCaps = {
        k4: false, hevc: true, dv: false,
        dvRe: CreateObject("roRegex", "\b(dv|dovi|dolby\s*vision)\b", "i"),
        hdrRe: CreateObject("roRegex", "\bhdr(10)?\+?\b", "i"),
        uhd: CreateObject("roRegex", "2160p|\b4k\b|\buhd\b", "i"),
        hevcRe: CreateObject("roRegex", "\b(x265|hevc|h\.?265|10bit|10-bit|hdr|hdr10|dv|dolby\s*vision)\b", "i")
    }
    check("unplayable 4K sin k4", Stream_Unplayable({ name: "Movie 2160p", desc: "", filename: "", addon: "", url: "" }), true)
    check("unplayable HEVC con hevc", Stream_Unplayable({ name: "Movie 1080p HEVC", desc: "", filename: "", addon: "", url: "" }), false)
    check("unplayable DV sin dv", Stream_Unplayable({ name: "Movie 1080p DV", desc: "", filename: "", addon: "", url: "" }), true)
    check("unplayable DV HDR fallback", Stream_Unplayable({ name: "Movie 1080p DV HDR", desc: "", filename: "", addon: "", url: "" }), false)

    ' ---- Streams_CompatOrder: 4K/HEVC al final con bandera incompatible ----
    mockReset()
    m.testPrefs.rokuSafe = true
    m.testPrefs.audioSafe = false
    m.testPrefs.stereoOnly = false
    m.devCaps = invalid
    mixed = [
        { name: "AIO 2160p x265 HDR", desc: "4K HEVC", filename: "a.mkv", addon: "AIO", url: "u1" },
        { name: "AIO 1080p HEVC 10bit", desc: "x265", filename: "b.mkv", addon: "AIO", url: "u2" },
        { name: "Torrentio 1080p x264", desc: "H.264 AAC", filename: "c.mkv", addon: "Tor", url: "u3" },
        { name: "Torrentio 720p H264", desc: "WEB-DL", filename: "d.mkv", addon: "Tor", url: "u4" }
    ]
    compatList = Streams_CompatOrder(mixed)
    check("compat order cantidad", compatList.Count(), 4)
    check("compat primero 1080p h264", compatList[0].url, "u3")
    check("compat segundo 720p h264", compatList[1].url, "u4")
    check("compat tercero 4k hevc", compatList[2].url, "u1")
    check("compat cuarto 1080p hevc", compatList[3].url, "u2")
    check("compat bandera ok false", compatList[0].incompatible, false)
    check("compat bandera incompat true", compatList[2].incompatible, true)
    check("pick file no reusa hevc con rokuSafe", Autoplay_Pick(mixed, { file: "a.mkv", mode: "first" }), 2)

    finish()
end sub
