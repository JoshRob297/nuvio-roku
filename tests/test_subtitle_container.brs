' Suite Fase 5C: parsers puros de contenedores (MKV/MP4) y rechazos.
function TC_Ba() as object
    return CreateObject("roByteArray")
end function

function TC_Bin(text as string) as object
    ba = CreateObject("roByteArray")
    for i = 1 to Len(text)
        ba.Push(Asc(Mid(text, i, 1)))
    end for
    return ba
end function

function TC_Cat(parts as object) as object
    out = CreateObject("roByteArray")
    for each p in parts
        if p = invalid then continue for
        n = p.Count()
        for i = 0 to n - 1
            out.Push(p[i])
        end for
    end for
    return out
end function

function TC_UintBytes(v as longinteger, minLen as integer) as object
    out = CreateObject("roByteArray")
    if v = 0&
        out.Push(0)
        return out
    end if
    tmp = []
    x = v
    while x > 0&
        tmp.Push(ToInt(x and 255, 0))
        x = x >> 8
    end while
    while tmp.Count() < minLen
        tmp.Push(0)
    end while
    for i = tmp.Count() - 1 to 0 step -1
        out.Push(tmp[i])
    end for
    return out
end function

function TC_EBMLId(id as longinteger) as object
    out = CreateObject("roByteArray")
    if id >= &h1000000 then
        out.Push(ToInt((id >> 24) and 255, 0))
        out.Push(ToInt((id >> 16) and 255, 0))
        out.Push(ToInt((id >> 8) and 255, 0))
        out.Push(ToInt(id and 255, 0))
    else if id >= &h10000
        out.Push(ToInt((id >> 16) and 255, 0))
        out.Push(ToInt((id >> 8) and 255, 0))
        out.Push(ToInt(id and 255, 0))
    else if id >= &h100
        out.Push(ToInt((id >> 8) and 255, 0))
        out.Push(ToInt(id and 255, 0))
    else
        out.Push(ToInt(id and 255, 0))
    end if
    return out
end function

function TC_EBMLSize(n as longinteger) as object
    out = CreateObject("roByteArray")
    if n < 127&
        out.Push(ToInt(128& + n, 0))
    else
        out.Push(ToInt(64& + ((n >> 8) and 63), 0))
        out.Push(ToInt(n and 255, 0))
    end if
    return out
end function

function TC_El(id as longinteger, content as object) as object
    if content = invalid then content = CreateObject("roByteArray")
    return TC_Cat([TC_EBMLId(id), TC_EBMLSize(content.Count()), content])
end function

function TC_UintEl(id as longinteger, v as longinteger) as object
    return TC_El(id, TC_UintBytes(v, 1))
end function

function TC_StrEl(id as longinteger, s as string) as object
    return TC_El(id, TC_Bin(s))
end function

function TC_Block(track as integer, text as string) as object
    ba = CreateObject("roByteArray")
    ba.Push(128 + track)
    ba.Push(0)
    ba.Push(0)
    ba.Push(0)
    for i = 1 to Len(text)
        ba.Push(Asc(Mid(text, i, 1)))
    end for
    return ba
end function

function TC_MkvBytes(withSubCues as boolean, codec as string, includeSubTrack as boolean) as object
    vt = TC_Cat([TC_UintEl(&hD7, 1), TC_UintEl(&h83, 1), TC_StrEl(&h86, "V_VP9")])
    videoEntry = TC_El(&hAE, vt)
    tracksContent = videoEntry
    if includeSubTrack
        st = TC_Cat([TC_UintEl(&hD7, 2), TC_UintEl(&h83, 17), TC_StrEl(&h86, codec), TC_StrEl(&h22B59C, "spa")])
        tracksContent = TC_Cat([tracksContent, TC_El(&hAE, st)])
    end if
    tracksEl = TC_El(&h1654AE6B, tracksContent)
    infoEl = TC_El(&h1549A966, TC_UintEl(&h2AD7B1, 1000000))

    ' Cluster 1: SimpleBlock; Cluster 2: BlockGroup + BlockDuration; Cluster 3: SimpleBlock.
    c1 = TC_Cat([TC_UintEl(&hE7, 1000), TC_El(&hA3, TC_Block(2, "Hola1"))])
    c2 = TC_Cat([TC_UintEl(&hE7, 5000),
        TC_El(&hA0, TC_Cat([
            TC_El(&hA1, TC_Block(2, "Hola2")),
            TC_UintEl(&h9B, 2500)
        ]))
    ])
    c3 = TC_Cat([TC_UintEl(&hE7, 9000), TC_El(&hA3, TC_Block(2, "Hola3"))])
    cluster1 = TC_El(&h1F43B675, c1)
    cluster2 = TC_El(&h1F43B675, c2)
    cluster3 = TC_El(&h1F43B675, c3)

    pos1 = infoEl.Count() + tracksEl.Count()
    pos2 = pos1 + cluster1.Count()
    pos3 = pos2 + cluster2.Count()
    cueTrack = 1
    if withSubCues then cueTrack = 2
    cp1 = TC_El(&hBB, TC_Cat([TC_UintEl(&hB3, 1000), TC_El(&hB7, TC_Cat([TC_UintEl(&hF7, cueTrack), TC_UintEl(&hF1, pos1)]))]))
    cp2 = TC_El(&hBB, TC_Cat([TC_UintEl(&hB3, 5000), TC_El(&hB7, TC_Cat([TC_UintEl(&hF7, cueTrack), TC_UintEl(&hF1, pos2)]))]))
    cp3 = TC_El(&hBB, TC_Cat([TC_UintEl(&hB3, 9000), TC_El(&hB7, TC_Cat([TC_UintEl(&hF7, cueTrack), TC_UintEl(&hF1, pos3)]))]))
    cuesEl = TC_El(&h1C53BB6B, TC_Cat([cp1, cp2, cp3]))

    segContent = TC_Cat([infoEl, tracksEl, cluster1, cluster2, cluster3, cuesEl])
    segEl = TC_El(&h18538067, segContent)
    ebmlEl = TC_El(&h1A45DFA3, TC_Bin(chr(66) + chr(134) + chr(129) + chr(1)))
    return TC_Cat([ebmlEl, segEl])
end function

function TC_Src(ba as object, url as string) as object
    return { mem: true, bytes: ba, size: ba.Count(), win: 65536, maxReq: 16, maxBytes: 1572864&, reqCount: 0, bytesUsed: 0, headers: {}, err: "", url: url }
end function

function TC_Atom(typ as string, content as object) as object
    if content = invalid then content = CreateObject("roByteArray")
    size = content.Count() + 8
    hdr = CreateObject("roByteArray")
    hdr.Push(ToInt((size >> 24) and 255, 0))
    hdr.Push(ToInt((size >> 16) and 255, 0))
    hdr.Push(ToInt((size >> 8) and 255, 0))
    hdr.Push(ToInt(size and 255, 0))
    return TC_Cat([hdr, TC_Bin(typ), content])
end function

function TC_Zero(n as integer) as object
    ba = CreateObject("roByteArray")
    for i = 1 to n
        ba.Push(0)
    end for
    return ba
end function

function TC_FullBox(payload as object) as object
    return TC_Cat([TC_Zero(4), payload])
end function

function TC_Mp4Bytes(codec as string, moovFirst as boolean) as object
    entry = TC_Cat([TC_UintBytes(16, 4), TC_Bin(codec), TC_Zero(8)])
    stsd = TC_Atom("stsd", TC_Cat([TC_FullBox(TC_UintBytes(1, 4)), entry]))
    sttsPayload = TC_Cat([TC_UintBytes(1, 4), TC_UintBytes(3, 4), TC_UintBytes(500, 4)])
    stts = TC_Atom("stts", TC_FullBox(sttsPayload))
    stscPayload = TC_Cat([TC_UintBytes(1, 4), TC_UintBytes(1, 4), TC_UintBytes(3, 4), TC_UintBytes(1, 4)])
    stsc = TC_Atom("stsc", TC_FullBox(stscPayload))
    stszPayload = TC_Cat([TC_UintBytes(0, 4), TC_UintBytes(3, 4), TC_UintBytes(10, 4), TC_UintBytes(20, 4), TC_UintBytes(30, 4)])
    stsz = TC_Atom("stsz", TC_FullBox(stszPayload))
    stcoPayload = TC_Cat([TC_UintBytes(1, 4), TC_UintBytes(4096, 4)])
    stco = TC_Atom("stco", TC_FullBox(stcoPayload))
    stbl = TC_Atom("stbl", TC_Cat([stsd, stts, stsc, stsz, stco]))
    minf = TC_Atom("minf", stbl)
    hdlr = TC_Atom("hdlr", TC_Cat([TC_FullBox(TC_Zero(4)), TC_Bin("sbtl"), TC_Zero(12), TC_Bin("Subs" + chr(0))]))
    mdhdPayload = TC_Cat([TC_Zero(8), TC_UintBytes(1000, 4), TC_UintBytes(1500, 4), TC_Zero(4)])
    mdhd = TC_Atom("mdhd", TC_FullBox(mdhdPayload))
    mdia = TC_Atom("mdia", TC_Cat([mdhd, hdlr, minf]))
    trak = TC_Atom("trak", mdia)
    moov = TC_Atom("moov", trak)
    ftyp = TC_Atom("ftyp", TC_Cat([TC_Bin("isom"), TC_Zero(4), TC_Bin("isom")]))
    mdat = TC_Atom("mdat", TC_Zero(120))
    if moovFirst then return TC_Cat([ftyp, moov, mdat])
    return TC_Cat([ftyp, mdat, moov])
end function

sub main()
    ' ---- MKV con Cues de subtitulo: timeline directa ----
    ba = TC_MkvBytes(true, "S_TEXT/UTF8", true)
    r = Sub_Parse(TC_Src(ba, "https://cdn.example/video.mkv"))
    check("mkv cues ok", r.ok, true)
    check("mkv cues kind", r.kind, "mkv")
    check("mkv cues count", r.cues.Count(), 3)
    check("mkv cues start 1", r.cues[0].startMs, 1000)
    check("mkv cues end 1", r.cues[0].endMs, 5000)
    check("mkv cues start 2", r.cues[1].startMs, 5000)
    check("mkv cues end 2", r.cues[1].endMs, 9000)
    check("mkv cues start 3", r.cues[2].startMs, 9000)
    check("mkv cues end 3", r.cues[2].endMs, 11000)
    check("mkv cues source", r.info.source, "cues")
    check("mkv cues track", r.info.track, 2)
    check("mkv cues lang", r.info.language, "spa")
    check("mkv cues codigo", r.info.codec, "S_TEXT/UTF8")

    ' ---- MKV Cues solo video: fallback acotado a clusters/bloques ----
    ba2 = TC_MkvBytes(false, "S_TEXT/UTF8", true)
    r2 = Sub_Parse(TC_Src(ba2, "https://cdn.example/video2.mkv"))
    check("mkv fallback ok", r2.ok, true)
    check("mkv fallback source", r2.info.source, "clusters")
    check("mkv fallback count", r2.cues.Count(), 3)
    check("mkv fallback start 1", r2.cues[0].startMs, 1000)
    check("mkv fallback end 1", r2.cues[0].endMs, 5000)
    check("mkv fallback start 2", r2.cues[1].startMs, 5000)
    check("mkv fallback end 2 (BlockDuration)", r2.cues[1].endMs, 7500)
    check("mkv fallback start 3", r2.cues[2].startMs, 9000)
    check("mkv fallback end 3", r2.cues[2].endMs, 11000)
    check("mkv fallback text 1", r2.cues[0].text, "Hola1")
    check("mkv fallback text 2", r2.cues[1].text, "Hola2")
    check("mkv fallback text 3", r2.cues[2].text, "Hola3")
    check("mkv fallback requests bounded", r2.stats.requests <= 16, true)

    ' ---- MKV bitmap (PGS) rechazo ----
    baPgs = TC_MkvBytes(true, "S_HDMV/PGS", true)
    rPgs = Sub_Parse(TC_Src(baPgs, "https://cdn.example/pgs.mkv"))
    check("mkv pgs rechazado", rPgs.ok, false)
    check("mkv pgs reason", rPgs.reason, "bitmap_subtitle")
    baVob = TC_MkvBytes(true, "S_VOBSUB", true)
    check("mkv vobsub reason", Sub_Parse(TC_Src(baVob, "https://cdn.example/v.mkv")).reason, "bitmap_subtitle")
    baNoSub = TC_MkvBytes(true, "S_TEXT/UTF8", false)
    rNo = Sub_Parse(TC_Src(baNoSub, "https://cdn.example/nosub.mkv"))
    check("mkv sin pista texto", rNo.ok, false)
    check("mkv sin pista texto reason", rNo.reason, "no_text_track")

    ' ---- MP4 progresivo moov al inicio ----
    mp4 = TC_Mp4Bytes("tx3g", true)
    m = Sub_Parse(TC_Src(mp4, "https://cdn.example/video.mp4"))
    check("mp4 ok", m.ok, true)
    check("mp4 kind", m.kind, "mp4")
    check("mp4 cues count", m.cues.Count(), 3)
    check("mp4 start 0", m.cues[0].startMs, 0)
    check("mp4 end 0", m.cues[0].endMs, 500)
    check("mp4 start 1", m.cues[1].startMs, 500)
    check("mp4 end 1", m.cues[1].endMs, 1000)
    check("mp4 start 2", m.cues[2].startMs, 1000)
    check("mp4 end 2", m.cues[2].endMs, 1500)
    check("mp4 codec", m.info.codec, "tx3g")
    check("mp4 handler", m.info.handler, "sbtl")
    check("mp4 timescale", m.info.timescale, 1000)

    ' ---- MP4 moov al final ----
    mp4b = TC_Mp4Bytes("wvtt", false)
    mb = Sub_Parse(TC_Src(mp4b, "https://cdn.example/video.mov"))
    check("mp4 moov final ok", mb.ok, true)
    check("mp4 moov final codec", mb.info.codec, "wvtt")
    check("mp4 moov final cues", mb.cues.Count(), 3)

    ' ---- MP4 fragmentado rechazo ----
    ftyp = TC_Atom("ftyp", TC_Cat([TC_Bin("isom"), TC_Zero(4), TC_Bin("isom")]))
    moof = TC_Atom("moof", TC_Zero(8))
    rFrag = Sub_Parse(TC_Src(TC_Cat([ftyp, moof]), "https://cdn.example/frag.mp4"))
    check("mp4 fragmentado ok false", rFrag.ok, false)
    check("mp4 fragmentado reason", rFrag.reason, "fragmented_mp4")

    ' ---- HLS/DASH / desconocidos ----
    empty = CreateObject("roByteArray")
    check("hls por extension", Sub_DetectFormatFromHead(TC_Bin("#EXTM3U" + chr(10)), "https://x/live/master.m3u8?t=1"), "hls_unsupported")
    check("dash por extension", Sub_DetectFormatFromHead(empty, "https://x/manifest.mpd"), "dash_unsupported")
    check("hls por contenido", Sub_DetectFormatFromHead(TC_Bin("#EXTM3U" + chr(10) + "#EXTINF:5"), "https://x/stream"), "hls_unsupported")
    check("dash por contenido", Sub_DetectFormatFromHead(TC_Bin("<?xml version=""1.0""?><MPD>"), "https://x/stream"), "dash_unsupported")
    check("contenido desconocido", Sub_DetectFormatFromHead(TC_Bin("hola mundo"), "https://x/stream"), "unrecognized_container")
    check("ts contenido", Sub_DetectFormatFromHead(TC_Cat([TC_Bin(chr(71)), TC_Zero(20)]), "https://x/stream"), "unsupported_stream")
    rUrl = Sub_Parse(TC_Src(ba, "https://cdn.example/master.m3u8"))
    check("parse rechaza m3u8", rUrl.reason, "hls_unsupported")

    ' ---- Validacion de respuestas Range ----
    heads = { "Content-Range": "bytes 0-65535/1000000", "content-type": "video/mp4" }
    check("range 206 ok", Sub_ValidateRangeResponse(206, heads, 65536, 0&, 65535&).ok, true)
    check("range total", Sub_ValidateRangeResponse(206, heads, 65536, 0&, 65535&).total, 1000000&)
    check("range 200 rechazo", Sub_ValidateRangeResponse(200, heads, 1000000, 0&, 65535&).reason, "no_range")
    check("range 206 sin header", Sub_ValidateRangeResponse(206, {}, 65536, 0&, 65535&).reason, "missing_content_range")
    check("range 403", Sub_ValidateRangeResponse(403, heads, 0, 0&, 65535&).reason, "forbidden")
    check("range cuerpo corto incoherente", Sub_ValidateRangeResponse(206, heads, 1000, 0&, 65535&).reason, "unexpected_body")
    check("range cuerpo excedido", Sub_ValidateRangeResponse(206, heads, 70000, 0&, 65535&).reason, "unexpected_body")
    check("range content-range fuera de total", Sub_ValidateRangeResponse(206, { "Content-Range": "bytes 0-100/50" }, 101, 0&, 100&).reason, "unexpected_content_range")
    check("content range invalido", Sub_ParseContentRange("bytes x-y/100").ok, false)
    check("headers case-insensitive", Sub_HeadersGet(heads, "CONTENT-RANGE"), "bytes 0-65535/1000000")

    ' ---- Presupuestos ----
    bl = Sub_BudgetFor("low")
    bm = Sub_BudgetFor("mid")
    bh = Sub_BudgetFor("high")
    check("budget low req", bl.maxReq <= 20, true)
    check("budget low bytes", bl.maxBytes <= 2097152&, true)
    check("budget mid bytes", bm.maxBytes >= 2097152&, true)
    check("budget high bytes", bh.maxBytes >= 3145728&, true)
    check("budget perfil desconocido", Sub_BudgetFor("raro").profile, "low")
    check("budget low probe bytes", bl.probeBytes <= 65536, true)
    check("budget low probe timeout", bl.probeTimeoutMs, 2500)
    check("budget mid probe timeout", bm.probeTimeoutMs, 3000)
    check("budget high probe timeout", bh.probeTimeoutMs, 3000)
    check("budget mid probe bytes", bm.probeBytes <= 65536, true)

    ' ---- Sonda inicial parcial (probeLen menor que la ventana) ----
    srcProbe = TC_Src(ba, "https://cdn.example/video.mkv")
    srcProbe.probeLen = 64
    rProbe = Sub_Parse(srcProbe)
    check("parse con probeLen parcial ok", rProbe.ok, true)
    check("parse con probeLen cues", rProbe.cues.Count(), 3)
    check("parse con probeLen start", rProbe.cues[0].startMs, 1000)
    check("parse con probeLen requests", rProbe.stats.requests > 1, true)
    srcProbeMp4 = TC_Src(TC_Mp4Bytes("tx3g", false), "https://cdn.example/video.mp4")
    srcProbeMp4.probeLen = 64
    rProbeMp4 = Sub_Parse(srcProbeMp4)
    check("mp4 con probeLen parcial ok", rProbeMp4.ok, true)
    check("mp4 con probeLen cues", rProbeMp4.cues.Count(), 3)

    ' ---- Cancelacion y presupuesto en fuente ----
    srcC = TC_Src(ba, "https://cdn.example/video.mkv")
    srcC.cancelled = true
    rC = Sub_Parse(srcC)
    check("parse cancelado", rC.ok, false)
    check("parse cancelado reason", rC.reason, "cancelled")
    srcB = TC_Src(TC_Mp4Bytes("tx3g", false), "https://cdn.example/video.mp4")
    srcB.maxReq = 1
    srcB.win = 256
    rB = Sub_Parse(srcB)
    check("parse presupuesto req", rB.ok, false)
    check("parse presupuesto req reason", rB.reason, "budget_requests")
    srcBytes = TC_Src(ba, "https://cdn.example/video.mkv")
    srcBytes.maxBytes = 10
    rBytes = Sub_Parse(srcBytes)
    check("parse presupuesto bytes", rBytes.ok, false)
    check("parse presupuesto bytes reason", rBytes.reason, "budget_bytes")

    ' ---- Integracion 5C: archivos >2 GiB (sin overflow 32-bit en Sub_CtxGet) ----
    srcBig = TC_Src(ba, "https://cdn.example/big.mkv")
    srcBig.size = 3000000000&
    ctxBig = Sub_CtxNew(srcBig)
    headBig = Sub_CtxGet(ctxBig, 0&, 16)
    check("ctx >2 GiB devuelve cabecera", headBig <> invalid, true)
    check("ctx >2 GiB longitud", headBig.Count(), 16)
    srcBig4 = TC_Src(ba, "https://cdn.example/big4g.mkv")
    srcBig4.size = 4294967296&
    ctxBig4 = Sub_CtxNew(srcBig4)
    headBig4 = Sub_CtxGet(ctxBig4, 0&, 16)
    check("ctx 4 GiB exacto devuelve cabecera", headBig4 <> invalid, true)
    check("ctx 4 GiB exacto longitud", headBig4.Count(), 16)

    ' ---- Integracion 5C: CuePoint MKV con multiples CueTrackPositions ----
    multiCp = TC_El(&hBB, TC_Cat([
        TC_UintEl(&hB3, 2500),
        TC_El(&hB7, TC_Cat([TC_UintEl(&hF7, 2), TC_UintEl(&hF1, 100)])),
        TC_El(&hB7, TC_Cat([TC_UintEl(&hF7, 1), TC_UintEl(&hF1, 200)]))
    ]))
    pts = Sub_MkvCuePoints(multiCp, 0, multiCp.Count())
    check("mkv multi CueTrackPositions cuenta", pts.Count(), 2)
    check("mkv multi CueTrackPositions pista 1", pts[0].track, 2)
    check("mkv multi CueTrackPositions pista 2", pts[1].track, 1)
    check("mkv multi CueTrackPositions tiempo", pts[0].time, 2500&)

    ' ---- Integracion 5C: rechazo rapido de proxies locales ----
    check("proxy local hlsp rechazado", Sub_UrlRejectReason("http://127.0.0.1:8888/hlsp/p?u=abc"), "hls_unsupported")
    check("proxy local generico rechazado", Sub_UrlRejectReason("http://127.0.0.1:8888/stream"), "unsupported_stream")

    finish()
end sub
