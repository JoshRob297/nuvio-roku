' SubtitleContainer.brs - parsers puros de contenedores para AutoSync (Fase 5C).
' Sin SceneGraph ni roUrlTransfer: toda lectura pasa por Sub_Read().
' En runtime Sub_Read() llama a As_RangeRead() (AutoSyncTask); en tests usa src.bytes.

' ---------- Presupuestos y utilidades basicas ----------

function Sub_BudgetFor(profile as dynamic) as object
    p = LCase(Str_Of(profile))
    if p = "high"
        return { profile: "high", maxReq: 20, maxBytes: 4194304&, win: 262144, probeBytes: 65536, probeTimeoutMs: 3000, maxClusters: 20, maxCues: 3000, timeoutMs: 12000 }
    else if p = "mid"
        return { profile: "mid", maxReq: 20, maxBytes: 3145728&, win: 131072, probeBytes: 65536, probeTimeoutMs: 3000, maxClusters: 16, maxCues: 3000, timeoutMs: 10000 }
    end if
    return { profile: "low", maxReq: 16, maxBytes: 1572864&, win: 65536, probeBytes: 65536, probeTimeoutMs: 2500, maxClusters: 12, maxCues: 3000, timeoutMs: 8000 }
end function

function Sub_EmptyBytes() as object
    return CreateObject("roByteArray")
end function

function Sub_BufLen(b as dynamic) as integer
    if b = invalid then return 0
    t = type(b)
    if t <> "roByteArray" and t <> "roArray" then return 0
    return b.Count()
end function

function Sub_ByteAt(b as dynamic, i as integer) as integer
    if b = invalid then return -1
    if i < 0 or i >= b.Count() then return -1
    return ToInt(b[i], 0)
end function

function Sub_Slice(buf as dynamic, start as integer, count as integer) as object
    out = CreateObject("roByteArray")
    n = Sub_BufLen(buf)
    if n = 0 or count <= 0 then return out
    if start < 0 then start = 0
    if start >= n then return out
    last = start + count - 1
    if last >= n then last = n - 1
    for i = start to last
        out.Push(Sub_ByteAt(buf, i))
    end for
    return out
end function

function Sub_BytesCopy(srcBuf as dynamic, fromStart as integer, dst as object) as boolean
    n = Sub_BufLen(srcBuf)
    if n = 0 then return true
    if fromStart < 0 or fromStart >= n then return true
    for i = fromStart to n - 1
        dst.Push(Sub_ByteAt(srcBuf, i))
    end for
    return true
end function

function Sub_Ascii(text as string) as object
    ba = CreateObject("roByteArray")
    ba.FromAsciiString(text)
    return ba
end function

function Sub_ReadStr(buf as dynamic, off as integer, count as integer) as string
    n = Sub_BufLen(buf)
    if off < 0 or count <= 0 or off >= n then return ""
    last = off + count - 1
    if last >= n then last = n - 1
    s = ""
    for i = off to last
        v = Sub_ByteAt(buf, i)
        if v > 0 then s = s + Chr(v)
    end for
    return s
end function

function Sub_U8(buf as dynamic, off as integer) as longinteger
    v = Sub_ByteAt(buf, off)
    if v < 0 then return -1&
    return v * 1&
end function

function Sub_U16BE(buf as dynamic, off as integer) as longinteger
    if Sub_ByteAt(buf, off) < 0 or Sub_ByteAt(buf, off + 1) < 0 then return -1&
    return (Sub_ByteAt(buf, off) * 256&) + Sub_ByteAt(buf, off + 1)
end function

function Sub_U16LE(buf as dynamic, off as integer) as longinteger
    if Sub_ByteAt(buf, off) < 0 or Sub_ByteAt(buf, off + 1) < 0 then return -1&
    return (Sub_ByteAt(buf, off + 1) * 256&) + Sub_ByteAt(buf, off)
end function

function Sub_S16BE(buf as dynamic, off as integer) as integer
    v = Sub_U16BE(buf, off)
    if v < 0 then return 0
    if v >= 32768 then return ToInt(v - 65536, 0)
    return ToInt(v, 0)
end function

function Sub_U32BE(buf as dynamic, off as integer) as longinteger
    for i = 0 to 3
        if Sub_ByteAt(buf, off + i) < 0 then return -1&
    end for
    v = 0&
    for i = 0 to 3
        v = v * 256& + Sub_ByteAt(buf, off + i)
    end for
    return v
end function

function Sub_U32LE(buf as dynamic, off as integer) as longinteger
    for i = 0 to 3
        if Sub_ByteAt(buf, off + i) < 0 then return -1&
    end for
    v = 0&
    for i = 3 to 0 step -1
        v = v * 256& + Sub_ByteAt(buf, off + i)
    end for
    return v
end function

function Sub_U64BE(buf as dynamic, off as integer) as longinteger
    for i = 0 to 7
        if Sub_ByteAt(buf, off + i) < 0 then return -1&
    end for
    v = 0&
    for i = 0 to 7
        v = v * 256& + Sub_ByteAt(buf, off + i)
    end for
    return v
end function

function Sub_AsciiToId(s as string) as longinteger
    v = 0&
    for i = 1 to Len(s)
        v = v * 256& + Asc(Mid(s, i, 1))
    end for
    return v
end function

function Sub_ParseLong(text as string) as longinteger
    t = text.Trim()
    if t = "" then return -1&
    n = 0&
    for i = 1 to Len(t)
        c = Asc(Mid(t, i, 1))
        if c < 48 or c > 57 then return -1&
        n = n * 10& + (c - 48)
    end for
    return n
end function

' ---------- Fuente de lectura con cache por ventanas ----------

function Sub_CtxNew(src as object) as object
    return { src: src, chunks: [] }
end function

function Sub_Read(src as object, off as longinteger, count as integer) as dynamic
    if src = invalid or count <= 0 then return invalid
    size = src.size
    if off < 0& or off >= size then return invalid
    endOff = off + count * 1&
    if endOff > size then endOff = size
    n = ToInt(endOff - off, 0)
    if n <= 0 then return invalid
    if src.maxReq > 0 and ToInt(src.reqCount, 0) >= ToInt(src.maxReq, 0)
        if Str_Of(src.err) = "" then src.err = "budget_requests"
        return invalid
    end if
    if src.maxBytes > 0 and src.bytesUsed + n > src.maxBytes
        if Str_Of(src.err) = "" then src.err = "budget_bytes"
        return invalid
    end if
    if Bool_Of(src.cancelled, false)
        src.err = "cancelled"
        return invalid
    end if
    src.reqCount = ToInt(src.reqCount, 0) + 1
    src.bytesUsed = ToInt(src.bytesUsed, 0) + n
    if Bool_Of(src.mem, false)
        return Sub_Slice(src.bytes, ToInt(off, 0), n)
    end if
    return As_RangeRead(src, off, endOff - 1&)
end function

function Sub_CtxChunkAt(ctx as object, off as longinteger) as dynamic
    chunks = ctx.chunks
    if type(chunks) <> "roArray" then return invalid
    for each c in chunks
        clen = c.bytes.Count()
        if off >= c.start and off < c.start + clen then return c
    end for
    return invalid
end function

' Devuelve un roByteArray con [off, off+count). Cachea bloques de src.win bytes.
function Sub_CtxGet(ctx as object, off as longinteger, count as integer) as dynamic
    src = ctx.src
    if src = invalid or count <= 0 then return invalid
    size = src.size
    if off < 0& or off >= size then return invalid
    win = ToInt(src.win, 0)
    if win < 256 then win = 65536
    endOff = off + count * 1&
    if endOff > size then endOff = size
    out = CreateObject("roByteArray")
    p0 = off
    while p0 < endOff
        chunk = Sub_CtxChunkAt(ctx, p0)
        if chunk = invalid
            clen = win
            if p0 = 0& and src.probeLen <> invalid and ToInt(src.probeLen, 0) > 0
                clen = ToInt(src.probeLen, 0)
                if clen > win then clen = win
            end if
            remainLong = size - p0
            if remainLong < clen * 1& then clen = ToInt(remainLong, 0)
            if clen < 1 then return invalid
            bytes = Sub_Read(src, p0, clen)
            if bytes = invalid then return invalid
            chunk = { start: p0, bytes: bytes }
            if ctx.chunks.Count() >= 20 then ctx.chunks.Shift()
            ctx.chunks.Push(chunk)
        end if
        chunkLen = chunk.bytes.Count()
        inStart = ToInt(p0 - chunk.start, 0)
        if inStart < 0 or inStart >= chunkLen then return invalid
        take = chunkLen - inStart
        remain = ToInt(endOff - p0, 0)
        if take > remain then take = remain
        for i = 0 to take - 1
            out.Push(Sub_ByteAt(chunk.bytes, inStart + i))
        end for
        p0 = p0 + take * 1&
    end while
    return out
end function

' ---------- Rechazo rapido y validacion HTTP Range ----------

function Sub_UrlRejectReason(url as string) as string
    low = LCase(url)
    q = Instr(1, low, "?")
    if q > 0 then low = Left(low, q - 1)
    h = Instr(1, low, "#")
    if h > 0 then low = Left(low, h - 1)
    if Right(low, 5) = ".m3u8" then return "hls_unsupported"
    if Right(low, 4) = ".mpd" then return "dash_unsupported"
    if Right(low, 3) = ".ts" then return "unsupported_stream"
    if Right(low, 4) = ".m4s" then return "dash_unsupported"
    if Instr(1, low, "://127.0.0.1") > 0 or Instr(1, low, "://localhost") > 0
        if Instr(1, low, "/hlsp/") > 0 then return "hls_unsupported"
        return "unsupported_stream"
    end if
    return ""
end function

function Sub_DetectFormatFromHead(head as dynamic, url as string) as string
    rj = Sub_UrlRejectReason(url)
    if rj <> "" then return rj
    n = Sub_BufLen(head)
    if n >= 4 and Sub_ByteAt(head, 0) = 26 and Sub_ByteAt(head, 1) = 69 and Sub_ByteAt(head, 2) = 223 and Sub_ByteAt(head, 3) = 163
        return "mkv"
    end if
    if n >= 8
        t = Sub_ReadStr(head, 4, 4)
        if t = "ftyp" or t = "moov" or t = "mdat" or t = "wide" or t = "free" or t = "skip" or t = "pnot"
            return "mp4"
        end if
    end if
    txt = LCase(Sub_ReadStr(head, 0, n))
    if Left(txt, 7) = "#extm3u" then return "hls_unsupported"
    if Left(txt, 5) = "<?xml" or Left(txt, 4) = "<mpd" or Instr(1, txt, "<mpd") > 0 then return "dash_unsupported"
    if n > 0 and Sub_ByteAt(head, 0) = 71 then return "unsupported_stream"
    return "unrecognized_container"
end function

function Sub_HeadersGet(heads as dynamic, name as string) as string
    if type(heads) <> "roAssociativeArray" then return ""
    want = LCase(name)
    for each k in heads
        if LCase(Str_Of(k)) = want then return Str_Of(heads[k])
    end for
    return ""
end function

function Sub_ParseContentRange(value as string) as object
    out = { ok: false, start: 0&, end: 0&, total: 0& }
    low = LCase(value.Trim())
    if Left(low, 6) <> "bytes " then return out
    rest = Mid(low, 7).Trim()
    slash = Instr(1, rest, "/")
    if slash <= 0 then return out
    span = Left(rest, slash - 1).Trim()
    totalTxt = Mid(rest, slash + 1).Trim()
    if totalTxt = "*" then return out
    dash = Instr(1, span, "-")
    if dash <= 0 then return out
    a = Sub_ParseLong(Left(span, dash - 1).Trim())
    b = Sub_ParseLong(Mid(span, dash + 1).Trim())
    total = Sub_ParseLong(totalTxt)
    if a < 0& or b < 0& or total <= 0& or b < a then return out
    out.ok = true
    out.start = a
    out.end = b
    out.total = total
    return out
end function

function Sub_ValidateRangeResponse(code as integer, heads as dynamic, bodyLen as integer, reqStart as longinteger, reqEnd as longinteger) as object
    out = { ok: false, reason: "", total: 0& }
    if code = 200
        out.reason = "no_range"
        return out
    end if
    if code = 416
        out.reason = "range_not_satisfiable"
        return out
    end if
    if code = 401 or code = 403
        out.reason = "forbidden"
        return out
    end if
    if code <> 206
        out.reason = "http_" + code.ToStr()
        return out
    end if
    cr = Sub_ParseContentRange(Sub_HeadersGet(heads, "content-range"))
    if not cr.ok
        out.reason = "missing_content_range"
        return out
    end if
    if cr.start <> reqStart or cr.end > cr.total - 1&
        out.reason = "unexpected_content_range"
        return out
    end if
    expected = ToInt(reqEnd - reqStart + 1&, 0)
    if bodyLen <= 0 or bodyLen > expected
        out.reason = "unexpected_body"
        return out
    end if
    if bodyLen <> ToInt(cr.end - cr.start + 1&, 0)
        out.reason = "unexpected_body"
        return out
    end if
    out.ok = true
    out.total = cr.total
    return out
end function

' ---------- Punto de entrada ----------

function Sub_Parse(src as object) as object
    out = { ok: false, kind: "", reason: "", cues: [], tracks: [], chapters: [], chaptersReason: "no_chapters", info: {}, stats: {} }
    if src = invalid or type(src) <> "roAssociativeArray" then
        out.reason = "invalid_source"
        return out
    end if
    if type(src.headers) <> "roAssociativeArray" then src.headers = {}
    if src.win = invalid or ToInt(src.win, 0) <= 0 then src.win = 65536
    if src.maxReq = invalid then src.maxReq = 16
    if src.maxBytes = invalid then src.maxBytes = 1572864&
    if src.maxClusters = invalid then src.maxClusters = 12
    if src.reqCount = invalid then src.reqCount = 0
    if src.bytesUsed = invalid then src.bytesUsed = 0
    if src.err = invalid then src.err = ""
    if Bool_Of(src.mem, false)
        if src.size = invalid or src.size <= 0 then src.size = Sub_BufLen(src.bytes)
    end if
    if src.size = invalid or src.size <= 0 then
        out.reason = "invalid_size"
        return out
    end if
    rj = Sub_UrlRejectReason(Str_Of(src.url))
    if rj <> "" then
        out.reason = rj
        return out
    end if
    ctx = Sub_CtxNew(src)
    head = Sub_CtxGet(ctx, 0&, 64)
    if head = invalid then
        out.reason = "range_read_failed"
        if Str_Of(src.err) <> "" then out.reason = Str_Of(src.err)
        out.stats = { requests: ToInt(src.reqCount, 0), bytes: ToInt(src.bytesUsed, 0) }
        return out
    end if
    fmt = Sub_DetectFormatFromHead(head, Str_Of(src.url))
    if fmt = "mkv"
        out = Sub_ParseMkv(src, ctx)
    else if fmt = "mp4"
        out = Sub_ParseMp4(src, ctx)
    else
        out.reason = fmt
    end if
    if out = invalid then out = { ok: false, kind: "", reason: "parse_error", cues: [], tracks: [] }
    if not Bool_Of(out.ok, false) and Str_Of(src.err) <> ""
        er = Str_Of(src.err)
        if er = "budget_requests" or er = "budget_bytes" or er = "cancelled" then out.reason = er
    end if
    out.stats = { requests: ToInt(src.reqCount, 0), bytes: ToInt(src.bytesUsed, 0) }
    if type(out.cues) <> "roArray" then out.cues = []
    if type(out.tracks) <> "roArray" then out.tracks = []
    if type(out.chapters) <> "roArray" then out.chapters = []
    if out.chaptersReason = invalid or Str_Of(out.chaptersReason) = ""
        if out.chapters.Count() > 0 then
            out.chaptersReason = ""
        else
            out.chaptersReason = "no_chapters"
        end if
    end if
    return out
end function

' Presupuesto ligero para modo solo-capitulos (sin escanear clusters de video).
function Sub_ChaptersBudgetFor(profile as dynamic) as object
    p = LCase(Str_Of(profile))
    if p = "high"
        return { profile: "high", maxReq: 3, maxBytes: 524288&, win: 262144, probeBytes: 65536, probeTimeoutMs: 3000, maxClusters: 0, maxCues: 0, timeoutMs: 12000 }
    else if p = "mid"
        return { profile: "mid", maxReq: 3, maxBytes: 393216&, win: 131072, probeBytes: 65536, probeTimeoutMs: 3000, maxClusters: 0, maxCues: 0, timeoutMs: 10000 }
    end if
    return { profile: "low", maxReq: 2, maxBytes: 196608&, win: 65536, probeBytes: 65536, probeTimeoutMs: 2500, maxClusters: 0, maxCues: 0, timeoutMs: 8000 }
end function

' ---------- EBML / MKV ----------

function Sub_EbmlId(buf as dynamic, off as integer, limit as integer) as object
    out = { ok: false, id: 0&, len: 0 }
    b = Sub_ByteAt(buf, off)
    if b <= 0 or off >= limit then return out
    n = 0
    if b >= 128
        n = 1
    else if b >= 64
        n = 2
    else if b >= 32
        n = 3
    else if b >= 16
        n = 4
    else
        return out
    end if
    if off + n > limit then return out
    v = 0&
    for i = 0 to n - 1
        v = v * 256& + Sub_ByteAt(buf, off + i)
    end for
    out.ok = true
    out.id = v
    out.len = n
    return out
end function

function Sub_EbmlSize(buf as dynamic, off as integer, limit as integer) as object
    out = { ok: false, size: 0&, len: 0, unknown: false }
    b = Sub_ByteAt(buf, off)
    if b <= 0 or off >= limit then return out
    n = 1
    mask = 128
    while n <= 8 and (b and mask) = 0
        n = n + 1
        mask = mask \ 2
    end while
    if n > 8 or off + n > limit then return out
    first = b and (mask - 1)
    v = first * 1&
    allOnes = (first = mask - 1)
    for i = 1 to n - 1
        c = Sub_ByteAt(buf, off + i)
        if c < 0 then return out
        v = v * 256& + c
        if c <> 255 then allOnes = false
    end for
    out.ok = true
    out.len = n
    out.unknown = allOnes
    if allOnes
        out.size = -1&
    else
        out.size = v
    end if
    return out
end function

function Sub_Vint(buf as dynamic, off as integer, limit as integer) as object
    out = { ok: false, value: 0&, len: 0 }
    b = Sub_ByteAt(buf, off)
    if b <= 0 or off >= limit then return out
    n = 1
    mask = 128
    while n <= 8 and (b and mask) = 0
        n = n + 1
        mask = mask \ 2
    end while
    if n > 8 or off + n > limit then return out
    v = (b and (mask - 1)) * 1&
    for i = 1 to n - 1
        c = Sub_ByteAt(buf, off + i)
        if c < 0 then return out
        v = v * 256& + c
    end for
    out.ok = true
    out.value = v
    out.len = n
    return out
end function

function Sub_EbmlHeader(buf as dynamic, off as integer, limit as integer) as object
    out = { ok: false, id: 0&, size: 0&, dataOff: 0&, headerLen: 0, unknown: false }
    id = Sub_EbmlId(buf, off, limit)
    if not id.ok then return out
    sz = Sub_EbmlSize(buf, off + id.len, limit)
    if not sz.ok then return out
    out.ok = true
    out.id = id.id
    out.size = sz.size
    out.unknown = sz.unknown
    out.headerLen = id.len + sz.len
    out.dataOff = off * 1& + out.headerLen
    return out
end function

function Sub_EbmlUint(buf as dynamic, start as integer, count as integer) as longinteger
    v = 0&
    if count <= 0 or count > 8 then return 0&
    for i = 0 to count - 1
        c = Sub_ByteAt(buf, start + i)
        if c < 0 then return v
        v = v * 256& + c
    end for
    return v
end function

function Sub_MkvSeekHead(buf as dynamic, start as integer, count as integer, seek as object) as boolean
    p0 = start
    limit = start + count
    while p0 < limit
        el = Sub_EbmlHeader(buf, p0, limit)
        if not el.ok then exit while
        endPos = limit
        if not el.unknown
            endPos = ToInt(el.dataOff + el.size, 0)
            if endPos > limit or endPos < ToInt(el.dataOff, 0) then exit while
        end if
        if el.id = &h4DBB
            spos = ToInt(el.dataOff, 0)
            seekId = 0&
            seekPos = -1&
            while spos < endPos
                ch = Sub_EbmlHeader(buf, spos, endPos)
                if not ch.ok then exit while
                chEnd = endPos
                if not ch.unknown then chEnd = ToInt(ch.dataOff + ch.size, 0)
                if chEnd > endPos or chEnd < ToInt(ch.dataOff, 0) then exit while
                if ch.id = &h53AB
                    seekId = 0&
                    for k = 0 to ToInt(ch.size, 0) - 1
                        seekId = seekId * 256& + Sub_ByteAt(buf, ToInt(ch.dataOff, 0) + k)
                    end for
                else if ch.id = &h53AC
                    seekPos = Sub_EbmlUint(buf, ToInt(ch.dataOff, 0), ToInt(ch.size, 0))
                end if
                spos = chEnd
            end while
            if seekPos >= 0& and seekId <> 0& then seek[seekId.ToStr()] = seekPos
        end if
        p0 = endPos
    end while
    return true
end function

function Sub_MkvTrackEntry(buf as dynamic, start as integer, count as integer) as object
    tr = { number: 0, type: 0, codec: "", language: "", langIetf: "", name: "" }
    p0 = start
    limit = start + count
    while p0 < limit
        el = Sub_EbmlHeader(buf, p0, limit)
        if not el.ok then exit while
        endPos = limit
        if not el.unknown then endPos = ToInt(el.dataOff + el.size, 0)
        if endPos > limit or endPos < ToInt(el.dataOff, 0) then exit while
        d = ToInt(el.dataOff, 0)
        ln = ToInt(el.size, 0)
        if el.id = &hD7 then tr.number = ToInt(Sub_EbmlUint(buf, d, ln), 0)
        if el.id = &h83 then tr.type = ToInt(Sub_EbmlUint(buf, d, ln), 0)
        if el.id = &h86 then tr.codec = Sub_ReadStr(buf, d, ln)
        if el.id = &h22B59C then tr.language = Sub_ReadStr(buf, d, ln)
        if el.id = &h22B59D then tr.langIetf = Sub_ReadStr(buf, d, ln)
        if el.id = &h536E then tr.name = Sub_ReadStr(buf, d, ln)
        p0 = endPos
    end while
    return tr
end function

function Sub_MkvTracks(buf as dynamic, start as integer, count as integer) as object
    tracks = []
    p0 = start
    limit = start + count
    while p0 < limit
        el = Sub_EbmlHeader(buf, p0, limit)
        if not el.ok then exit while
        endPos = limit
        if not el.unknown then endPos = ToInt(el.dataOff + el.size, 0)
        if endPos > limit or endPos < ToInt(el.dataOff, 0) then exit while
        if el.id = &hAE
            t = Sub_MkvTrackEntry(buf, ToInt(el.dataOff, 0), ToInt(el.size, 0))
            if t.number > 0 then tracks.Push(t)
        end if
        p0 = endPos
    end while
    return tracks
end function

function Sub_MkvInfo(buf as dynamic, start as integer, count as integer) as object
    info = { tsScale: 1000000&, duration: 0.0 }
    p0 = start
    limit = start + count
    while p0 < limit
        el = Sub_EbmlHeader(buf, p0, limit)
        if not el.ok then exit while
        endPos = limit
        if not el.unknown then endPos = ToInt(el.dataOff + el.size, 0)
        if endPos > limit or endPos < ToInt(el.dataOff, 0) then exit while
        if el.id = &h2AD7B1
            v = Sub_EbmlUint(buf, ToInt(el.dataOff, 0), ToInt(el.size, 0))
            if v > 0& then info.tsScale = v
        end if
        p0 = endPos
    end while
    return info
end function

function Sub_MkvCuePoints(buf as dynamic, start as integer, count as integer) as object
    out = []
    p0 = start
    limit = start + count
    while p0 < limit
        el = Sub_EbmlHeader(buf, p0, limit)
        if not el.ok then exit while
        endPos = limit
        if not el.unknown then endPos = ToInt(el.dataOff + el.size, 0)
        if endPos > limit or endPos < ToInt(el.dataOff, 0) then exit while
        if el.id = &hBB
            cpTime = 0&
            positions = []
            spos = ToInt(el.dataOff, 0)
            while spos < endPos
                ch = Sub_EbmlHeader(buf, spos, endPos)
                if not ch.ok then exit while
                chEnd = endPos
                if not ch.unknown then chEnd = ToInt(ch.dataOff + ch.size, 0)
                if chEnd > endPos or chEnd < ToInt(ch.dataOff, 0) then exit while
                if ch.id = &hB3
                    cpTime = Sub_EbmlUint(buf, ToInt(ch.dataOff, 0), ToInt(ch.size, 0))
                else if ch.id = &hB7
                    posEntry = { track: 0, clusterPos: -1&, relPos: 0&, hasPos: false }
                    p2 = ToInt(ch.dataOff, 0)
                    pEnd = chEnd
                    while p2 < pEnd
                        c2 = Sub_EbmlHeader(buf, p2, pEnd)
                        if not c2.ok then exit while
                        e2 = pEnd
                        if not c2.unknown then e2 = ToInt(c2.dataOff + c2.size, 0)
                        if e2 > pEnd or e2 < ToInt(c2.dataOff, 0) then exit while
                        if c2.id = &hF7 then posEntry.track = ToInt(Sub_EbmlUint(buf, ToInt(c2.dataOff, 0), ToInt(c2.size, 0)), 0)
                        if c2.id = &hF1
                            posEntry.clusterPos = Sub_EbmlUint(buf, ToInt(c2.dataOff, 0), ToInt(c2.size, 0))
                            posEntry.hasPos = true
                        end if
                        if c2.id = &hF0 then posEntry.relPos = Sub_EbmlUint(buf, ToInt(c2.dataOff, 0), ToInt(c2.size, 0))
                        p2 = e2
                    end while
                    if posEntry.hasPos and posEntry.track > 0 then positions.Push(posEntry)
                end if
                spos = chEnd
            end while
            for each pe in positions
                out.Push({ time: cpTime, track: pe.track, clusterPos: pe.clusterPos, relPos: pe.relPos, hasPos: true })
            end for
        end if
        p0 = endPos
    end while
    return out
end function

function Sub_FinalizeRefCues(raw as object) as object
    ' raw: [{startMs, endMs?, durationMs?, text?}] -> timelines ordenadas y acotadas 1..4000 ms.
    if type(raw) <> "roArray" then return []
    sorted = Sub_SortCuesMs(raw)
    uniq = []
    for each c in sorted
        if uniq.Count() > 0
            prev = uniq[uniq.Count() - 1]
            if prev.startMs = c.startMs and prev.endMs = c.endMs then continue for
        end if
        uniq.Push(c)
    end for
    out = []
    n = uniq.Count()
    for i = 0 to n - 1
        c = uniq[i]
        startMs = c.startMs
        if startMs < 0 then startMs = 0.0
        dur = 0.0
        if c.durationMs <> invalid and c.durationMs > 0 then dur = c.durationMs
        if dur <= 0 and c.endMs <> invalid and c.endMs > startMs then dur = c.endMs - startMs
        if dur <= 0
            if i + 1 < n and uniq[i + 1].startMs > startMs
                dur = uniq[i + 1].startMs - startMs
                if dur > 4000 then dur = 4000
            else
                dur = 2000
            end if
        end if
        if dur < 1 then dur = 1
        endMs = startMs + dur
        text = ""
        if c.text <> invalid then text = Str_Of(c.text)
        out.Push({ startMs: startMs, endMs: endMs, text: text })
    end for
    return out
end function

function Sub_SortCuesMs(list as object) as object
    n = list.Count()
    if n < 2 then return list
    cur = list
    width = 1
    while width < n
        nxt = []
        i = 0
        while i < n
            midIdx = i + width
            if midIdx > n then midIdx = n
            rightEnd = i + width * 2
            if rightEnd > n then rightEnd = n
            li = i
            ri = midIdx
            while li < midIdx and ri < rightEnd
                if cur[li].startMs <= cur[ri].startMs
                    nxt.Push(cur[li])
                    li = li + 1
                else
                    nxt.Push(cur[ri])
                    ri = ri + 1
                end if
            end while
            while li < midIdx
                nxt.Push(cur[li])
                li = li + 1
            end while
            while ri < rightEnd
                nxt.Push(cur[ri])
                ri = ri + 1
            end while
            i = rightEnd
        end while
        cur = nxt
        width = width * 2
    end while
    return cur
end function

function Sub_CodecIsText(codec as string) as boolean
    c = UCase(codec.Trim())
    return c = "S_TEXT/UTF8" or c = "S_TEXT/ASS" or c = "S_TEXT/SSA" or c = "S_TEXT/WEBVTT" or c = "S_TEXT/USF" or c = "S_TEXT/TTML"
end function

function Sub_CodecIsBitmap(codec as string) as boolean
    c = UCase(codec.Trim())
    return c = "S_HDMV/PGS" or c = "S_HDMV/TEXTST" or c = "S_VOBSUB" or c = "S_VOBSUB/ZLIB" or c = "S_DVBSUB" or c = "S_IMAGE/BMP"
end function

function Sub_DecodeTextBytes(buf as dynamic, start as integer, count as integer) as string
    out = ""
    limit = start + count
    if limit > Sub_BufLen(buf) then limit = Sub_BufLen(buf)
    i = start
    while i < limit
        v = Sub_ByteAt(buf, i)
        if v >= 32 or v = 10 or v = 9
            out = out + Chr(v)
        else if v = 13
            out = out + " "
        end if
        i = i + 1
    end while
    return out.Trim()
end function

function Sub_ParseTimeText(text as string) as longinteger
    t = text.Trim().Replace(",", ".")
    parts = t.Split(":")
    if parts.Count() < 2 then return -1&
    total = 0.0
    for each p in parts
        total = total * 60.0 + p.ToFloat()
    end for
    if total < 0 then return -1&
    return Int(total * 1000.0 + 0.5)
end function

' Busca timestamps embebidos en texto ASS ("Dialogue: ...,start,end,...") o WebVTT ("a --> b").
function Sub_ExtractCueTimes(text as string) as object
    out = { found: false, startMs: 0&, endMs: 0& }
    if text = "" then return out
    trimmed = text.Trim()
    low = LCase(trimmed)
    if Left(low, 9) = "dialogue:"
        body = Mid(trimmed, 10).Trim()
        parts = body.Split(",")
        if parts.Count() >= 3
            a = Sub_ParseTimeText(parts[1])
            b = Sub_ParseTimeText(parts[2])
            if a >= 0& and b > a
                out.found = true
                out.startMs = a
                out.endMs = b
                return out
            end if
        end if
    end if
    arrow = Instr(1, trimmed, "-->")
    if arrow > 0
        line = trimmed
        nl = Instr(1, trimmed, chr(10))
        if nl > 0 then line = Left(trimmed, nl - 1)
        arrow = Instr(1, line, "-->")
        if arrow > 0
            a = Sub_ParseTimeText(Left(line, arrow - 1))
            rest = Mid(line, arrow + 3).Trim()
            sp = Instr(1, rest, " ")
            if sp > 0 then rest = Left(rest, sp - 1)
            b = Sub_ParseTimeText(rest)
            if a >= 0& and b > a
                out.found = true
                out.startMs = a
                out.endMs = b
                return out
            end if
        end if
    end if
    return out
end function

function Sub_MkvParseBlockHeader(buf as dynamic, start as integer, limit as integer) as object
    out = { ok: false, track: 0, relMs: 0, dataStart: 0 }
    tr = Sub_Vint(buf, start, limit)
    if not tr.ok then return out
    p = start + tr.len
    if p + 3 > limit then return out
    rel = Sub_S16BE(buf, p)
    out.ok = true
    out.track = ToInt(tr.value, 0)
    out.relMs = rel
    out.dataStart = p + 3
    return out
end function

function Sub_MkvReadClusterBlocks(buf as dynamic, clusterStart as integer, count as integer, tsScale as longinteger, wantTrack as integer, codec as string) as object
    out = { cues: [], complete: false }
    bufLimit = clusterStart + count
    el = Sub_EbmlHeader(buf, clusterStart, bufLimit)
    if not el.ok or el.id <> &h1F43B675 then return out
    p0 = ToInt(el.dataOff, 0)
    limit = bufLimit
    if not el.unknown
        if el.size > 0&
            maxSpan = (bufLimit - clusterStart - el.headerLen) * 1&
            if el.size < maxSpan then limit = clusterStart + el.headerLen + ToInt(el.size, 0)
        end if
    end if
    clusterTime = 0&
    blocks = []
    while p0 < limit
        ch = Sub_EbmlHeader(buf, p0, limit)
        if not ch.ok then exit while
        cEnd = limit
        if not ch.unknown then cEnd = ToInt(ch.dataOff + ch.size, 0)
        if cEnd > limit or cEnd < ToInt(ch.dataOff, 0) then exit while
        if ch.id = &hE7
            clusterTime = Sub_EbmlUint(buf, ToInt(ch.dataOff, 0), ToInt(ch.size, 0))
        else if ch.id = &hA3
            bh = Sub_MkvParseBlockHeader(buf, ToInt(ch.dataOff, 0), cEnd)
            if bh.ok and bh.track = wantTrack
                blocks.Push({ rel: bh.relMs, dur: 0.0, dataStart: bh.dataStart, dataEnd: cEnd })
            end if
        else if ch.id = &hA0
            spos = ToInt(ch.dataOff, 0)
            bBlock = invalid
            durMs = 0.0
            while spos < cEnd
                g = Sub_EbmlHeader(buf, spos, cEnd)
                if not g.ok then exit while
                gEnd = cEnd
                if not g.unknown then gEnd = ToInt(g.dataOff + g.size, 0)
                if gEnd > cEnd or gEnd < ToInt(g.dataOff, 0) then exit while
                if g.id = &hA1
                    bh = Sub_MkvParseBlockHeader(buf, ToInt(g.dataOff, 0), gEnd)
                    if bh.ok and bh.track = wantTrack then bBlock = { rel: bh.relMs, dataStart: bh.dataStart, dataEnd: gEnd }
                else if g.id = &h9B
                    v = Sub_EbmlUint(buf, ToInt(g.dataOff, 0), ToInt(g.size, 0))
                    durMs = v * 1.0
                end if
                spos = gEnd
            end while
            if bBlock <> invalid
                blocks.Push({ rel: bBlock.rel, dur: durMs, dataStart: bBlock.dataStart, dataEnd: bBlock.dataEnd })
            end if
        end if
        p0 = cEnd
    end while
    scaleMs = tsScale / 1000000.0
    for each b in blocks
        startMs = (clusterTime * 1.0 + b.rel) * scaleMs
        endMs = 0.0
        durationMs = 0.0
        if b.dur > 0 then durationMs = b.dur * scaleMs
        text = ""
        if b.dataEnd > b.dataStart
            raw = Sub_DecodeTextBytes(buf, b.dataStart, b.dataEnd - b.dataStart)
            if UCase(codec) = "S_TEXT/UTF8" then
                text = raw
            else
                text = raw
                tm = Sub_ExtractCueTimes(raw)
                if tm.found
                    startMs = tm.startMs * 1.0
                    endMs = tm.endMs * 1.0
                end if
            end if
        end if
        if startMs < 0 then startMs = 0.0
        if endMs > startMs then
            out.cues.Push({ startMs: startMs, endMs: endMs, text: text })
        else
            out.cues.Push({ startMs: startMs, endMs: 0.0, durationMs: durationMs, text: text })
        end if
    end for
    out.complete = true
    return out
end function

' ---------- Capitulos MKV/WebM (EBML Chapters) y MP4 (chpl) ----------

function Sub_LangBase(tag as string) as string
    t = LCase(Str_Of(tag).Trim())
    if t = "" then return ""
    cut = Instr(1, t, "-")
    if cut > 0 then t = Left(t, cut - 1)
    cut = Instr(1, t, "_")
    if cut > 0 then t = Left(t, cut - 1)
    return t
end function

function Sub_LangCanon(tag as string) as string
    b = Sub_LangBase(tag)
    if b = "" then return ""
    map = { spa: "es", es: "es", eng: "en", en: "en", por: "pt", pt: "pt", fra: "fr", fre: "fr", fr: "fr", deu: "de", ger: "de", de: "de", ita: "it", it: "it", jpn: "ja", ja: "ja", kor: "ko", ko: "ko", zho: "zh", chi: "zh", zh: "zh", rus: "ru", ru: "ru", pol: "pl", pl: "pl", nld: "nl", dut: "nl", nl: "nl", tur: "tr", tr: "tr", ron: "ro", rum: "ro", ro: "ro", hun: "hu", hu: "hu", ces: "cs", cze: "cs", cs: "cs" }
    if map.DoesExist(b) then return map[b]
    return b
end function

function Sub_LangMatches(tag as string, want as string) as boolean
    a = Sub_LangCanon(tag)
    b = Sub_LangCanon(want)
    if a = "" or b = "" then return false
    return a = b
end function

function Sub_ChaptersPickDisplay(displays as object, prefLangs as dynamic) as string
    if type(displays) <> "roArray" or displays.Count() = 0 then return ""
    if type(prefLangs) = "roArray"
        for each pref in prefLangs
            want = Str_Of(pref)
            if want = "" then continue for
            for each d in displays
                if Sub_LangMatches(Str_Of(d.lang), want) or Sub_LangMatches(Str_Of(d.ietf), want)
                    return Str_Of(d.title)
                end if
            end for
        end for
    end if
    return Str_Of(displays[0].title)
end function

function Sub_MkvChapterDisplay(buf as dynamic, start as integer, count as integer) as object
    disp = { title: "", lang: "", ietf: "" }
    p0 = start
    limit = start + count
    while p0 < limit
        el = Sub_EbmlHeader(buf, p0, limit)
        if not el.ok then exit while
        d = ToInt(el.dataOff, 0)
        endPos = limit
        if not el.unknown
            if el.size < 0& or el.dataOff + el.size > limit * 1& then exit while
            endPos = ToInt(el.dataOff + el.size, 0)
        end if
        if endPos < d or endPos <= p0 then exit while
        ln = endPos - d
        if el.id = &h85 then disp.title = Sub_ReadStr(buf, d, ln)
        if el.id = &h437C then disp.lang = Sub_ReadStr(buf, d, ln)
        if el.id = &h437D then disp.ietf = Sub_ReadStr(buf, d, ln)
        p0 = endPos
    end while
    return disp
end function

function Sub_MkvChapterAtom(buf as dynamic, start as integer, count as integer, prefLangs as dynamic) as dynamic
    hasStart = false
    startNs = 0&
    hasEnd = false
    endNs = 0&
    displays = []
    p0 = start
    limit = start + count
    while p0 < limit
        el = Sub_EbmlHeader(buf, p0, limit)
        if not el.ok then exit while
        d = ToInt(el.dataOff, 0)
        endPos = limit
        if not el.unknown
            if el.size < 0& or el.dataOff + el.size > limit * 1& then exit while
            endPos = ToInt(el.dataOff + el.size, 0)
        end if
        if endPos < d or endPos <= p0 then exit while
        ln = endPos - d
        if el.id = &h91
            startNs = Sub_EbmlUint(buf, d, ln)
            hasStart = true
        else if el.id = &h92
            endNs = Sub_EbmlUint(buf, d, ln)
            hasEnd = true
        else if el.id = &h80
            displays.Push(Sub_MkvChapterDisplay(buf, d, ln))
        end if
        p0 = endPos
    end while
    if not hasStart then return invalid
    ch = { startMs: startNs / 1000000.0, title: Sub_ChaptersPickDisplay(displays, prefLangs) }
    if hasEnd and endNs > startNs then ch.endMs = endNs / 1000000.0
    return ch
end function

function Sub_MkvChapters(buf as dynamic, start as integer, count as integer, prefLangs as dynamic) as object
    out = []
    p0 = start
    limit = start + count
    while p0 < limit and out.Count() = 0
        el = Sub_EbmlHeader(buf, p0, limit)
        if not el.ok then exit while
        d = ToInt(el.dataOff, 0)
        endPos = limit
        if not el.unknown
            if el.size < 0& or el.dataOff + el.size > limit * 1& then exit while
            endPos = ToInt(el.dataOff + el.size, 0)
        end if
        if endPos < d or endPos <= p0 then exit while
        if el.id = &h45B9
            p2 = d
            while p2 < endPos
                chEl = Sub_EbmlHeader(buf, p2, endPos)
                if not chEl.ok then exit while
                chD = ToInt(chEl.dataOff, 0)
                chEnd = endPos
                if not chEl.unknown
                    if chEl.size < 0& or chEl.dataOff + chEl.size > endPos * 1& then exit while
                    chEnd = ToInt(chEl.dataOff + chEl.size, 0)
                end if
                if chEnd < chD or chEnd <= p2 then exit while
                if chEl.id = &hB6
                    ch = Sub_MkvChapterAtom(buf, chD, chEnd - chD, prefLangs)
                    if ch <> invalid then out.Push(ch)
                end if
                p2 = chEnd
            end while
        end if
        p0 = endPos
    end while
    return Sub_ChaptersNormalize(out)
end function

function Sub_ChaptersNormalize(list as dynamic) as object
    if type(list) <> "roArray" then return []
    out = []
    for each c in list
        if type(c) <> "roAssociativeArray" then continue for
        s = c.startMs
        if s = invalid then continue for
        if s < 0 then continue for
        ch = { startMs: s * 1.0, title: Str_Of(c.title).Trim() }
        if c.endMs <> invalid then
            e = c.endMs * 1.0
            if e > ch.startMs then ch.endMs = e
        end if
        out.Push(ch)
        if out.Count() >= 500 then exit for
    end for
    n = out.Count()
    if n < 2 then return out
    for i = 1 to n - 1
        cur = out[i]
        j = i - 1
        while j >= 0 and out[j].startMs > cur.startMs
            out[j + 1] = out[j]
            j = j - 1
        end while
        out[j + 1] = cur
    end for
    uniq = []
    for each c in out
        if uniq.Count() > 0 and uniq[uniq.Count() - 1].startMs = c.startMs then continue for
        uniq.Push(c)
    end for
    return uniq
end function

function Sub_ParseMkv(src as object, ctx as object) as object
    out = { ok: false, kind: "mkv", reason: "", cues: [], tracks: [], chapters: [], chaptersReason: "no_chapters", info: {}, stats: {} }
    head = Sub_CtxGet(ctx, 0&, 16)
    if head = invalid then
        out.reason = "range_read_failed"
        return out
    end if
    ebml = Sub_EbmlHeader(head, 0, head.Count())
    if not ebml.ok or ebml.id <> &h1A45DFA3 then
        out.reason = "invalid_ebml"
        return out
    end if
    segOff = ebml.dataOff + ebml.size
    segHead = Sub_CtxGet(ctx, segOff, 16)
    if segHead = invalid then
        out.reason = "invalid_segment"
        return out
    end if
    seg = Sub_EbmlHeader(segHead, 0, segHead.Count())
    if not seg.ok or seg.id <> &h18538067 then
        out.reason = "invalid_segment"
        return out
    end if
    segData = segOff + seg.dataOff
    segEnd = src.size
    if not seg.unknown
        cand = segData + seg.size
        if cand < segEnd then segEnd = cand
    end if

    seek = {}
    tracks = []
    chapters = []
    prefLangs = src.prefLangs
    if type(prefLangs) <> "roArray" then prefLangs = []
    tsScale = 1000000&
    cuePoints = []
    firstWin = src.win
    firstEnd = firstWin
    if firstEnd > segEnd then firstEnd = segEnd
    p0 = segData
    while p0 + 4 <= firstEnd
        hdr = Sub_CtxGet(ctx, p0, 16)
        if hdr = invalid then exit while
        el = Sub_EbmlHeader(hdr, 0, hdr.Count())
        if not el.ok then exit while
        absData = p0 + el.headerLen
        if el.unknown then exit while
        elEnd = absData + el.size
        if elEnd > segEnd then elEnd = segEnd
        if el.id = &h114D9B74
            cnt = 131072
            if el.size < 131072& then cnt = ToInt(el.size, 0)
            content = Sub_CtxGet(ctx, absData, cnt)
            if content <> invalid then Sub_MkvSeekHead(content, 0, content.Count(), seek)
        else if el.id = &h1549A966
            cnt = 65536
            if el.size < 65536& then cnt = ToInt(el.size, 0)
            content = Sub_CtxGet(ctx, absData, cnt)
            if content <> invalid
                inf = Sub_MkvInfo(content, 0, content.Count())
                tsScale = inf.tsScale
            end if
        else if el.id = &h1654AE6B
            cnt = 262144
            if el.size < 262144& then cnt = ToInt(el.size, 0)
            content = Sub_CtxGet(ctx, absData, cnt)
            if content <> invalid then tracks = Sub_MkvTracks(content, 0, content.Count())
        else if el.id = &h1C53BB6B
            cnt = 262144
            if el.size < 262144& then cnt = ToInt(el.size, 0)
            content = Sub_CtxGet(ctx, absData, cnt)
            if content <> invalid then cuePoints = Sub_MkvCuePoints(content, 0, content.Count())
        else if el.id = &h1043A770
            cnt = 131072
            if el.size < 131072& then cnt = ToInt(el.size, 0)
            content = Sub_CtxGet(ctx, absData, cnt)
            if content <> invalid then chapters = Sub_MkvChapters(content, 0, content.Count(), prefLangs)
        else if el.id = &h1F43B675
            ' No escanear clusters en la ventana inicial: se saltan por tamano.
        end if
        if elEnd <= p0 then exit while
        p0 = elEnd
        if p0 >= firstEnd then exit while
    end while

    ' Tracks via SeekHead si no estaban en la primera ventana.
    if tracks.Count() = 0 and seek.DoesExist("357149030")
        ' &h1549A966 Info no es tracks; placeholder; Tracks = 374648427 (&h1654AE6B)
    end if
    if tracks.Count() = 0 and seek.DoesExist("374648427")
        abs = segData + seek["374648427"]
        hdr = Sub_CtxGet(ctx, abs, 16)
        if hdr <> invalid
            el = Sub_EbmlHeader(hdr, 0, hdr.Count())
            if el.ok and el.id = &h1654AE6B and not el.unknown
                cnt = 262144
                if el.size < 262144& then cnt = ToInt(el.size, 0)
                content = Sub_CtxGet(ctx, abs + el.headerLen, cnt)
                if content <> invalid then tracks = Sub_MkvTracks(content, 0, content.Count())
            end if
        end if
    end if
    ' Capitulos via SeekHead si no estaban en la primera ventana.
    if chapters.Count() = 0
        chKey = (&h1043A770).ToStr()
        if seek.DoesExist(chKey)
            abs = segData + seek[chKey]
            hdr = Sub_CtxGet(ctx, abs, 16)
            if hdr <> invalid
                el = Sub_EbmlHeader(hdr, 0, hdr.Count())
                if el.ok and el.id = &h1043A770 and not el.unknown
                    cnt = 131072
                    if el.size < 131072& then cnt = ToInt(el.size, 0)
                    content = Sub_CtxGet(ctx, abs + el.headerLen, cnt)
                    if content <> invalid then chapters = Sub_MkvChapters(content, 0, content.Count(), prefLangs)
                end if
            end if
        end if
    end if
    out.chapters = chapters
    if chapters.Count() > 0 then out.chaptersReason = "" else out.chaptersReason = "no_chapters"
    if tracks.Count() = 0
        out.reason = "tracks_not_found"
        return out
    end if

    textTracks = []
    bitmapTracks = []
    for each t in tracks
        if t.type = 17 or Left(UCase(t.codec), 7) = "S_TEXT/" or Left(UCase(t.codec), 2) = "S_"
            if Sub_CodecIsText(t.codec)
                textTracks.Push(t)
            else if Sub_CodecIsBitmap(t.codec)
                bitmapTracks.Push(t)
            end if
        end if
    end for
    out.tracks = tracks
    if textTracks.Count() = 0
        if bitmapTracks.Count() > 0
            out.reason = "bitmap_subtitle"
        else
            out.reason = "no_text_track"
        end if
        return out
    end if
    chosen = textTracks[0]

    ' Cues: SeekHead o busqueda acotada en la cola.
    posCues = -1&
    if seek.DoesExist("476582395") then
        ' &h1C53BB6B = 476582507? calculado abajo por ID numerico exacto.
    end if
    cuesIdKey = (&h1C53BB6B).ToStr()
    if seek.DoesExist(cuesIdKey) then posCues = segData + seek[cuesIdKey]
    if posCues < 0& and cuePoints.Count() = 0
        posCues = Sub_MkvTailFindCues(src, ctx, segEnd)
    end if
    if posCues >= 0&
        hdr = Sub_CtxGet(ctx, posCues, 16)
        if hdr <> invalid
            el = Sub_EbmlHeader(hdr, 0, hdr.Count())
            if el.ok and el.id = &h1C53BB6B and not el.unknown
                cnt = 262144
                if el.size < 262144& then cnt = ToInt(el.size, 0)
                content = Sub_CtxGet(ctx, posCues + el.headerLen, cnt)
                if content <> invalid then cuePoints = Sub_MkvCuePoints(content, 0, content.Count())
            end if
        end if
    end if

    ' Cues con pista de subtitulo: linea de tiempo directa y barata.
    counts = {}
    for each cp in cuePoints
        k = cp.track.ToStr()
        cur = 1
        if counts.DoesExist(k) then cur = ToInt(counts[k], 0) + 1
        counts[k] = cur
    end for
    subTrackNum = 0
    for each t in textTracks
        k = t.number.ToStr()
        if counts.DoesExist(k) and ToInt(counts[k], 0) > 0
            subTrackNum = t.number
            chosen = t
            exit for
        end if
    end for
    if subTrackNum > 0
        scaleMs = tsScale / 1000000.0
        raw = []
        seen = {}
        for each cp in cuePoints
            if cp.track = subTrackNum
                startMs = cp.time * scaleMs
                key = Int(startMs + 0.5).ToStr()
                if not seen.DoesExist(key)
                    seen[key] = true
                    raw.Push({ startMs: startMs, endMs: 0.0, durationMs: 0.0, text: "" })
                end if
            end if
        end for
        cues = Sub_FinalizeRefCues(raw)
        out.cues = cues
        out.info = { source: "cues", track: chosen.number, codec: chosen.codec, language: chosen.language, cuePoints: cuePoints.Count(), tsScale: tsScale }
        if cues.Count() = 0
            out.reason = "no_reference_cues"
            return out
        end if
        out.ok = true
        return out
    end if

    ' Fallback acotado: leer clusters (por cues de video o primeros clusters) y parsear bloques.
    clusterPositions = []
    for each cp in cuePoints
        if cp.hasPos then clusterPositions.Push(cp.clusterPos)
    end for
    if clusterPositions.Count() = 0
        clusterPositions = Sub_MkvScanClusterPositions(src, ctx, segData, segEnd, ToInt(src.maxClusters, 0))
    end if
    picked = Sub_PickEvenly(clusterPositions, ToInt(src.maxClusters, 0))
    raw = []
    parsedClusters = 0
    for each cpOff in picked
        if Bool_Of(src.cancelled, false) then exit for
        if Str_Of(src.err) <> "" then exit for
        abs = segData + cpOff
        hdr = Sub_CtxGet(ctx, abs, 16)
        if hdr = invalid then exit for
        cl = Sub_EbmlHeader(hdr, 0, hdr.Count())
        if not cl.ok or cl.id <> &h1F43B675 then continue for
        readLen = 32768
        if cl.unknown then readLen = 32768
        if not cl.unknown and cl.size < readLen then readLen = ToInt(cl.size, 0) + cl.headerLen
        if readLen < 64 then readLen = 64
        content = Sub_CtxGet(ctx, abs, readLen)
        if content = invalid then exit for
        parsed = Sub_MkvReadClusterBlocks(content, 0, content.Count(), tsScale, chosen.number, chosen.codec)
        if parsed.complete then parsedClusters = parsedClusters + 1
        for each c in parsed.cues
            raw.Push(c)
        end for
    end for
    cues = Sub_FinalizeRefCues(raw)
    out.cues = cues
    out.info = { source: "clusters", track: chosen.number, codec: chosen.codec, language: chosen.language, clusters: parsedClusters, tsScale: tsScale }
    if cues.Count() = 0
        if Str_Of(src.err) <> "" then
            out.reason = Str_Of(src.err)
        else
            out.reason = "no_reference_cues"
        end if
        return out
    end if
    out.ok = true
    return out
end function

function Sub_MkvTailFindCues(src as object, ctx as object, segEnd as longinteger) as longinteger
    size = src.size
    span = 131072
    if size < span then span = ToInt(size, 0)
    if span < 16 then return -1&
    start = size - span
    tail = Sub_CtxGet(ctx, start, span)
    if tail = invalid then return -1&
    n = tail.Count()
    for i = n - 8 to 0 step -1
        if Sub_ByteAt(tail, i) = 28 and Sub_ByteAt(tail, i + 1) = 83 and Sub_ByteAt(tail, i + 2) = 187 and Sub_ByteAt(tail, i + 3) = 107
            hdr = Sub_Slice(tail, i, 16)
            el = Sub_EbmlHeader(hdr, 0, hdr.Count())
            if el.ok and el.id = &h1C53BB6B and not el.unknown
                abs = start + i
                if abs + el.headerLen + el.size <= segEnd then return abs
            end if
        end if
    end for
    return -1&
end function

function Sub_MkvScanClusterPositions(src as object, ctx as object, segData as longinteger, segEnd as longinteger, maxClusters as integer) as object
    out = []
    if maxClusters < 1 then return out
    p0 = segData
    guard = 0
    while p0 + 4 <= segEnd and out.Count() < maxClusters and guard < 64
        guard = guard + 1
        if Str_Of(src.err) <> "" then exit while
        hdr = Sub_CtxGet(ctx, p0, 16)
        if hdr = invalid then exit while
        el = Sub_EbmlHeader(hdr, 0, hdr.Count())
        if not el.ok or el.unknown then exit while
        if el.id = &h1F43B675 then
            out.Push(p0 - segData)
            if el.size <= 0 then exit while
            p0 = p0 + el.headerLen + el.size
        else
            if el.size <= 0 then exit while
            p0 = p0 + el.headerLen + el.size
        end if
        if p0 > segEnd then exit while
    end while
    return out
end function

function Sub_PickEvenly(list as object, maxN as integer) as object
    out = []
    n = list.Count()
    if n = 0 or maxN < 1 then return out
    if n <= maxN
        for each v in list
            out.Push(v)
        end for
        return out
    end if
    for i = 0 to maxN - 1
        idx = Int(i * n / maxN)
        if idx >= n then idx = n - 1
        out.Push(list[idx])
    end for
    return out
end function

' ---------- MP4 / MOV progresivo ----------

function Sub_Mp4Box(buf as dynamic, off as integer, limit as integer) as object
    out = { ok: false, size: 0&, type: "", headerLen: 0, dataOff: 0& }
    if off + 8 > limit then return out
    sz = Sub_U32BE(buf, off)
    if sz < 0& then return out
    typ = Sub_ReadStr(buf, off + 4, 4)
    hdr = 8
    if sz = 1&
        if off + 16 > limit then return out
        sz = Sub_U64BE(buf, off + 8)
        if sz < 0& then return out
        hdr = 16
    else if sz = 0&
        sz = limit - off
    end if
    if sz < hdr then return out
    out.ok = true
    out.size = sz
    out.type = typ
    out.headerLen = hdr
    out.dataOff = off * 1& + hdr
    return out
end function

' Devuelve la lista de cajas hijas [ {type, start, dataOff, size, endOff} ] dentro de [start, end).
function Sub_Mp4Children(ctx as object, start as longinteger, endOff as longinteger, maxCount as integer) as object
    out = []
    p0 = start
    count = 0
    while p0 + 8 <= endOff and count < maxCount
        hdrBuf = Sub_CtxGet(ctx, p0, 16)
        if hdrBuf = invalid then exit while
        b = Sub_Mp4Box(hdrBuf, 0, hdrBuf.Count())
        if not b.ok then exit while
        if b.size <= 0 then exit while
        cEnd = p0 + b.size
        if cEnd > endOff then cEnd = endOff
        out.Push({ type: b.type, start: p0, dataOff: p0 + b.headerLen, size: b.size, endOff: cEnd })
        p0 = cEnd
        count = count + 1
    end while
    return out
end function

function Sub_Mp4ParseTrak(ctx as object, trak as object, mdhdOut as object) as object
    res = { isSub: false, handler: "", codec: "", cues: [], reason: "", trackId: 0, timescale: 1000&, language: "" }
    kids = Sub_Mp4Children(ctx, trak.dataOff, trak.endOff, 32)
    mdia = invalid
    for each c in kids
        if c.type = "mdia" then mdia = c
        if c.type = "tkhd"
            tb = Sub_CtxGet(ctx, c.dataOff, 24)
            if tb <> invalid
                ver = Sub_ByteAt(tb, 0)
                off = 12
                if ver = 1 then off = 20
                if off + 4 <= tb.Count() then res.trackId = ToInt(Sub_U32BE(tb, off), 0)
            end if
        end if
    end for
    if mdia = invalid then return res
    mk = Sub_Mp4Children(ctx, mdia.dataOff, mdia.endOff, 16)
    hdlr = invalid
    mdhd = invalid
    minf = invalid
    for each c in mk
        if c.type = "hdlr" then hdlr = c
        if c.type = "mdhd" then mdhd = c
        if c.type = "minf" then minf = c
    end for
    if hdlr <> invalid
        hb = Sub_CtxGet(ctx, hdlr.dataOff, 12)
        if hb <> invalid and hb.Count() >= 12
            res.handler = Sub_ReadStr(hb, 8, 4)
        end if
    else
        return res
    end if
    if mdhd <> invalid
        mb = Sub_CtxGet(ctx, mdhd.dataOff, 32)
        if mb <> invalid and mb.Count() >= 20
            ver = Sub_ByteAt(mb, 0)
            if ver = 1
                if mb.Count() >= 32
                    res.timescale = Sub_U32BE(mb, 20)
                    lang = Sub_U16BE(mb, 28)
                    res.language = Sub_Mp4Lang(lang)
                end if
            else
                res.timescale = Sub_U32BE(mb, 12)
                lang = Sub_U16BE(mb, 20)
                res.language = Sub_Mp4Lang(lang)
            end if
            if res.timescale <= 0& then res.timescale = 1000&
        end if
    end if
    if res.handler <> "sbtl" and res.handler <> "text" and res.handler <> "subt"
        return res
    end if
    res.isSub = true
    if minf = invalid then
        res.reason = "mp4_tables_missing"
        return res
    end if
    nk = Sub_Mp4Children(ctx, minf.dataOff, minf.endOff, 16)
    stbl = invalid
    for each c in nk
        if c.type = "stbl" then stbl = c
    end for
    if stbl = invalid then
        res.reason = "mp4_tables_missing"
        return res
    end if
    boxes = Sub_Mp4Children(ctx, stbl.dataOff, stbl.endOff, 24)
    byType = {}
    for each c in boxes
        if not byType.DoesExist(c.type) then byType[c.type] = c
    end for
    if not byType.DoesExist("stsd") then
        res.reason = "mp4_tables_missing"
        return res
    end if
    sd = byType.stsd
    sdBuf = Sub_CtxGet(ctx, sd.dataOff, 24)
    if sdBuf = invalid or sdBuf.Count() < 16
        res.reason = "mp4_tables_missing"
        return res
    end if
    entryCount = Sub_U32BE(sdBuf, 4)
    if entryCount <= 0& then
        res.reason = "no_text_track"
        return res
    end if
    res.codec = Sub_ReadStr(sdBuf, 12, 4)
    if res.codec <> "tx3g" and res.codec <> "wvtt" and res.codec <> "text"
        res.reason = "unsupported_codec"
        return res
    end if
    if not byType.DoesExist("stts") or not byType.DoesExist("stsz")
        res.reason = "mp4_tables_missing"
        return res
    end if
    stts = byType.stts
    sttsLenLong = stts.endOff - stts.dataOff
    sttsLen = 262144
    if sttsLenLong < 262144& then sttsLen = ToInt(sttsLenLong, 0)
    sttsBuf = Sub_CtxGet(ctx, stts.dataOff, sttsLen)
    if sttsBuf = invalid or sttsBuf.Count() < 8
        res.reason = "mp4_tables_missing"
        return res
    end if
    entryN = ToInt(Sub_U32BE(sttsBuf, 4), 0)
    if entryN < 0 then entryN = 0
    maxEntries = (sttsBuf.Count() - 8) \ 8
    if entryN > maxEntries then entryN = maxEntries
    cues = []
    totalTicks = 0.0
    maxCues = 3000
    for e = 0 to entryN - 1
        base = 8 + e * 8
        sc = ToInt(Sub_U32BE(sttsBuf, base), 0)
        sd = Sub_U32BE(sttsBuf, base + 4)
        if sd < 0& then sd = 0&
        for k = 0 to sc - 1
            if cues.Count() >= maxCues then exit for
            startMs = (totalTicks * 1000.0) / ToDoubleSafe(res.timescale)
            totalTicks = totalTicks + sd
            endMs = (totalTicks * 1000.0) / ToDoubleSafe(res.timescale)
            if endMs <= startMs then endMs = startMs + 1.0
            cues.Push({ startMs: startMs, endMs: endMs, text: "" })
        end for
        if cues.Count() >= maxCues then exit for
    end for
    ' Consistencia minima de tablas de muestras (sin tocar mdat).
    stsz = byType.stsz
    szBuf = Sub_CtxGet(ctx, stsz.dataOff, 12)
    sampleCount = 0
    if szBuf <> invalid and szBuf.Count() >= 12 then sampleCount = ToInt(Sub_U32BE(szBuf, 8), 0)
    chunkCount = 0
    if byType.DoesExist("stco")
        cb = Sub_CtxGet(ctx, byType.stco.dataOff, 8)
        if cb <> invalid and cb.Count() >= 8 then chunkCount = ToInt(Sub_U32BE(cb, 4), 0)
    else if byType.DoesExist("co64")
        cb = Sub_CtxGet(ctx, byType.co64.dataOff, 8)
        if cb <> invalid and cb.Count() >= 8 then chunkCount = ToInt(Sub_U32BE(cb, 4), 0)
    end if
    if sampleCount > 0 and cues.Count() > sampleCount then
        trimmed = []
        for i = 0 to sampleCount - 1
            trimmed.Push(cues[i])
        end for
        cues = trimmed
    end if
    if cues.Count() = 0 or (chunkCount = 0 and (byType.DoesExist("stco") or byType.DoesExist("co64")))
        res.reason = "no_text_track"
        return res
    end if
    res.cues = cues
    if mdhdOut <> invalid
        mdhdOut.timescale = res.timescale
        mdhdOut.sampleCount = sampleCount
        mdhdOut.chunkCount = chunkCount
    end if
    return res
end function

function ToDoubleSafe(v as longinteger) as double
    if v <= 0& then return 1.0
    return v * 1.0
end function

function Sub_Mp4Lang(packed as longinteger) as string
    if packed <= 0& then return ""
    a = ToInt((packed >> 10) and 31, 0) + 96
    b = ToInt((packed >> 5) and 31, 0) + 96
    c = ToInt(packed and 31, 0) + 96
    s = Chr(a) + Chr(b) + Chr(c)
    if s = "und" then return "und"
    return s
end function

function Sub_Mp4ChplTry(buf as dynamic, off as integer, limit as integer) as dynamic
    if off < 0 or off >= limit then return invalid
    cnt = Sub_ByteAt(buf, off)
    if cnt <= 0 or cnt > 200 then return invalid
    out = []
    p = off + 1
    for i = 0 to cnt - 1
        if p + 9 > limit then return invalid
        ticks = Sub_U64BE(buf, p)
        if ticks < 0& then return invalid
        tlen = Sub_ByteAt(buf, p + 8)
        p = p + 9
        if tlen < 0 or p + tlen > limit then return invalid
        title = ""
        if tlen > 0 then title = Sub_ReadStr(buf, p, tlen)
        out.Push({ startMs: ticks / 10000.0, title: title.Trim() })
        p = p + tlen
    end for
    return out
end function

function Sub_Mp4ChplChapters(buf as dynamic, start as integer, count as integer) as object
    limit = start + count
    if limit > Sub_BufLen(buf) then limit = Sub_BufLen(buf)
    ' Formato Nero: fullbox version/flags (4) + reservado (4) + count (1).
    list = Sub_Mp4ChplTry(buf, start + 8, limit)
    if list = invalid then list = Sub_Mp4ChplTry(buf, start + 4, limit)
    if list = invalid then return []
    return Sub_ChaptersNormalize(list)
end function

function Sub_Mp4ScanChpl(ctx as object, start as longinteger, endOff as longinteger, depth as integer) as object
    out = []
    if depth > 3 then return out
    kids = Sub_Mp4Children(ctx, start, endOff, 64)
    for each c in kids
        if c.type = "chpl"
            cnt = 65536
            span = c.endOff - c.dataOff
            if span < 65536& then cnt = ToInt(span, 0)
            if cnt > 0
                buf = Sub_CtxGet(ctx, c.dataOff, cnt)
                if buf <> invalid then out = Sub_Mp4ChplChapters(buf, 0, buf.Count())
            end if
        else if c.type = "udta"
            out = Sub_Mp4ScanChpl(ctx, c.dataOff, c.endOff, depth + 1)
        else if c.type = "meta"
            out = Sub_Mp4ScanChpl(ctx, c.dataOff + 4, c.endOff, depth + 1)
        end if
        if out.Count() > 0 then exit for
    end for
    return out
end function

' Modo ligero: solo cabecera/Tracks/Chapters (MKV) o moov/chpl (MP4), sin clusters ni mdat.
function Sub_ParseMkvChaptersOnly(src as object, ctx as object) as object
    out = { ok: false, kind: "mkv", reason: "", cues: [], tracks: [], chapters: [], chaptersReason: "no_chapters", info: {}, stats: {} }
    head = Sub_CtxGet(ctx, 0&, 16)
    if head = invalid then
        out.reason = "range_read_failed"
        return out
    end if
    ebml = Sub_EbmlHeader(head, 0, head.Count())
    if not ebml.ok or ebml.id <> &h1A45DFA3 then
        out.reason = "invalid_ebml"
        return out
    end if
    segOff = ebml.dataOff + ebml.size
    segHead = Sub_CtxGet(ctx, segOff, 16)
    if segHead = invalid then
        out.reason = "invalid_segment"
        return out
    end if
    seg = Sub_EbmlHeader(segHead, 0, segHead.Count())
    if not seg.ok or seg.id <> &h18538067 then
        out.reason = "invalid_segment"
        return out
    end if
    segData = segOff + seg.dataOff
    segEnd = src.size
    if not seg.unknown
        cand = segData + seg.size
        if cand < segEnd then segEnd = cand
    end if
    prefLangs = src.prefLangs
    if type(prefLangs) <> "roArray" then prefLangs = []
    seek = {}
    chapters = []
    firstEnd = src.win
    if firstEnd > segEnd then firstEnd = segEnd
    p0 = segData
    guard = 0
    while p0 + 4 <= firstEnd and guard < 64
        guard = guard + 1
        hdr = Sub_CtxGet(ctx, p0, 16)
        if hdr = invalid then exit while
        el = Sub_EbmlHeader(hdr, 0, hdr.Count())
        if not el.ok or el.unknown then exit while
        absData = p0 + el.headerLen
        elEnd = absData + el.size
        if elEnd > segEnd then elEnd = segEnd
        if el.id = &h114D9B74
            cnt = 131072
            if el.size < 131072& then cnt = ToInt(el.size, 0)
            content = Sub_CtxGet(ctx, absData, cnt)
            if content <> invalid then Sub_MkvSeekHead(content, 0, content.Count(), seek)
        else if el.id = &h1043A770
            cnt = 131072
            if el.size < 131072& then cnt = ToInt(el.size, 0)
            content = Sub_CtxGet(ctx, absData, cnt)
            if content <> invalid then chapters = Sub_MkvChapters(content, 0, content.Count(), prefLangs)
        end if
        if elEnd <= p0 then exit while
        p0 = elEnd
        if p0 >= firstEnd then exit while
    end while
    if chapters.Count() = 0
        chKey = (&h1043A770).ToStr()
        if seek.DoesExist(chKey)
            abs = segData + seek[chKey]
            hdr = Sub_CtxGet(ctx, abs, 16)
            if hdr <> invalid
                el = Sub_EbmlHeader(hdr, 0, hdr.Count())
                if el.ok and el.id = &h1043A770 and not el.unknown
                    cnt = 131072
                    if el.size < 131072& then cnt = ToInt(el.size, 0)
                    content = Sub_CtxGet(ctx, abs + el.headerLen, cnt)
                    if content <> invalid then chapters = Sub_MkvChapters(content, 0, content.Count(), prefLangs)
                end if
            end if
        end if
    end if
    out.ok = true
    out.chapters = chapters
    if chapters.Count() > 0
        out.chaptersReason = ""
        out.info = { source: "chapters", count: chapters.Count() }
    else
        out.reason = "no_chapters"
    end if
    return out
end function

function Sub_ParseMp4ChaptersOnly(src as object, ctx as object) as object
    out = { ok: false, kind: "mp4", reason: "", cues: [], tracks: [], chapters: [], chaptersReason: "no_chapters", info: {}, stats: {} }
    p0 = 0&
    moov = invalid
    guard = 0
    size = src.size
    while p0 + 8 <= size and guard < 64
        guard = guard + 1
        hdrBuf = Sub_CtxGet(ctx, p0, 16)
        if hdrBuf = invalid then
            out.reason = "range_read_failed"
            return out
        end if
        b = Sub_Mp4Box(hdrBuf, 0, hdrBuf.Count())
        if not b.ok then
            out.reason = "invalid_atom"
            return out
        end if
        if b.type = "moof"
            out.reason = "fragmented_mp4"
            return out
        end if
        if b.type = "moov"
            moov = { type: "moov", start: p0, dataOff: p0 + b.headerLen, size: b.size, endOff: p0 + b.size }
            if moov.endOff > size then moov.endOff = size
            exit while
        end if
        if b.size <= 0 then exit while
        p0 = p0 + b.size
    end while
    if moov = invalid then
        out.reason = "moov_not_found"
        return out
    end if
    chapters = Sub_Mp4ScanChpl(ctx, moov.dataOff, moov.endOff, 0)
    out.ok = true
    out.chapters = chapters
    if chapters.Count() > 0
        out.chaptersReason = ""
        out.info = { source: "chpl", count: chapters.Count() }
    else
        out.reason = "no_chapters"
    end if
    return out
end function

function Sub_ParseChapters(src as object) as object
    out = { ok: false, kind: "", reason: "", chapters: [], info: {}, stats: {} }
    if src = invalid or type(src) <> "roAssociativeArray" then
        out.reason = "invalid_source"
        return out
    end if
    if type(src.headers) <> "roAssociativeArray" then src.headers = {}
    if src.win = invalid or ToInt(src.win, 0) <= 0 then src.win = 65536
    if src.maxReq = invalid then src.maxReq = 2
    if src.maxBytes = invalid then src.maxBytes = 196608&
    if src.maxClusters = invalid then src.maxClusters = 0
    if src.reqCount = invalid then src.reqCount = 0
    if src.bytesUsed = invalid then src.bytesUsed = 0
    if src.err = invalid then src.err = ""
    if Bool_Of(src.mem, false)
        if src.size = invalid or src.size <= 0 then src.size = Sub_BufLen(src.bytes)
    end if
    if src.size = invalid or src.size <= 0 then
        out.reason = "invalid_size"
        return out
    end if
    rj = Sub_UrlRejectReason(Str_Of(src.url))
    if rj <> "" then
        out.reason = rj
        return out
    end if
    ctx = Sub_CtxNew(src)
    head = Sub_CtxGet(ctx, 0&, 64)
    if head = invalid then
        out.reason = "range_read_failed"
        if Str_Of(src.err) <> "" then out.reason = Str_Of(src.err)
        out.stats = { requests: ToInt(src.reqCount, 0), bytes: ToInt(src.bytesUsed, 0) }
        return out
    end if
    fmt = Sub_DetectFormatFromHead(head, Str_Of(src.url))
    if fmt = "mkv"
        out = Sub_ParseMkvChaptersOnly(src, ctx)
    else if fmt = "mp4"
        out = Sub_ParseMp4ChaptersOnly(src, ctx)
    else
        out.reason = fmt
    end if
    if out = invalid then out = { ok: false, kind: "", reason: "parse_error", chapters: [] }
    if Str_Of(src.err) <> ""
        er = Str_Of(src.err)
        if er = "budget_requests" or er = "budget_bytes" or er = "cancelled"
            out.ok = false
            out.reason = er
        end if
    end if
    if not Bool_Of(out.ok, false) and Str_Of(src.err) <> ""
        er = Str_Of(src.err)
        if er = "budget_requests" or er = "budget_bytes" or er = "cancelled" then out.reason = er
    end if
    out.stats = { requests: ToInt(src.reqCount, 0), bytes: ToInt(src.bytesUsed, 0) }
    if type(out.chapters) <> "roArray" then out.chapters = []
    if out.reason = invalid then out.reason = ""
    return out
end function

function Sub_ParseMp4(src as object, ctx as object) as object
    out = { ok: false, kind: "mp4", reason: "", cues: [], tracks: [], chapters: [], chaptersReason: "no_chapters", info: {}, stats: {} }
    p0 = 0&
    moov = invalid
    guard = 0
    size = src.size
    while p0 + 8 <= size and guard < 64
        guard = guard + 1
        hdrBuf = Sub_CtxGet(ctx, p0, 16)
        if hdrBuf = invalid then
            out.reason = "range_read_failed"
            return out
        end if
        b = Sub_Mp4Box(hdrBuf, 0, hdrBuf.Count())
        if not b.ok then
            out.reason = "invalid_atom"
            return out
        end if
        if b.type = "moof"
            out.reason = "fragmented_mp4"
            return out
        end if
        if b.type = "moov"
            moov = { type: "moov", start: p0, dataOff: p0 + b.headerLen, size: b.size, endOff: p0 + b.size }
            if moov.endOff > size then moov.endOff = size
            exit while
        end if
        if b.size <= 0 then exit while
        p0 = p0 + b.size
    end while
    if moov = invalid then
        out.reason = "moov_not_found"
        return out
    end if
    mk = Sub_Mp4Children(ctx, moov.dataOff, moov.endOff, 64)
    for each c in mk
        if c.type = "mvex"
            out.reason = "fragmented_mp4"
            return out
        end if
    end for
    tracks = []
    chosen = invalid
    subReason = ""
    for each c in mk
        if c.type <> "trak" then continue for
        tr = Sub_Mp4ParseTrak(ctx, c, invalid)
        if tr.isSub
            tracks.Push({ number: tr.trackId, handler: tr.handler, codec: tr.codec, language: tr.language, type: 17, cues: tr.cues.Count(), reason: tr.reason })
            if chosen = invalid and tr.reason = "" and tr.cues.Count() > 0
                chosen = { tr: tr, box: c }
            end if
            if subReason = "" and tr.reason <> "" and tr.reason <> "no_text_track" then subReason = tr.reason
        end if
    end for
    out.tracks = tracks
    chapters = []
    for each c in mk
        if c.type = "chpl"
            cnt = 65536
            span = c.endOff - c.dataOff
            if span < 65536& then cnt = ToInt(span, 0)
            if cnt > 0
                buf = Sub_CtxGet(ctx, c.dataOff, cnt)
                if buf <> invalid then chapters = Sub_Mp4ChplChapters(buf, 0, buf.Count())
            end if
        else if c.type = "udta"
            chapters = Sub_Mp4ScanChpl(ctx, c.dataOff, c.endOff, 1)
        else if c.type = "meta"
            chapters = Sub_Mp4ScanChpl(ctx, c.dataOff + 4, c.endOff, 1)
        end if
        if chapters.Count() > 0 then exit for
    end for
    out.chapters = chapters
    if chapters.Count() > 0 then out.chaptersReason = "" else out.chaptersReason = "no_chapters"
    if chosen = invalid
        if subReason <> "" then out.reason = subReason else out.reason = "no_text_track"
        return out
    end if
    tr = chosen.tr
    out.cues = Sub_FinalizeRefCues(tr.cues)
    out.info = { source: "stts", track: tr.trackId, codec: tr.codec, handler: tr.handler, language: tr.language, timescale: tr.timescale, samples: tr.cues.Count() }
    out.ok = true
    return out
end function
