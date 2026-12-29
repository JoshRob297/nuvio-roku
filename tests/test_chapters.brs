' Suite Fase 6B: parser puro de capitulos MKV/WebM (EBML Chapters) y MP4 (chpl).
function TCH_Bin(text as string) as object
    ba = CreateObject("roByteArray")
    for i = 1 to Len(text)
        ba.Push(Asc(Mid(text, i, 1)))
    end for
    return ba
end function

function TCH_Cat(parts as object) as object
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

function TCH_Zero(n as integer) as object
    ba = CreateObject("roByteArray")
    for i = 1 to n
        ba.Push(0)
    end for
    return ba
end function

function TCH_UintBytes(v as longinteger, minLen as integer) as object
    out = CreateObject("roByteArray")
    tmp = []
    x = v
    if x < 0 then x = 0
    if x = 0
        tmp.Push(0)
    else
        while x > 0
            q = x \ 256
            r = x - q * 256
            tmp.Push(ToInt(r, 0))
            x = q
        end while
    end if
    while tmp.Count() < minLen
        tmp.Push(0)
    end while
    for i = tmp.Count() - 1 to 0 step -1
        out.Push(tmp[i])
    end for
    return out
end function

function TCH_EBMLId(id as longinteger) as object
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

function TCH_EBMLSize(n as longinteger) as object
    out = CreateObject("roByteArray")
    if n < 127&
        out.Push(ToInt(128& + n, 0))
    else if n < 16383&
        out.Push(ToInt(64& + ((n >> 8) and 63), 0))
        out.Push(ToInt(n and 255, 0))
    else
        out.Push(ToInt(32& + ((n >> 16) and 31), 0))
        out.Push(ToInt((n >> 8) and 255, 0))
        out.Push(ToInt(n and 255, 0))
    end if
    return out
end function

function TCH_El(id as longinteger, content as object) as object
    if content = invalid then content = CreateObject("roByteArray")
    return TCH_Cat([TCH_EBMLId(id), TCH_EBMLSize(content.Count()), content])
end function

function TCH_UintEl(id as longinteger, v as longinteger) as object
    return TCH_El(id, TCH_UintBytes(v, 1))
end function

function TCH_StrEl(id as longinteger, s as string) as object
    return TCH_El(id, TCH_Bin(s))
end function

function TCH_Block(track as integer, text as string) as object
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

function TCH_Src(ba as object, url as string) as object
    return { mem: true, bytes: ba, size: ba.Count(), win: 65536, maxReq: 16, maxBytes: 1572864&, reqCount: 0, bytesUsed: 0, headers: {}, err: "", url: url }
end function

function TCH_Display(title as string, lang as string, ietf = "" as string) as object
    parts = [TCH_StrEl(&h85, title)]
    if lang <> "" then parts.Push(TCH_StrEl(&h437C, lang))
    if ietf <> "" then parts.Push(TCH_StrEl(&h437D, ietf))
    return TCH_El(&h80, TCH_Cat(parts))
end function

function TCH_ChapterAtom(startMs as longinteger, endMs as longinteger, displays as object) as object
    parts = [TCH_UintEl(&h91, startMs * 1000000&)]
    if endMs > startMs then parts.Push(TCH_UintEl(&h92, endMs * 1000000&))
    for each d in displays
        parts.Push(d)
    end for
    return TCH_El(&hB6, TCH_Cat(parts))
end function

function TCH_ChaptersEl(atoms as object) as object
    return TCH_El(&h1043A770, TCH_El(&h45B9, TCH_Cat(atoms)))
end function

function TCH_MkvBaseTracks() as object
    vt = TCH_Cat([TCH_UintEl(&hD7, 1), TCH_UintEl(&h83, 1), TCH_StrEl(&h86, "V_VP9")])
    videoEntry = TCH_El(&hAE, vt)
    st = TCH_Cat([TCH_UintEl(&hD7, 2), TCH_UintEl(&h83, 17), TCH_StrEl(&h86, "S_TEXT/UTF8"), TCH_StrEl(&h22B59C, "spa")])
    subEntry = TCH_El(&hAE, st)
    tracksEl = TCH_El(&h1654AE6B, TCH_Cat([videoEntry, subEntry]))
    infoEl = TCH_El(&h1549A966, TCH_UintEl(&h2AD7B1, 1000000))
    return { tracks: tracksEl, info: infoEl }
end function

function TCH_EbmlWrap(segContent as object) as object
    segEl = TCH_El(&h18538067, segContent)
    ebmlEl = TCH_El(&h1A45DFA3, TCH_Bin(chr(66) + chr(134) + chr(129) + chr(1)))
    return TCH_Cat([ebmlEl, segEl])
end function

function TCH_MkvWithCues(chaptersEl as object) as object
    if chaptersEl = invalid then chaptersEl = CreateObject("roByteArray")
    base = TCH_MkvBaseTracks()
    infoEl = base.info
    tracksEl = base.tracks
    c1 = TCH_Cat([TCH_UintEl(&hE7, 1000), TCH_El(&hA3, TCH_Block(2, "Hola"))])
    cluster1 = TCH_El(&h1F43B675, c1)
    pos1 = infoEl.Count() + tracksEl.Count() + chaptersEl.Count()
    cp1 = TCH_El(&hBB, TCH_Cat([TCH_UintEl(&hB3, 1000), TCH_El(&hB7, TCH_Cat([TCH_UintEl(&hF7, 2), TCH_UintEl(&hF1, pos1)]))]))
    cuesEl = TCH_El(&h1C53BB6B, cp1)
    return TCH_EbmlWrap(TCH_Cat([infoEl, tracksEl, chaptersEl, cluster1, cuesEl]))
end function

function TCH_Atom(typ as string, content as object) as object
    if content = invalid then content = CreateObject("roByteArray")
    size = content.Count() + 8
    hdr = CreateObject("roByteArray")
    hdr.Push(ToInt((size >> 24) and 255, 0))
    hdr.Push(ToInt((size >> 16) and 255, 0))
    hdr.Push(ToInt((size >> 8) and 255, 0))
    hdr.Push(ToInt(size and 255, 0))
    return TCH_Cat([hdr, TCH_Bin(typ), content])
end function

function TCH_FullBox(payload as object) as object
    return TCH_Cat([TCH_Zero(4), payload])
end function

function TCH_Chpl(entries as object) as object
    parts = [TCH_Bin(chr(1)), TCH_Zero(3), TCH_Zero(4), TCH_Bin(chr(entries.Count()))]
    for each e in entries
        ticks = e.startMs * 10000&
        title = e.title
        parts.Push(TCH_UintBytes(ticks, 8))
        parts.Push(TCH_Bin(chr(Len(title))))
        parts.Push(TCH_Bin(title))
    end for
    return TCH_Atom("chpl", TCH_Cat(parts))
end function

function TCH_Mp4WithTrack(udta as object) as object
    entry = TCH_Cat([TCH_UintBytes(16, 4), TCH_Bin("tx3g"), TCH_Zero(8)])
    stsd = TCH_Atom("stsd", TCH_Cat([TCH_FullBox(TCH_UintBytes(1, 4)), entry]))
    stts = TCH_Atom("stts", TCH_FullBox(TCH_Cat([TCH_UintBytes(1, 4), TCH_UintBytes(3, 4), TCH_UintBytes(500, 4)])))
    stsc = TCH_Atom("stsc", TCH_FullBox(TCH_Cat([TCH_UintBytes(1, 4), TCH_UintBytes(1, 4), TCH_UintBytes(3, 4), TCH_UintBytes(1, 4)])))
    stsz = TCH_Atom("stsz", TCH_FullBox(TCH_Cat([TCH_UintBytes(0, 4), TCH_UintBytes(3, 4), TCH_UintBytes(10, 4), TCH_UintBytes(20, 4), TCH_UintBytes(30, 4)])))
    stco = TCH_Atom("stco", TCH_FullBox(TCH_Cat([TCH_UintBytes(1, 4), TCH_UintBytes(4096, 4)])))
    stbl = TCH_Atom("stbl", TCH_Cat([stsd, stts, stsc, stsz, stco]))
    minf = TCH_Atom("minf", stbl)
    hdlr = TCH_Atom("hdlr", TCH_Cat([TCH_FullBox(TCH_Zero(4)), TCH_Bin("sbtl"), TCH_Zero(12), TCH_Bin("Subs" + chr(0))]))
    mdhd = TCH_Atom("mdhd", TCH_FullBox(TCH_Cat([TCH_Zero(8), TCH_UintBytes(1000, 4), TCH_UintBytes(1500, 4), TCH_Zero(4)])))
    mdia = TCH_Atom("mdia", TCH_Cat([mdhd, hdlr, minf]))
    trak = TCH_Atom("trak", mdia)
    moovContent = trak
    if udta <> invalid then moovContent = TCH_Cat([trak, udta])
    moov = TCH_Atom("moov", moovContent)
    ftyp = TCH_Atom("ftyp", TCH_Cat([TCH_Bin("isom"), TCH_Zero(4), TCH_Bin("isom")]))
    mdat = TCH_Atom("mdat", TCH_Zero(120))
    return TCH_Cat([ftyp, moov, mdat])
end function

sub main()
    m.global = invalid

    ' ---- MKV: Sub_Parse devuelve cues + chapters, displays multi-idioma ----
    chEl = TCH_ChaptersEl([
        TCH_ChapterAtom(0&, 90000&, [TCH_Display("Opening", "eng"), TCH_Display("Inicio", "spa")])
        TCH_ChapterAtom(90000&, 0&, [TCH_Display("Chapter 2", "")])
        TCH_ChapterAtom(1320000&, 0&, [TCH_Display("Ending", "eng")])
    ])
    ba = TCH_MkvWithCues(chEl)
    src = TCH_Src(ba, "https://cdn.example/video.mkv")
    src.prefLangs = ["es"]
    r = Sub_Parse(src)
    check("mkv parse ok", r.ok, true)
    check("mkv cues intactos", r.cues.Count(), 1)
    check("mkv chapters count", r.chapters.Count(), 3)
    check("mkv chapter 0 start", r.chapters[0].startMs, 0)
    check("mkv chapter 0 end", r.chapters[0].endMs, 90000)
    check("mkv chapter 0 idioma preferido", r.chapters[0].title, "Inicio")
    check("mkv chapter 1 start", r.chapters[1].startMs, 90000)
    check("mkv chapter 1 titulo", r.chapters[1].title, "Chapter 2")
    check("mkv chapter 2 start", r.chapters[2].startMs, 1320000)
    check("mkv chaptersReason", r.chaptersReason, "")

    srcDef = TCH_Src(ba, "https://cdn.example/video.mkv")
    rDef = Sub_Parse(srcDef)
    check("mkv sin preferencia usa primer display", rDef.chapters[0].title, "Opening")
    srcIetf = TCH_Src(ba, "https://cdn.example/video.mkv")
    srcIetf.prefLangs = ["en-US"]
    check("mkv pref ietf/subtag", Sub_Parse(srcIetf).chapters[0].title, "Opening")

    ' ---- MKV: sin capitulos no rompe subtitulos ----
    baNoCh = TCH_MkvWithCues(Invalid)
    rNoCh = Sub_Parse(TCH_Src(baNoCh, "https://cdn.example/noch.mkv"))
    check("mkv sin chapters ok", rNoCh.ok, true)
    check("mkv sin chapters cues", rNoCh.cues.Count(), 1)
    check("mkv sin chapters lista", rNoCh.chapters.Count(), 0)
    check("mkv sin chapters reason", rNoCh.chaptersReason, "no_chapters")
    pNoCh = Sub_ParseChapters(TCH_Src(baNoCh, "https://cdn.example/noch.mkv"))
    check("chapters-only mkv sin chapters ok", pNoCh.ok, true)
    check("chapters-only mkv sin chapters reason", pNoCh.reason, "no_chapters")

    ' ---- Chapters-only MKV con SeekHead tras cluster grande (sin escanear cluster) ----
    base = TCH_MkvBaseTracks()
    bigCluster = TCH_El(&h1F43B675, TCH_Zero(70000))
    ch2 = TCH_ChaptersEl([
        TCH_ChapterAtom(0&, 0&, [TCH_Display("Opening", "eng")])
        TCH_ChapterAtom(90000&, 0&, [TCH_Display("Ending", "eng")])
    ])
    seekId = TCH_El(&h53AB, TCH_Bin(chr(&h10) + chr(&h43) + chr(&hA7) + chr(&h70)))
    seekHeadDummy = TCH_El(&h4DBB, TCH_Cat([seekId, TCH_El(&h53AC, TCH_UintBytes(0&, 4))]))
    seekHeadDummyEl = TCH_El(&h114D9B74, seekHeadDummy)
    posCh = seekHeadDummyEl.Count() + base.info.Count() + base.tracks.Count() + bigCluster.Count()
    seekHead = TCH_El(&h4DBB, TCH_Cat([seekId, TCH_El(&h53AC, TCH_UintBytes(posCh, 4))]))
    seekHeadEl = TCH_El(&h114D9B74, seekHead)
    baSeek = TCH_EbmlWrap(TCH_Cat([seekHeadEl, base.info, base.tracks, bigCluster, ch2]))
    srcSeek = TCH_Src(baSeek, "https://cdn.example/seek.mkv")
    srcSeek.win = 65536
    srcSeek.probeLen = 65536
    srcSeek.maxReq = 2
    srcSeek.maxBytes = 196608&
    pSeek = Sub_ParseChapters(srcSeek)
    check("chapters-only seek ok", pSeek.ok, true)
    check("chapters-only seek count", pSeek.chapters.Count(), 2)
    check("chapters-only seek titulo", pSeek.chapters[1].title, "Ending")
    check("chapters-only seek requests <= 2", pSeek.stats.requests <= 2, true)
    check("chapters-only seek bytes <= 192KiB", pSeek.stats.bytes <= 196608, true)

    ' ---- Presupuestos y rechazos del modo capitulos ----
    bl = Sub_ChaptersBudgetFor("low")
    bm = Sub_ChaptersBudgetFor("mid")
    bh = Sub_ChaptersBudgetFor("high")
    check("chapters budget low req", bl.maxReq <= 2, true)
    check("chapters budget low bytes", bl.maxBytes <= 196608&, true)
    check("chapters budget low sin clusters", bl.maxClusters, 0)
    check("chapters budget mid req", bm.maxReq <= 3, true)
    check("chapters budget high bytes", bh.maxBytes >= 393216&, true)
    check("chapters budget desconocido", Sub_ChaptersBudgetFor("x").profile, "low")
    check("chapters-only rechaza hls", Sub_ParseChapters(TCH_Src(ba, "https://x/master.m3u8")).reason, "hls_unsupported")
    srcBudget = TCH_Src(baSeek, "https://cdn.example/seek.mkv")
    srcBudget.maxReq = 1
    srcBudget.win = 256
    pBudget = Sub_ParseChapters(srcBudget)
    check("chapters-only budget_requests", pBudget.ok, false)
    check("chapters-only budget_requests reason", pBudget.reason, "budget_requests")

    ' ---- MP4 chpl dentro de moov/udta ----
    chpl = TCH_Chpl([
        { startMs: 0, title: "Opening" }
        { startMs: 90000, title: "Chapter 2" }
        { startMs: 1320000, title: "Ending" }
    ])
    udta = TCH_Atom("udta", chpl)
    mp4 = TCH_Mp4WithTrack(udta)
    rm = Sub_Parse(TCH_Src(mp4, "https://cdn.example/video.mp4"))
    check("mp4 parse ok con capitulos", rm.ok, true)
    check("mp4 cues intactos", rm.cues.Count(), 3)
    check("mp4 chpl count", rm.chapters.Count(), 3)
    check("mp4 chpl start 0", rm.chapters[0].startMs, 0)
    check("mp4 chpl start 90s", rm.chapters[1].startMs, 90000)
    check("mp4 chpl titulo", rm.chapters[1].title, "Chapter 2")
    check("mp4 chpl start 1320s", rm.chapters[2].startMs, 1320000)
    check("mp4 chaptersReason", rm.chaptersReason, "")
    pm = Sub_ParseChapters(TCH_Src(mp4, "https://cdn.example/video.mp4"))
    check("mp4 chapters-only ok", pm.ok, true)
    check("mp4 chapters-only count", pm.chapters.Count(), 3)

    ' MP4 solo chpl (sin pista de texto), moov despues de mdat y caja meta.
    ftyp = TCH_Atom("ftyp", TCH_Cat([TCH_Bin("isom"), TCH_Zero(4), TCH_Bin("isom")]))
    mdat = TCH_Atom("mdat", TCH_Zero(20000))
    moovOnly = TCH_Atom("moov", TCH_Atom("udta", TCH_Chpl([
        { startMs: 0, title: "Intro" }
        { startMs: 60000, title: "Credits" }
    ])))
    baMoovTail = TCH_Cat([ftyp, mdat, moovOnly])
    pTail = Sub_ParseChapters(TCH_Src(baMoovTail, "https://cdn.example/only.mp4"))
    check("mp4 moov final chapters-only ok", pTail.ok, true)
    check("mp4 moov final count", pTail.chapters.Count(), 2)
    check("mp4 moov final titulo", pTail.chapters[1].title, "Credits")
    moovMeta = TCH_Atom("moov", TCH_Atom("meta", TCH_Cat([TCH_Zero(4), TCH_Chpl([
        { startMs: 0, title: "Meta A" }
        { startMs: 30000, title: "Meta B" }
    ])])))
    pMeta = Sub_ParseChapters(TCH_Src(TCH_Cat([ftyp, moovMeta]), "https://cdn.example/meta.mp4"))
    check("mp4 meta chapters-only ok", pMeta.ok, true)
    check("mp4 meta count", pMeta.chapters.Count(), 2)
    check("mp4 meta titulo", pMeta.chapters[0].title, "Meta A")

    ' MP4 sin chpl.
    mp4No = TCH_Mp4WithTrack(invalid)
    rmNo = Sub_Parse(TCH_Src(mp4No, "https://cdn.example/nochap.mp4"))
    check("mp4 sin chapters ok", rmNo.ok, true)
    check("mp4 sin chapters lista", rmNo.chapters.Count(), 0)
    check("mp4 sin chapters reason", rmNo.chaptersReason, "no_chapters")
    pmNo = Sub_ParseChapters(TCH_Src(mp4No, "https://cdn.example/nochap.mp4"))
    check("mp4 chapters-only sin chapters reason", pmNo.reason, "no_chapters")

    ' ---- MKV Chapters: unknown-size ChapterAtom y tamano corrupto >2GiB ----
    unkAtomBody = TCH_Cat([TCH_UintEl(&h91, 15000& * 1000000&), TCH_Display("UnkSize", "eng")])
    unkAtom = TCH_Cat([TCH_EBMLId(&hB6), TCH_Bin(chr(&hFF)), unkAtomBody])
    unkEd = TCH_El(&h45B9, unkAtom)
    unkCh = Sub_MkvChapters(unkEd, 0, unkEd.Count(), [])
    check("mkv unknown-size chapter atom count", unkCh.Count(), 1)
    check("mkv unknown-size chapter atom title", unkCh[0].title, "UnkSize")
    check("mkv unknown-size chapter atom start", unkCh[0].startMs, 15000)

    badHuge = TCH_Cat([TCH_EBMLId(&h45B9), TCH_Bin(chr(&h01) + chr(&h00) + chr(&h00) + chr(&h00) + chr(&h80) + chr(&h00) + chr(&h00) + chr(&h01))])
    check("mkv corrupt huge size no crash", Sub_MkvChapters(badHuge, 0, badHuge.Count(), []).Count(), 0)

    finish()
end sub
