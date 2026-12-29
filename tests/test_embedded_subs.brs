' Suite Fase 5C-2: extraccion de subtitulos embebidos de texto (fixtures binarios).
function ES_Ba() as object
    return CreateObject("roByteArray")
end function

function ES_Bin(text as string) as object
    ba = CreateObject("roByteArray")
    for i = 1 to Len(text)
        ba.Push(Asc(Mid(text, i, 1)))
    end for
    return ba
end function

function ES_Utf8Bytes() as object
    ba = CreateObject("roByteArray")
    for each b in [72, 111, 108, 97, 10, 77, 117, 110, 100, 111, 32, 195, 177]
        ba.Push(b)
    end for
    return ba
end function

function ES_Cat(parts as object) as object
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

function ES_UintBytes(v as longinteger, minLen as integer) as object
    out = CreateObject("roByteArray")
    if v = 0&
        while out.Count() < minLen
            out.Push(0)
        end while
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

function ES_EBMLId(id as longinteger) as object
    out = CreateObject("roByteArray")
    if id >= &h1000000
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

function ES_EBMLSize(n as longinteger) as object
    out = CreateObject("roByteArray")
    if n < 127&
        out.Push(ToInt(128& + n, 0))
    else
        out.Push(ToInt(64& + ((n >> 8) and 63), 0))
        out.Push(ToInt(n and 255, 0))
    end if
    return out
end function

function ES_El(id as longinteger, content as object) as object
    if content = invalid then content = CreateObject("roByteArray")
    return ES_Cat([ES_EBMLId(id), ES_EBMLSize(content.Count()), content])
end function

function ES_UintEl(id as longinteger, v as longinteger) as object
    return ES_El(id, ES_UintBytes(v, 1))
end function

function ES_StrEl(id as longinteger, s as string) as object
    return ES_El(id, ES_Bin(s))
end function

function ES_Block(track as integer, relMs as integer, payload as object) as object
    ba = CreateObject("roByteArray")
    ba.Push(128 + track)
    rv = relMs
    if rv < 0 then rv = rv + 65536
    ba.Push(ToInt((rv >> 8) and 255, 0))
    ba.Push(ToInt(rv and 255, 0))
    ba.Push(0)
    for i = 0 to payload.Count() - 1
        ba.Push(payload[i])
    end for
    return ba
end function

function ES_MkvHeader(codec as string, lang as string, withBitmapTrack as boolean) as object
    vt = ES_Cat([ES_UintEl(&hD7, 1), ES_UintEl(&h83, 1), ES_StrEl(&h86, "V_VP9")])
    st = ES_Cat([ES_UintEl(&hD7, 2), ES_UintEl(&h83, 17), ES_StrEl(&h86, codec), ES_StrEl(&h22B59C, lang)])
    tracksContent = ES_Cat([ES_El(&hAE, vt), ES_El(&hAE, st)])
    if withBitmapTrack
        bt = ES_Cat([ES_UintEl(&hD7, 3), ES_UintEl(&h83, 17), ES_StrEl(&h86, "S_HDMV/PGS"), ES_StrEl(&h22B59C, "eng")])
        tracksContent = ES_Cat([tracksContent, ES_El(&hAE, bt)])
    end if
    infoEl = ES_El(&h1549A966, ES_UintEl(&h2AD7B1, 1000000))
    tracksEl = ES_El(&h1654AE6B, tracksContent)
    return { info: infoEl, tracks: tracksEl, prefix: ES_Cat([infoEl, tracksEl]) }
end function

function ES_WrapMkv(segContent as object) as object
    segEl = ES_El(&h18538067, segContent)
    ebmlEl = ES_El(&h1A45DFA3, ES_Bin(chr(66) + chr(134) + chr(129) + chr(1)))
    return ES_Cat([ebmlEl, segEl])
end function

' MKV con Cues de subtitulo + CueRelativePosition RFC 9559 (relativo a datos del Cluster; 2 cues, UTF-8 multilinea).
function ES_MkvCuesRel(codec as string, payload1 as object, payload2 as object) as object
    h = ES_MkvHeader(codec, "spa", false)
    tcEl = ES_UintEl(&hE7, 0)
    b1 = ES_El(&hA3, ES_Block(2, 1000, payload1))
    b2 = ES_El(&hA3, ES_Block(2, 3000, payload2))
    cContent = ES_Cat([tcEl, b1, b2])
    clusterEl = ES_El(&h1F43B675, cContent)
    rel1 = tcEl.Count()
    rel2 = rel1 + b1.Count()
    pos1 = h.prefix.Count()
    cp1 = ES_El(&hBB, ES_Cat([
        ES_UintEl(&hB3, 1000),
        ES_El(&hB7, ES_Cat([ES_UintEl(&hF7, 2), ES_UintEl(&hF1, pos1), ES_UintEl(&hF0, rel1)]))
    ]))
    cp2 = ES_El(&hBB, ES_Cat([
        ES_UintEl(&hB3, 3000),
        ES_El(&hB7, ES_Cat([ES_UintEl(&hF7, 2), ES_UintEl(&hF1, pos1), ES_UintEl(&hF0, rel2)]))
    ]))
    cuesEl = ES_El(&h1C53BB6B, ES_Cat([cp1, cp2]))
    return ES_WrapMkv(ES_Cat([h.prefix, clusterEl, cuesEl]))
end function

' MKV sin Cues de subtitulo: fallback a clusters (SimpleBlock, BlockGroup+BlockDuration).
function ES_MkvClusters(codec as string, p1 as object, p2 as object, p3 as object) as object
    h = ES_MkvHeader(codec, "spa", false)
    c1 = ES_El(&h1F43B675, ES_Cat([ES_UintEl(&hE7, 1000), ES_El(&hA3, ES_Block(2, 0, p1))]))
    bg = ES_El(&hA0, ES_Cat([ES_El(&hA1, ES_Block(2, 0, p2)), ES_UintEl(&h9B, 2500)]))
    c2 = ES_El(&h1F43B675, ES_Cat([ES_UintEl(&hE7, 5000), bg]))
    c3 = ES_El(&h1F43B675, ES_Cat([ES_UintEl(&hE7, 9000), ES_El(&hA3, ES_Block(2, 0, p3))]))
    return ES_WrapMkv(ES_Cat([h.prefix, c1, c2, c3]))
end function

function ES_MkvMultiTrack() as object
    h = ES_MkvHeader("S_TEXT/UTF8", "spa", true)
    c1 = ES_El(&h1F43B675, ES_Cat([ES_UintEl(&hE7, 1000), ES_El(&hA3, ES_Block(2, 0, ES_Bin("Texto")))]))
    return ES_WrapMkv(ES_Cat([h.prefix, c1]))
end function

function ES_Atom(typ as string, content as object) as object
    if content = invalid then content = CreateObject("roByteArray")
    size = content.Count() + 8
    hdr = CreateObject("roByteArray")
    hdr.Push(ToInt((size >> 24) and 255, 0))
    hdr.Push(ToInt((size >> 16) and 255, 0))
    hdr.Push(ToInt((size >> 8) and 255, 0))
    hdr.Push(ToInt(size and 255, 0))
    return ES_Cat([hdr, ES_Bin(typ), content])
end function

function ES_Zero(n as integer) as object
    ba = CreateObject("roByteArray")
    for i = 1 to n
        ba.Push(0)
    end for
    return ba
end function

function ES_SampleTx3g(text as string) as object
    b = ES_Bin(text)
    return ES_Cat([ES_UintBytes(b.Count(), 2), b])
end function

function ES_SampleWvtt(text as string) as object
    return ES_Atom("vttc", ES_Atom("payl", ES_Bin(text)))
end function

function ES_LangPacked() as longinteger
    ' "spa" packed ISO-639-2/T
    return ((Asc("s") - 96) * 1024&) + ((Asc("p") - 96) * 32&) + (Asc("a") - 96)
end function

' MP4 progresivo: mdat primero, moov al final; samples contiguos en un chunk.
function ES_Mp4Progressive(codec as string, samples as object, sampleMs as integer, chunks as integer) as object
    ftyp = ES_Atom("ftyp", ES_Cat([ES_Bin("isom"), ES_Zero(4), ES_Bin("isom")]))
    sampleData = CreateObject("roByteArray")
    sizes = []
    for each s in samples
        sizes.Push(s.Count())
        for i = 0 to s.Count() - 1
            sampleData.Push(s[i])
        end for
    end for
    if chunks > 1
        pad = ES_Zero(chunks * 5000)
        sampleData = ES_Cat([sampleData, pad])
    end if
    mdat = ES_Atom("mdat", sampleData)
    dataOff = ftyp.Count() + 8
    entry = ES_Cat([ES_UintBytes(16, 4), ES_Bin(codec), ES_Zero(8)])
    stsd = ES_Atom("stsd", ES_Cat([ES_Zero(4), ES_UintBytes(1, 4), entry]))
    sttsPayload = ES_Cat([ES_UintBytes(1, 4), ES_UintBytes(samples.Count(), 4), ES_UintBytes(sampleMs, 4)])
    stts = ES_Atom("stts", ES_Cat([ES_Zero(4), sttsPayload]))
    if chunks = 1
        stscPayload = ES_Cat([ES_UintBytes(1, 4), ES_UintBytes(1, 4), ES_UintBytes(samples.Count(), 4), ES_UintBytes(1, 4)])
    else
        stscPayload = ES_Cat([ES_UintBytes(1, 4), ES_UintBytes(1, 4), ES_UintBytes(1, 4), ES_UintBytes(1, 4)])
    end if
    stsc = ES_Atom("stsc", ES_Cat([ES_Zero(4), stscPayload]))
    szParts = [ES_Zero(4), ES_UintBytes(0, 4), ES_UintBytes(samples.Count(), 4)]
    for each sz in sizes
        szParts.Push(ES_UintBytes(sz, 4))
    end for
    stsz = ES_Atom("stsz", ES_Cat(szParts))
    if chunks = 1
        stco = ES_Atom("stco", ES_Cat([ES_Zero(4), ES_UintBytes(1, 4), ES_UintBytes(dataOff, 4)]))
    else
        coParts = [ES_Zero(4), ES_UintBytes(chunks, 4)]
        for i = 0 to chunks - 1
            coParts.Push(ES_UintBytes(dataOff + i * 5000, 4))
        end for
        stco = ES_Atom("stco", ES_Cat(coParts))
    end if
    stbl = ES_Atom("stbl", ES_Cat([stsd, stts, stsc, stsz, stco]))
    minf = ES_Atom("minf", stbl)
    hdlr = ES_Atom("hdlr", ES_Cat([ES_Zero(8), ES_Bin("sbtl"), ES_Zero(12), ES_Bin("Subs" + chr(0))]))
    mdhd = ES_Atom("mdhd", ES_Cat([ES_Zero(12), ES_UintBytes(1000, 4), ES_UintBytes(60000, 4), ES_UintBytes(ES_LangPacked(), 2), ES_Zero(2)]))
    mdia = ES_Atom("mdia", ES_Cat([mdhd, hdlr, minf]))
    tkhd = ES_Atom("tkhd", ES_Cat([ES_Zero(12), ES_UintBytes(2, 4), ES_Zero(8)]))
    trak = ES_Atom("trak", ES_Cat([tkhd, mdia]))
    moov = ES_Atom("moov", trak)
    return ES_Cat([ftyp, mdat, moov])
end function

function ES_Src(ba as object, url as string) as object
    return { mem: true, bytes: ba, size: ba.Count(), win: 65536, maxReq: 16, maxBytes: 1572864&, maxClusters: 12, reqCount: 0, bytesUsed: 0, headers: {}, err: "", url: url, profile: "low", trackNumber: 0, trackIndex: -1 }
end function

sub main()
    ' ---- Utilidades puras ----
    check("ass limpia tags y saltos", Emb_ParseAssText("{\an8}Hola\Nmundo\hfin{\i1}!"), "Hola" + chr(10) + "mundo fin!")
    check("ass limpia \n minuscula", Emb_ParseAssText("A\nB"), "A" + chr(10) + "B")
    check("kind utf8 texto", Emb_TrackKind("S_TEXT/UTF8"), "text")
    check("kind ass texto", Emb_TrackKind("S_TEXT/ASS"), "text")
    check("kind vtt texto", Emb_TrackKind("S_TEXT/WEBVTT"), "text")
    check("kind pgs bitmap", Emb_TrackKind("S_HDMV/PGS"), "bitmap")
    check("kind vobsub bitmap", Emb_TrackKind("S_VOBSUB"), "bitmap")
    check("kind tx3g texto", Emb_TrackKind("tx3g"), "text")
    check("kind wvtt texto", Emb_TrackKind("wvtt"), "text")
    check("kind usf no soportado", Emb_TrackKind("S_TEXT/USF"), "unsupported")
    check("kind avc1 no soportado", Emb_TrackKind("avc1"), "unsupported")
    check("budget low req", Emb_BudgetFor("low").maxReq <= 16, true)
    check("budget low bytes", Emb_BudgetFor("low").maxBytes <= 1572864&, true)
    check("budget max cues", Emb_BudgetFor("high").maxCues, 3000)

    ' ---- MKV UTF8 multilinea/UTF-8 con Cues + relPos (RFC 9559) ----
    bomUtf = CreateObject("roByteArray")
    bomUtf.Push(239)
    bomUtf.Push(187)
    bomUtf.Push(191)
    utfBody = ES_Utf8Bytes()
    for i = 0 to utfBody.Count() - 1
        bomUtf.Push(utfBody[i])
    end for
    utf = ES_MkvCuesRel("S_TEXT/UTF8", bomUtf, ES_Bin("Adios"))
    r = Emb_Extract(ES_Src(utf, "https://cdn.example/video.mkv"))
    check("mkv utf8 ok", r.ok, true)
    check("mkv utf8 cues", r.cues.Count(), 2)
    check("mkv utf8 s0", r.cues[0].s, 1.0)
    check("mkv utf8 e0 next", r.cues[0].e, 3.0)
    check("mkv utf8 multilinea", Instr(1, r.cues[0].t, "Hola" + chr(10) + "Mundo") > 0, true)
    check("mkv utf8 decodifica n con tilde", r.cues[0].t, "Hola" + chr(10) + "Mundo " + Chr(241))
    check("mkv utf8 s1", r.cues[1].s, 3.0)
    check("mkv utf8 e1 last", r.cues[1].e, 5.0)
    check("mkv utf8 codec", r.info.codec, "S_TEXT/UTF8")
    check("mkv utf8 source", r.info.source, "cues")
    check("mkv utf8 stats req reutiliza cache", r.stats.requests, 1)

    ' ---- MKV fallback a clusters con BlockDuration ----
    cl = ES_MkvClusters("S_TEXT/UTF8", ES_Bin("Uno"), ES_Bin("Dos"), ES_Bin("Tres"))
    r2 = Emb_Extract(ES_Src(cl, "https://cdn.example/clusters.mkv"))
    check("mkv clusters ok", r2.ok, true)
    check("mkv clusters cues", r2.cues.Count(), 3)
    check("mkv clusters s0", r2.cues[0].s, 1.0)
    check("mkv clusters e0 next", r2.cues[0].e, 5.0)
    check("mkv clusters t0", r2.cues[0].t, "Uno")
    check("mkv clusters s1", r2.cues[1].s, 5.0)
    check("mkv clusters e1 duration", r2.cues[1].e, 7.5)
    check("mkv clusters t1", r2.cues[1].t, "Dos")
    check("mkv clusters s2", r2.cues[2].s, 9.0)
    check("mkv clusters e2 last", r2.cues[2].e, 11.0)
    check("mkv clusters source", r2.info.source, "clusters")

    ' ---- MKV ASS con tags/\N/\h y tiempos del payload (Dialogue:) ----
    assPayload = ES_Bin("Dialogue: 0,0:00:01.00,0:00:03.50,Default,,0,0,0,,{\an8}Hola\Nmundo\hfin, con coma")
    ass = ES_MkvClusters("S_TEXT/ASS", assPayload, ES_Bin("Dialogue: 0,0:00:05.00,0:00:06.00,Default,,0,0,0,,Segunda"), ES_Bin("Dialogue: 0,0:00:09.00,0:00:10.00,Default,,0,0,0,,Tercera"))
    r3 = Emb_Extract(ES_Src(ass, "https://cdn.example/ass.mkv"))
    check("mkv ass ok", r3.ok, true)
    check("mkv ass cues", r3.cues.Count(), 3)
    check("mkv ass s", r3.cues[0].s, 1.0)
    check("mkv ass e", r3.cues[0].e, 3.5)
    check("mkv ass texto limpio", r3.cues[0].t, "Hola" + chr(10) + "mundo fin, con coma")

    ' ---- MKV ASS formato nativo Matroska (ReadOrder,Layer,...,Text sin Dialogue:) ----
    assNative1 = ES_Bin("12,0,Default,,0,0,0,,{\an8}Primera\Nlinea, nativa")
    assNative2 = ES_Bin("13,0,Default,,0,0,0,,Segunda")
    assNative3 = ES_Bin("14,0,Default,,0,0,0,,Tercera")
    assNat = ES_MkvClusters("S_TEXT/ASS", assNative1, assNative2, assNative3)
    r3n = Emb_Extract(ES_Src(assNat, "https://cdn.example/ass_native.mkv"))
    check("mkv ass nativo ok", r3n.ok, true)
    check("mkv ass nativo cues", r3n.cues.Count(), 3)
    check("mkv ass nativo s0", r3n.cues[0].s, 1.0)
    check("mkv ass nativo e1 duracion bloque", r3n.cues[1].e, 7.5)
    check("mkv ass nativo texto limpio", r3n.cues[0].t, "Primera" + chr(10) + "linea, nativa")

    ' ---- MKV WebVTT con timing en payload ----
    vttPayload = ES_Bin("00:00:04.000 --> 00:00:06.500" + chr(10) + "<v Speaker>Linea uno</v>" + chr(10) + "Linea dos")
    vtt = ES_MkvClusters("S_TEXT/WEBVTT", vttPayload, ES_Bin("00:00:08.000 --> 00:00:09.000" + chr(10) + "Otra"), ES_Bin("00:00:12.000 --> 00:00:13.000" + chr(10) + "Final"))
    r4 = Emb_Extract(ES_Src(vtt, "https://cdn.example/vtt.mkv"))
    check("mkv vtt ok", r4.ok, true)
    check("mkv vtt s", r4.cues[0].s, 4.0)
    check("mkv vtt e", r4.cues[0].e, 6.5)
    check("mkv vtt texto", r4.cues[0].t, "Linea uno" + chr(10) + "Linea dos")

    ' ---- MKV rechazos: PGS/VobSub/sin pista/USF ----
    pgs = ES_MkvClusters("S_HDMV/PGS", ES_Bin("x"), ES_Bin("y"), ES_Bin("z"))
    rp = Emb_Extract(ES_Src(pgs, "https://cdn.example/pgs.mkv"))
    check("mkv pgs rechazo", rp.ok, false)
    check("mkv pgs reason", rp.reason, "bitmap")
    vob = ES_MkvClusters("S_VOBSUB", ES_Bin("x"), ES_Bin("y"), ES_Bin("z"))
    check("mkv vobsub reason", Emb_Extract(ES_Src(vob, "https://cdn.example/vob.mkv")).reason, "bitmap")
    usf = ES_MkvClusters("S_TEXT/USF", ES_Bin("x"), ES_Bin("y"), ES_Bin("z"))
    check("mkv usf reason", Emb_Extract(ES_Src(usf, "https://cdn.example/usf.mkv")).reason, "unsupported_codec")
    ' MKV sin pista de subtitulo
    vt = ES_Cat([ES_UintEl(&hD7, 1), ES_UintEl(&h83, 1), ES_StrEl(&h86, "V_VP9")])
    onlyVideo = ES_El(&h1654AE6B, ES_El(&hAE, vt))
    segNo = ES_El(&h18538067, ES_Cat([ES_El(&h1549A966, ES_UintEl(&h2AD7B1, 1000000)), onlyVideo]))
    ebmlEl = ES_El(&h1A45DFA3, ES_Bin(chr(66) + chr(134) + chr(129) + chr(1)))
    rNo = Emb_Extract(ES_Src(ES_Cat([ebmlEl, segNo]), "https://cdn.example/nosub.mkv"))
    check("mkv sin pista texto reason", rNo.reason, "no_text_track")

    ' ---- MKV seleccion por indice de pista (texto vs bitmap) ----
    multi = ES_MkvMultiTrack()
    srcIdx0 = ES_Src(multi, "https://cdn.example/multi.mkv")
    srcIdx0.trackIndex = 0
    rIdx0 = Emb_Extract(srcIdx0)
    check("mkv indice 0 texto ok", rIdx0.ok, true)
    check("mkv indice 0 texto", rIdx0.cues[0].t, "Texto")
    srcIdx1 = ES_Src(multi, "https://cdn.example/multi.mkv")
    srcIdx1.trackIndex = 1
    check("mkv indice 1 bitmap", Emb_Extract(srcIdx1).reason, "bitmap")
    srcPref = ES_Src(multi, "https://cdn.example/multi.mkv")
    srcPref.prefLangs = ["spa"]
    check("mkv prefLang spa ok", Emb_Extract(srcPref).ok, true)

    ' ---- Presupuesto / cancelacion en MKV ----
    hBig = ES_MkvHeader("S_TEXT/UTF8", "spa", false)
    padEl = ES_El(&hEC, ES_Zero(320))
    cBig = ES_El(&h1F43B675, ES_Cat([ES_UintEl(&hE7, 1000), ES_El(&hA3, ES_Block(2, 0, ES_Bin("Lejos")))]))
    bigMkv = ES_WrapMkv(ES_Cat([hBig.prefix, padEl, cBig]))
    srcBudget = ES_Src(bigMkv, "https://cdn.example/budget.mkv")
    srcBudget.win = 256
    srcBudget.maxReq = 1
    rB = Emb_Extract(srcBudget)
    check("mkv presupuesto req", rB.ok, false)
    check("mkv presupuesto req reason", rB.reason, "budget_requests")
    srcBytes = ES_Src(utf, "https://cdn.example/bytes.mkv")
    srcBytes.maxBytes = 10
    rBytes = Emb_Extract(srcBytes)
    check("mkv presupuesto bytes", rBytes.ok, false)
    check("mkv presupuesto bytes reason", rBytes.reason, "budget_bytes")
    srcCancel = ES_Src(utf, "https://cdn.example/cancel.mkv")
    srcCancel.cancelled = true
    rCanc = Emb_Extract(srcCancel)
    check("mkv cancelado", rCanc.ok, false)
    check("mkv cancelado reason", rCanc.reason, "cancelled")

    ' ---- MP4 tx3g progresivo (muestra = 2 bytes len + texto) ----
    mp4Samples = [ES_SampleTx3g("Hola"), ES_SampleTx3g("Linea 1" + chr(10) + "Linea 2"), ES_SampleTx3g("Adios")]
    mp4 = ES_Mp4Progressive("tx3g", mp4Samples, 500, 1)
    rm = Emb_Extract(ES_Src(mp4, "https://cdn.example/video.mp4"))
    check("mp4 tx3g ok", rm.ok, true)
    check("mp4 tx3g cues", rm.cues.Count(), 3)
    check("mp4 tx3g s0", rm.cues[0].s, 0.0)
    check("mp4 tx3g e0", rm.cues[0].e, 0.5)
    check("mp4 tx3g t0", rm.cues[0].t, "Hola")
    check("mp4 tx3g s1", rm.cues[1].s, 0.5)
    check("mp4 tx3g multilinea", rm.cues[1].t, "Linea 1" + chr(10) + "Linea 2")
    check("mp4 tx3g s2", rm.cues[2].s, 1.0)
    check("mp4 tx3g codec", rm.info.codec, "tx3g")
    check("mp4 tx3g source", rm.info.source, "samples")
    check("mp4 tx3g stats req acotado", rm.stats.requests <= 16, true)

    ' ---- MP4 wvtt (vttc/payl) ----
    wvttSamples = [ES_SampleWvtt("Hola VTT"), ES_SampleWvtt("Segunda")]
    mp4w = ES_Mp4Progressive("wvtt", wvttSamples, 1000, 1)
    rw = Emb_Extract(ES_Src(mp4w, "https://cdn.example/video.mov"))
    check("mp4 wvtt ok", rw.ok, true)
    check("mp4 wvtt cues", rw.cues.Count(), 2)
    check("mp4 wvtt t0", rw.cues[0].t, "Hola VTT")
    check("mp4 wvtt s1", rw.cues[1].s, 1.0)

    ' ---- MP4 rechazos: fragmentado, sin pista, codec no soportado, bitmap ----
    ftyp = ES_Atom("ftyp", ES_Cat([ES_Bin("isom"), ES_Zero(4), ES_Bin("isom")]))
    moof = ES_Atom("moof", ES_Zero(8))
    rFrag = Emb_Extract(ES_Src(ES_Cat([ftyp, moof]), "https://cdn.example/frag.mp4"))
    check("mp4 fragmentado ok false", rFrag.ok, false)
    check("mp4 fragmentado reason", rFrag.reason, "fragmented_mp4")
    mp4Unsup = ES_Mp4Progressive("avc1", mp4Samples, 500, 1)
    rUnsup = Emb_Extract(ES_Src(mp4Unsup, "https://cdn.example/unsup.mp4"))
    check("mp4 codec no soportado", rUnsup.reason, "unsupported_codec")
    mp4Bit = ES_Mp4Progressive("pgs ", mp4Samples, 500, 1)
    check("mp4 pgs bitmap", Emb_Extract(ES_Src(mp4Bit, "https://cdn.example/pgs.mp4")).reason, "bitmap")
    ' MP4 sin pista de subtitulo (solo video)
    entryV = ES_Cat([ES_UintBytes(16, 4), ES_Bin("avc1"), ES_Zero(8)])
    stsdV = ES_Atom("stsd", ES_Cat([ES_Zero(4), ES_UintBytes(1, 4), entryV]))
    stblV = ES_Atom("stbl", stsdV)
    minfV = ES_Atom("minf", stblV)
    hdlrV = ES_Atom("hdlr", ES_Cat([ES_Zero(8), ES_Bin("vide"), ES_Zero(12), ES_Bin("Video" + chr(0))]))
    mdiaV = ES_Atom("mdia", ES_Cat([hdlrV, minfV]))
    trakV = ES_Atom("trak", mdiaV)
    mp4V = ES_Cat([ftyp, ES_Atom("mdat", ES_Zero(16)), ES_Atom("moov", trakV)])
    check("mp4 sin pista subtitulos", Emb_Extract(ES_Src(mp4V, "https://cdn.example/novideo.mp4")).reason, "no_text_track")

    ' ---- MP4 presupuesto: muestras separadas -> too_large ----
    mp4Sep = ES_Mp4Progressive("tx3g", mp4Samples, 500, 3)
    srcSep = ES_Src(mp4Sep, "https://cdn.example/sep.mp4")
    srcSep.maxReq = 2
    rSep = Emb_Extract(srcSep)
    check("mp4 muestras separadas too_large", rSep.ok, false)
    check("mp4 muestras separadas reason", rSep.reason, "too_large")

    ' ---- Rechazos por URL antes de red ----
    check("url hls rechazo", Emb_Extract(ES_Src(utf, "https://cdn.example/master.m3u8")).reason, "hls_unsupported")
    check("url dash rechazo", Emb_Extract(ES_Src(utf, "https://cdn.example/manifest.mpd")).reason, "dash_unsupported")
    check("url local rechazo", Emb_Extract(ES_Src(utf, "http://127.0.0.1:8888/stream")).reason, "unsupported_stream")
    check("url file rechazo", Emb_Extract(ES_Src(utf, "file:///tmp/video.mkv")).reason, "no_range")
    check("url pipe rechazo", Emb_Extract(ES_Src(utf, "pkg:/video.mkv")).reason, "no_range")

    ' ---- Cache pura: clave estable, TTL y tope ----
    k1 = Emb_CacheKey("https://cdn.example/video.mkv", 2, 0, "spa")
    k2 = Emb_CacheKey("https://cdn.example/video.mkv", 2, 0, "spa")
    k3 = Emb_CacheKey("https://cdn.example/video.mkv", 3, 0, "spa")
    check("cache key estable", k1, k2)
    check("cache key distinta pista", k1 <> k3, true)
    check("cache key sin query sensible", Instr(1, k1, "video.mkv") = 0, true)
    now = 5000000
    goodRec = { cues: [{ s: 1.0, e: 2.0, t: "Hola" }], t: now - 100, info: { codec: "tx3g" } }
    check("cache valido", Emb_CacheEntryValid(goodRec, now), true)
    check("cache expirado", Emb_CacheEntryValid({ cues: goodRec.cues, t: now - 31 * 86400 }, now), false)
    check("cache sin cues", Emb_CacheEntryValid({ cues: [], t: now }, now), false)
    manyCues = []
    for i = 1 to 3001
        manyCues.Push({ s: i * 1.0, e: i * 1.0 + 0.5, t: "x" })
    end for
    check("cache excede 3000", Emb_CacheEntryValid({ cues: manyCues, t: now }, now), false)
    map = {}
    map[k1] = goodRec
    check("cache get hit", Emb_CacheGetFromMap(map, k1, now).cues.Count(), 1)
    check("cache get miss", Emb_CacheGetFromMap(map, k3, now), invalid)

    finish()
end sub
