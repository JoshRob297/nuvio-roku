' Suite unitaria de failover de reproduccion y compatibilidad 4K/HEVC vs 1080p H264.
sub main()
    mockReset()
    m.testPrefs.rokuSafe = true
    m.testPrefs.audioSafe = true
    m.testPrefs.stereoOnly = false

    ' Simular Roku TV 720p sin 4K, sin HEVC y sin DV (como JVC SI32RF).
    m.devCaps = {
        k4: false, hevc: false, dv: false,
        dvRe: CreateObject("roRegex", "\b(dv|dovi|dolby\s*vision)\b", "i"),
        hdrRe: CreateObject("roRegex", "\bhdr(10)?\+?\b", "i"),
        uhd: CreateObject("roRegex", "2160p|\b4k\b|\buhd\b", "i"),
        hevcRe: CreateObject("roRegex", "\b(x265|hevc|h\.?265|10bit|10-bit|hdr|hdr10|dv|dolby\s*vision)\b", "i")
    }
    m.audioCaps = { ac3: true, eac3: true, dts: false, truehd: false, multi: false }

    streams = [
        { addon: "AIO", name: "4K DV HDR10 x265", desc: "2160p HEVC", filename: "ep.2160p.x265.mkv", url: "https://ex/1" },
        { addon: "AIO", name: "1080p x265 10bit", desc: "HEVC", filename: "ep.1080p.hevc.mkv", url: "https://ex/2" },
        { addon: "AIO", name: "1080p H264 TrueHD", desc: "DTS-HD MA", filename: "ep.1080p.h264.truehd.mkv", url: "https://ex/3" },
        { addon: "Tor", name: "1080p x264 AAC 2.0", desc: "WEB-DL H264", filename: "ep.1080p.x264.mkv", url: "https://ex/4" },
        { addon: "Tor", name: "720p H.264", desc: "WEB-DL", filename: "ep.720p.h264.mkv", url: "https://ex/5" }
    ]

    ' ---- Deteccion de error de formato no soportado ----
    check("unsupported -5", Play_IsUnsupportedFormat(-5, "unsupported video format", "ISO/IEC 23008-2 Annex-B, H.265, HEVC"), true)
    check("unsupported por detalle H.265", Play_IsUnsupportedFormat(-1, "mediaerror", "H.265"), true)
    check("error http no es unsupported", Play_IsUnsupportedFormat(-3, "http error 404", ""), false)

    ' ---- Failover_Pick salta 4K/HEVC y TrueHD/DTS y elige 1080p H264 compatible ----
    tried = { "https://ex/1": true }
    pick1 = Failover_Pick(streams, tried, { mode: "first" })
    check("failover elige 1080p x264 compatible", pick1, 3)

    ' Si la 1080p x264 ya se intento, elige la 720p H264
    tried["https://ex/4"] = true
    pick2 = Failover_Pick(streams, tried, { mode: "first" })
    check("failover siguiente elige 720p h264", pick2, 4)

    ' Si ya se intentaron todas las compatibles, devuelve -1 (no elige 4K/HEVC ni TrueHD)
    tried["https://ex/5"] = true
    pick3 = Failover_Pick(streams, tried, { mode: "first" })
    check("failover sin compatibles devuelve -1", pick3, -1)

    ' ---- Ordenamiento manual prioriza compatibles arriba ----
    ordered = Streams_CompatOrder(streams)
    check("orden manual primero compatible h264", ordered[0].url, "https://ex/4")
    check("orden manual segundo compatible 720p", ordered[1].url, "https://ex/5")
    check("orden manual tercero incompatible audio/video", ordered[2].url, "https://ex/3")
    check("orden manual 4k hevc al fondo", ordered[3].incompatible, true)
    check("orden manual 1080p hevc al fondo", ordered[4].incompatible, true)

    ' Modo manual nunca dispara Autoplay_Pick
    check("manual no auto-selecciona", Autoplay_Pick(ordered, { mode: "manual" }), -1)

    finish()
end sub
