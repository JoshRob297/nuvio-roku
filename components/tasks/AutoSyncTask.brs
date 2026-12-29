' AutoSyncTask.brs - Fase 5C: Extraccion por HTTP Range + AutoSync en Task.
' Todo el trabajo de red y parseo ocurre fuera del Render Thread.

sub init()
    m.top.functionName = "execute"
end sub

function AsTmp_Host(url as string) as string
    at = Instr(1, url, "//")
    rest = url
    if at > 0 then rest = Mid(url, at + 2)
    cut = Instr(1, rest, "/")
    if cut > 0 then rest = Left(rest, cut - 1)
    cut = Instr(1, rest, "?")
    if cut > 0 then rest = Left(rest, cut - 1)
    cut = Instr(1, rest, "@")
    if cut > 0 then rest = Mid(rest, cut + 1)
    return rest
end function

function AsTmp_UrlBase(url as string) as string
    u = url
    q = Instr(1, u, "?")
    if q > 0 then u = Left(u, q - 1)
    h = Instr(1, u, "#")
    if h > 0 then u = Left(u, h - 1)
    return u
end function

function AsTmp_HeadersMap(arr as dynamic) as object
    map = {}
    if type(arr) = "roArray"
        for each h in arr
            if IsStr(h)
                cut = Instr(1, h, ":")
                if cut > 1
                    k = Left(h, cut - 1).Trim()
                    v = Mid(h, cut + 1).Trim()
                    if k <> "" and LCase(k) <> "range" then map[k] = v
                end if
            end if
        end for
    end if
    return map
end function

function AsTmp_SliceCopy(buf as dynamic, start as integer, count as integer) as object
    out = CreateObject("roByteArray")
    if buf = invalid or count <= 0 then return out
    n = buf.Count()
    if start < 0 then start = 0
    if start >= n then return out
    last = start + count - 1
    if last >= n then last = n - 1
    for i = start to last
        out.Push(buf[i])
    end for
    return out
end function

function AsTmp_FileSize(path as string) as longinteger
    try
        fs = CreateObject("roFileSystem")
        st = fs.Stat(path)
        if type(st) = "roAssociativeArray" and st.size <> invalid
            t = type(st.size)
            if t = "Integer" or t = "LongInteger" or t = "Float" or t = "Double"
                if st.size < 0 then return -1&
                return st.size * 1&
            end if
        end if
    catch e
    end try
    return -1&
end function

' Espera la transferencia con limite de tiempo y de bytes en el archivo tmp.
function AsTmp_WaitTransfer(t as object, port as object, timeoutMs as integer, path as string, capBytes as integer) as object
    started = CreateObject("roTimespan")
    while started.TotalMilliseconds() < timeoutMs
        if Bool_Of(m.top.cancel, false)
            t.AsyncCancel()
            return { msg: invalid, reason: "cancelled" }
        end if
        msg = wait(100, port)
        if type(msg) = "roUrlEvent" then return { msg: msg, reason: "" }
        if capBytes > 0
            sz = AsTmp_FileSize(path)
            if sz > capBytes * 1&
                t.AsyncCancel()
                return { msg: invalid, reason: "unexpected_body" }
            end if
        end if
    end while
    t.AsyncCancel()
    return { msg: invalid, reason: "timeout" }
end function

' Hace la peticion Range y devuelve {ok, code, heads, bytes, reason}.
' timeoutOverride > 0 permite un timeout corto para la sonda inicial.
function AsTmp_HttpRange(src as object, start as longinteger, endOff as longinteger, timeoutOverride = 0 as integer) as object
    out = { ok: false, code: 0, heads: {}, bytes: invalid, reason: "" }
    if Bool_Of(m.top.cancel, false)
        out.reason = "cancelled"
        return out
    end if
    reqTimeout = timeoutOverride
    if reqTimeout <= 0 then reqTimeout = ToInt(src.timeoutMs, 8000)
    capBytes = ToInt(endOff - start + 1&, 0)
    if capBytes < 1 then capBytes = 1
    port = CreateObject("roMessagePort")
    t = CreateObject("roUrlTransfer")
    t.SetUrl(src.url)
    t.SetPort(port)
    t.RetainBodyOnError(false)
    t.SetRequest("GET")
    t.SetCertificatesFile("common:/certs/ca-bundle.crt")
    hasUa = false
    if type(src.httpHeaders) = "roAssociativeArray"
        for each k in src.httpHeaders
            if LCase(k) = "user-agent" then hasUa = true
            t.AddHeader(k, Str_Of(src.httpHeaders[k]))
        end for
    end if
    if not hasUa then t.AddHeader("User-Agent", "Mozilla/5.0 (Roku) NuvioTV/1.0")
    t.AddHeader("Range", "bytes=" + start.ToStr() + "-" + endOff.ToStr())
    path = "tmp:/autosync_" + CreateObject("roDeviceInfo").GetRandomUUID() + ".bin"
    if not t.AsyncGetToFile(path)
        out.reason = "transfer_start_failed"
        return out
    end if
    src.httpReq = ToInt(src.httpReq, 0) + 1
    w = AsTmp_WaitTransfer(t, port, reqTimeout, path, capBytes)
    msg = w.msg
    if msg = invalid
        DeleteFile(path)
        out.reason = Str_Of(w.reason)
        if out.reason = "" then out.reason = "timeout"
        return out
    end if
    out.code = msg.GetResponseCode()
    out.heads = msg.GetResponseHeaders()
    if out.code <> 206
        DeleteFile(path)
        v0 = Sub_ValidateRangeResponse(out.code, out.heads, 1, start, endOff)
        if v0.reason <> "" then out.reason = v0.reason else out.reason = "http_" + out.code.ToStr()
        return out
    end if
    fsize = AsTmp_FileSize(path)
    if fsize >= 0& and fsize > capBytes * 1&
        DeleteFile(path)
        out.reason = "unexpected_body"
        return out
    end if
    bytes = CreateObject("roByteArray")
    if not bytes.ReadFile(path) then bytes = CreateObject("roByteArray")
    DeleteFile(path)
    if bytes.Count() > capBytes
        out.reason = "unexpected_body"
        return out
    end if
    out.bytes = bytes
    v = Sub_ValidateRangeResponse(out.code, out.heads, bytes.Count(), start, endOff)
    if not v.ok
        out.reason = v.reason
        return out
    end if
    out.ok = true
    out.total = v.total
    return out
end function

' Primera peticion: descubre tamano total y exige 206 + Content-Range.
' Usa rango pequeno y timeout corto dedicado para no descargar un video completo
' si el servidor ignora Range y responde 200.
function AsTmp_Open(src as object) as boolean
    rj = Sub_UrlRejectReason(src.url)
    if rj <> "" then
        src.err = rj
        return false
    end if
    probeLen = ToInt(src.probeLen, 0)
    if probeLen <= 0 then probeLen = 65536
    if probeLen > 65536 then probeLen = 65536
    wantEnd = probeLen - 1
    probeTimeout = ToInt(src.probeTimeoutMs, 2500)
    r = AsTmp_HttpRange(src, 0&, wantEnd, probeTimeout)
    if not r.ok
        src.err = r.reason
        return false
    end if
    if r.total <= 0&
        src.err = "invalid_size"
        return false
    end if
    src.size = r.total
    src.firstBuf = r.bytes
    src.bufStart = 0&
    src.bufBytes = r.bytes
    return true
end function

' Llamada desde Sub_Read (SubtitleContainer) cuando src.mem es false.
function As_RangeRead(src as object, off as longinteger, endOff as longinteger) as dynamic
    if Bool_Of(m.top.cancel, false)
        src.cancelled = true
        src.err = "cancelled"
        return invalid
    end if
    if src.size = invalid or src.size <= 0 then
        src.err = "invalid_size"
        return invalid
    end if
    if endOff >= src.size then endOff = src.size - 1&
    if off < 0& or endOff < off then return invalid
    count = ToInt(endOff - off + 1&, 0)
    firstBuf = src.firstBuf
    if firstBuf <> invalid and firstBuf.Count() > 0
        if off >= 0& and endOff < firstBuf.Count()
            return AsTmp_SliceCopy(firstBuf, ToInt(off, 0), count)
        end if
    end if
    buf = src.bufBytes
    if buf <> invalid and buf.Count() > 0
        bStart = src.bufStart
        if off >= bStart and endOff < bStart + buf.Count()
            return AsTmp_SliceCopy(buf, ToInt(off - bStart, 0), count)
        end if
    end if
    r = AsTmp_HttpRange(src, off, endOff)
    if not r.ok
        src.err = r.reason
        return invalid
    end if
    if r.total <> src.size
        src.err = "size_changed"
        return invalid
    end if
    src.bufStart = off
    src.bufBytes = r.bytes
    src.bufLen = r.bytes.Count()
    return r.bytes
end function

function AsTmp_CacheMap() as object
    raw = invalid
    try
        raw = St_ReadFile("autosync_cache")
    catch e
        raw = invalid
    end try
    map = {}
    if type(raw) = "roAssociativeArray" then map.Append(raw)
    return map
end function

function AsTmp_CacheGet(key as string) as dynamic
    map = AsTmp_CacheMap()
    if not map.DoesExist(key) then return invalid
    cached = map[key]
    if type(cached) <> "roAssociativeArray" then return invalid
    if cached.o = invalid or cached.s = invalid then return invalid
    now = 0
    try
        now = CreateObject("roDateTime").AsSeconds()
    catch e
        now = 0
    end try
    at = ToInt(cached.t, 0)
    if now > 0 and at > 0 and now - at > 30 * 86400 then return invalid
    return cached
end function

sub AsTmp_CacheSet(key as string, offsetMs as longinteger, scale as double)
    now = 0
    try
        now = CreateObject("roDateTime").AsSeconds()
    catch e
        now = 0
    end try
    map = AsTmp_CacheMap()
    if now > 0
        for each k in map.Keys()
            entry = map[k]
            if type(entry) <> "roAssociativeArray" or (ToInt(entry.t, 0) > 0 and now - ToInt(entry.t, 0) > 30 * 86400)
                map.Delete(k)
            end if
        end for
    end if
    map[key] = { o: offsetMs, s: scale, t: now }
    while map.Count() > 120
        oldest = ""
        oldestAt = 2147483647
        for each k in map
            at = 0
            if type(map[k]) = "roAssociativeArray" then at = ToInt(map[k].t, 0)
            if at < oldestAt
                oldestAt = at
                oldest = k
            end if
        end for
        if oldest = "" then exit while
        map.Delete(oldest)
    end while
    try
        St_WriteFile("autosync_cache", map)
    catch e
    end try
end sub

function AsTmp_NowSec() as integer
    now = 0
    try
        now = CreateObject("roDateTime").AsSeconds()
    catch e
        now = 0
    end try
    return now
end function

' ---------- Cache de subs embebidos extraidos (Fase 5C-2) ----------

function AsTmp_EmbCacheMap() as object
    raw = invalid
    try
        raw = St_ReadFile("embedsub_cache")
    catch e
        raw = invalid
    end try
    map = {}
    if type(raw) = "roAssociativeArray" then map.Append(raw)
    return map
end function

function AsTmp_EmbCacheGet(key as string) as dynamic
    map = AsTmp_EmbCacheMap()
    return Emb_CacheGetFromMap(map, key, AsTmp_NowSec())
end function

sub AsTmp_EmbCacheSet(key as string, cues as object, info as dynamic)
    if type(cues) <> "roArray" or cues.Count() = 0 or cues.Count() > 3000 then return
    now = AsTmp_NowSec()
    map = AsTmp_EmbCacheMap()
    if now > 0
        for each k in map.Keys()
            rec = map[k]
            if not Emb_CacheEntryValid(rec, now) then map.Delete(k)
        end for
    end if
    meta = {}
    if type(info) = "roAssociativeArray"
        meta = {
            codec: Str_Of(info.codec)
            language: Str_Of(info.language)
            track: ToInt(info.track, 0)
            kind: Str_Of(info.kind)
        }
    end if
    map[key] = { cues: cues, t: now, info: meta }
    while map.Count() > 20
        oldest = ""
        oldestAt = 2147483647
        for each k in map
            at = 0
            if type(map[k]) = "roAssociativeArray" then at = ToInt(map[k].t, 0)
            if at < oldestAt
                oldestAt = at
                oldest = k
            end if
        end for
        if oldest = "" then exit while
        map.Delete(oldest)
    end while
    try
        St_WriteFile("embedsub_cache", map)
    catch e
    end try
end sub

' Modo embedded: extrae cues de texto del contenedor y los devuelve en {s,e,t}.
sub executeEmbedded(t0 as object)
    streamUrl = Str_Of(m.top.streamUrl).Trim()
    prof = Perf_Profile()
    budget = Emb_BudgetFor(prof)
    out = { ok: false, reason: "init", cues: [], info: {}, track: 0, source: "network", ms: 0, stats: {} }
    if Bool_Of(m.top.cancel, false)
        out.reason = "cancelled"
        out.ms = Int(t0.TotalMilliseconds())
        Dbg_Log("emb sub fallback reason=cancelled ms=" + out.ms.ToStr())
        m.top.result = out
        return
    end if
    if streamUrl = ""
        out.reason = "invalid_input"
        out.ms = Int(t0.TotalMilliseconds())
        Dbg_Log("emb sub fallback reason=invalid_input ms=" + out.ms.ToStr())
        m.top.result = out
        return
    end if
    rj = Sub_UrlRejectReason(streamUrl)
    if rj = "" and Left(LCase(streamUrl), 7) <> "http://" and Left(LCase(streamUrl), 8) <> "https://"
        rj = "no_range"
    end if
    if rj <> ""
        out.reason = rj
        out.ms = Int(t0.TotalMilliseconds())
        Dbg_Log("emb sub fallback reason=" + rj + " ms=" + out.ms.ToStr())
        m.top.result = out
        return
    end if
    trackNum = ToInt(m.top.trackNumber, 0)
    trackIdx = ToInt(m.top.trackIndex, -1)
    pref = Str_Of(m.top.prefLang).Trim()
    key = Emb_CacheKey(AsTmp_UrlBase(streamUrl), trackNum, trackIdx, pref)
    cached = AsTmp_EmbCacheGet(key)
    if cached <> invalid
        out.ok = true
        out.reason = "ok"
        out.source = "cache"
        out.cues = cached.cues
        if type(cached.info) = "roAssociativeArray" then out.info = cached.info
        out.track = trackNum
        out.ms = Int(t0.TotalMilliseconds())
        Dbg_Log("emb sub loaded cues=" + cached.cues.Count().ToStr() + " ms=" + out.ms.ToStr() + " source=cache")
        m.top.result = out
        return
    end if
    Dbg_Log("emb sub start host=" + AsTmp_Host(streamUrl) + " profile=" + prof + " track=" + trackNum.ToStr() + " idx=" + trackIdx.ToStr() + " lang=" + pref)
    src = {
        mem: false
        url: streamUrl
        size: 0&
        win: budget.win
        probeLen: budget.probeBytes
        probeTimeoutMs: budget.probeTimeoutMs
        maxReq: budget.maxReq
        maxBytes: budget.maxBytes
        maxClusters: budget.maxClusters
        timeoutMs: budget.timeoutMs
        reqCount: 0
        bytesUsed: 0
        httpReq: 0
        httpHeaders: AsTmp_HeadersMap(m.top.streamHeaders)
        headers: {}
        err: ""
        cancelled: false
        profile: prof
        trackNumber: trackNum
        trackIndex: trackIdx
    }
    if pref <> "" then src.prefLangs = [pref]
    if not AsTmp_Open(src)
        reason = Str_Of(src.err)
        if reason = "" then reason = "range_open_failed"
        out.reason = reason
        out.ms = Int(t0.TotalMilliseconds())
        Dbg_Log("emb sub fallback reason=" + reason + " ms=" + out.ms.ToStr() + " req=" + ToInt(src.httpReq, 0).ToStr())
        m.top.result = out
        return
    end if
    parsed = Emb_Extract(src)
    elapsed = Int(t0.TotalMilliseconds())
    out.ms = elapsed
    out.stats = { requests: ToInt(src.httpReq, 0), bytes: ToInt(src.bytesUsed, 0) }
    cues = parsed.cues
    if type(cues) <> "roArray" then cues = []
    if Bool_Of(parsed.ok, false) and cues.Count() > 0
        out.ok = true
        out.reason = "ok"
        out.cues = cues
        out.info = parsed.info
        out.track = trackNum
        out.source = "network"
        AsTmp_EmbCacheSet(key, cues, parsed.info)
        codec = ""
        if type(parsed.info) = "roAssociativeArray" then codec = Str_Of(parsed.info.codec)
        Dbg_Log("emb sub loaded cues=" + cues.Count().ToStr() + " ms=" + elapsed.ToStr() + " req=" + ToInt(src.httpReq, 0).ToStr() + " bytes=" + ToInt(src.bytesUsed, 0).ToStr() + " codec=" + codec + " source=network")
    else
        reason = Str_Of(parsed.reason)
        if reason = "" then reason = "no_cues"
        out.ok = false
        out.reason = reason
        out.cues = []
        Dbg_Log("emb sub fallback reason=" + reason + " ms=" + elapsed.ToStr() + " req=" + ToInt(src.httpReq, 0).ToStr() + " bytes=" + ToInt(src.bytesUsed, 0).ToStr())
    end if
    m.top.result = out
end sub

function AsTmp_ChaptersCacheMap() as object
    raw = invalid
    try
        raw = St_ReadFile("chapters_cache")
    catch e
        raw = invalid
    end try
    map = {}
    if type(raw) = "roAssociativeArray" then map.Append(raw)
    return map
end function

function AsTmp_ChaptersCacheGet(key as string) as dynamic
    map = AsTmp_ChaptersCacheMap()
    if not map.DoesExist(key) then return invalid
    cached = map[key]
    if not Ch_CacheValid(cached, AsTmp_NowSec()) then return invalid
    return cached.ch
end function

sub AsTmp_ChaptersCacheSet(key as string, chapters as object)
    if type(chapters) <> "roArray" or chapters.Count() = 0 then return
    now = AsTmp_NowSec()
    map = AsTmp_ChaptersCacheMap()
    if now > 0
        for each k in map.Keys()
            if not Ch_CacheValid(map[k], now) then map.Delete(k)
        end for
    end if
    map[key] = { ch: chapters, t: now }
    while map.Count() > 60
        oldest = ""
        oldestAt = 2147483647
        for each k in map
            at = 0
            if type(map[k]) = "roAssociativeArray" then at = ToInt(map[k].t, 0)
            if at < oldestAt
                oldestAt = at
                oldest = k
            end if
        end for
        if oldest = "" then exit while
        map.Delete(oldest)
    end while
    try
        St_WriteFile("chapters_cache", map)
    catch e
    end try
end sub

' Modo ligero de solo-capitulos: cabecera/Tracks/Chapters (MKV) o moov/chpl (MP4).
sub executeChapters(t0 as object)
    streamUrl = Str_Of(m.top.streamUrl).Trim()
    prof = Perf_Profile()
    budget = Sub_ChaptersBudgetFor(prof)
    out = { ok: false, chapters: [], reason: "init", source: "network", ms: 0, stats: {} }
    if Bool_Of(m.top.cancel, false)
        out.reason = "cancelled"
        out.ms = Int(t0.TotalMilliseconds())
        Dbg_Log("chapters reject reason=cancelled ms=" + out.ms.ToStr())
        m.top.result = out
        return
    end if
    if streamUrl = ""
        out.reason = "invalid_input"
        out.ms = Int(t0.TotalMilliseconds())
        Dbg_Log("chapters reject reason=invalid_input ms=" + out.ms.ToStr())
        m.top.result = out
        return
    end if
    rj = Sub_UrlRejectReason(streamUrl)
    if rj <> ""
        out.reason = rj
        out.ms = Int(t0.TotalMilliseconds())
        Dbg_Log("chapters reject reason=" + rj + " ms=" + out.ms.ToStr())
        m.top.result = out
        return
    end if
    key = Ch_CacheKey(streamUrl)
    cached = AsTmp_ChaptersCacheGet(key)
    if cached <> invalid
        out.ok = true
        out.chapters = cached
        out.reason = "ok"
        out.source = "cache"
        out.ms = Int(t0.TotalMilliseconds())
        Dbg_Log("chapters ok count=" + cached.Count().ToStr() + " ms=" + out.ms.ToStr() + " source=cache")
        m.top.result = out
        return
    end if
    Dbg_Log("chapters start host=" + AsTmp_Host(streamUrl) + " profile=" + prof)
    src = {
        mem: false
        url: streamUrl
        size: 0&
        win: budget.win
        probeLen: budget.probeBytes
        probeTimeoutMs: budget.probeTimeoutMs
        maxReq: budget.maxReq
        maxBytes: budget.maxBytes
        maxClusters: 0
        timeoutMs: budget.timeoutMs
        reqCount: 0
        bytesUsed: 0
        httpReq: 0
        httpHeaders: AsTmp_HeadersMap(m.top.streamHeaders)
        headers: {}
        err: ""
        cancelled: false
    }
    pref = Str_Of(m.top.prefLang).Trim()
    if pref <> "" then src.prefLangs = [pref]
    if not AsTmp_Open(src)
        reason = Str_Of(src.err)
        if reason = "" then reason = "range_open_failed"
        out.reason = reason
        out.ms = Int(t0.TotalMilliseconds())
        Dbg_Log("chapters reject reason=" + reason + " ms=" + out.ms.ToStr() + " req=" + ToInt(src.httpReq, 0).ToStr())
        m.top.result = out
        return
    end if
    parsed = Sub_ParseChapters(src)
    elapsed = Int(t0.TotalMilliseconds())
    out.ms = elapsed
    out.stats = { requests: ToInt(src.httpReq, 0), bytes: ToInt(src.bytesUsed, 0) }
    chapters = parsed.chapters
    if type(chapters) <> "roArray" then chapters = []
    if Bool_Of(parsed.ok, false) and chapters.Count() > 0
        out.ok = true
        out.chapters = chapters
        out.reason = "ok"
        AsTmp_ChaptersCacheSet(key, chapters)
        Dbg_Log("chapters ok count=" + chapters.Count().ToStr() + " ms=" + elapsed.ToStr() + " req=" + ToInt(src.httpReq, 0).ToStr())
    else
        reason = Str_Of(parsed.reason)
        if reason = "" then reason = "no_chapters"
        out.ok = false
        out.chapters = []
        out.reason = reason
        Dbg_Log("chapters reject reason=" + reason + " ms=" + elapsed.ToStr() + " req=" + ToInt(src.httpReq, 0).ToStr())
    end if
    m.top.result = out
end sub

sub execute()
    t0 = CreateObject("roTimespan")
    if LCase(Str_Of(m.top.mode).Trim()) = "chapters"
        executeChapters(t0)
        return
    end if
    if LCase(Str_Of(m.top.mode).Trim()) = "embedded"
        executeEmbedded(t0)
        return
    end if
    subUrl = Str_Of(m.top.subUrl).Trim()
    streamUrl = Str_Of(m.top.streamUrl).Trim()
    cues = m.top.subCues
    if type(cues) <> "roArray" then cues = []
    prof = Perf_Profile()
    budget = Sub_BudgetFor(prof)
    out = { ok: false, applied: false, offsetMs: 0&, scale: 1.0, confidence: 0.0, reason: "init", cues: [], chapters: [], chaptersReason: "", info: {}, source: "network", ms: 0 }
    if Bool_Of(m.top.cancel, false)
        out.reason = "cancelled"
        out.ms = Int(t0.TotalMilliseconds())
        m.top.result = out
        return
    end if
    Dbg_Log("sub autosync start profile=" + prof + " stream=" + AsTmp_Host(streamUrl) + " sub=" + AsTmp_Host(subUrl) + " cues=" + cues.Count().ToStr())
    if streamUrl = "" or subUrl = "" or cues.Count() < 4
        out.reason = "invalid_input"
        out.ms = Int(t0.TotalMilliseconds())
        Dbg_Log("sub autosync reject reason=" + out.reason + " ms=" + out.ms.ToStr())
        m.top.result = out
        return
    end if
    rj = Sub_UrlRejectReason(streamUrl)
    if rj <> ""
        out.reason = rj
        out.ms = Int(t0.TotalMilliseconds())
        Dbg_Log("sub autosync reject reason=" + rj + " ms=" + out.ms.ToStr())
        m.top.result = out
        return
    end if
    key = As_CacheKey(AsTmp_UrlBase(streamUrl), subUrl)
    cached = AsTmp_CacheGet(key)
    if cached <> invalid
        offMs = As_Round(Cdbl(cached.o))
        sc = Cdbl(cached.s)
        if sc <= 0 then sc = 1.0
        newCues = As_RetimeCues(cues, offMs, sc)
        out.ok = true
        out.applied = true
        out.offsetMs = offMs
        out.scale = sc
        out.confidence = 1.0
        out.reason = "ok"
        out.cues = newCues
        out.source = "cache"
        out.info = { source: "cache" }
        chCached = AsTmp_ChaptersCacheGet(Ch_CacheKey(streamUrl))
        if chCached <> invalid
            out.chapters = chCached
            out.chaptersReason = ""
        end if
        out.ms = Int(t0.TotalMilliseconds())
        Dbg_Log("sub autosync cache hit offset=" + offMs.ToStr() + " scale=" + sc.ToStr() + " ms=" + out.ms.ToStr())
        Dbg_Log("sub autosync apply offset=" + offMs.ToStr() + " scale=" + sc.ToStr() + " ms=" + out.ms.ToStr() + " source=cache")
        m.top.result = out
        return
    end if
    src = {
        mem: false
        url: streamUrl
        size: 0&
        win: budget.win
        probeLen: budget.probeBytes
        probeTimeoutMs: budget.probeTimeoutMs
        maxReq: budget.maxReq
        maxBytes: budget.maxBytes
        maxClusters: budget.maxClusters
        timeoutMs: budget.timeoutMs
        reqCount: 0
        bytesUsed: 0
        httpReq: 0
        httpHeaders: AsTmp_HeadersMap(m.top.streamHeaders)
        headers: {}
        err: ""
        cancelled: false
    }
    if not AsTmp_Open(src)
        reason = Str_Of(src.err)
        if reason = "" then reason = "range_open_failed"
        out.reason = reason
        out.ms = Int(t0.TotalMilliseconds())
        Dbg_Log("sub autosync reject reason=" + reason + " ms=" + out.ms.ToStr() + " req=" + ToInt(src.httpReq, 0).ToStr())
        m.top.result = out
        return
    end if
    pref = Str_Of(m.top.prefLang).Trim()
    if pref <> "" then src.prefLangs = [pref]
    parsed = Sub_Parse(src)
    chList = parsed.chapters
    if type(chList) = "roArray" and chList.Count() > 0
        out.chapters = chList
        out.chaptersReason = ""
        AsTmp_ChaptersCacheSet(Ch_CacheKey(streamUrl), chList)
        Dbg_Log("chapters ok count=" + chList.Count().ToStr() + " ms=" + Int(t0.TotalMilliseconds()).ToStr())
    else
        out.chapters = []
        out.chaptersReason = "no_chapters"
    end if
    if not Bool_Of(parsed.ok, false)
        reason = Str_Of(parsed.reason)
        if reason = "" then reason = "parse_failed"
        out.reason = reason
        out.ms = Int(t0.TotalMilliseconds())
        out.info = parsed.info
        Dbg_Log("sub autosync reject reason=" + reason + " ms=" + out.ms.ToStr() + " req=" + ToInt(src.httpReq, 0).ToStr() + " bytes=" + ToInt(src.bytesUsed, 0).ToStr())
        m.top.result = out
        return
    end if
    tol = ToInt(m.top.toleranceMs, 300)
    if tol < 0 then tol = 0
    if tol > 500 then tol = 500
    ret = As_AutoSync(parsed.cues, cues, { toleranceMs: tol })
    out.offsetMs = ret.offsetMs
    out.scale = ret.scale
    out.confidence = ret.confidence
    out.info = ret.info
    out.reason = ret.reason
    elapsed = Int(t0.TotalMilliseconds())
    out.ms = elapsed
    if Bool_Of(ret.ok, false) and Bool_Of(ret.applied, false)
        newCues = As_RetimeCues(cues, ret.offsetMs, ret.scale)
        out.ok = true
        out.applied = true
        out.cues = newCues
        AsTmp_CacheSet(key, ret.offsetMs, ret.scale)
        Dbg_Log("sub autosync apply offset=" + ret.offsetMs.ToStr() + " scale=" + ret.scale.ToStr() + " ms=" + elapsed.ToStr() + " req=" + ToInt(src.httpReq, 0).ToStr() + " bytes=" + ToInt(src.bytesUsed, 0).ToStr())
        Dbg_Log("sub autosync ok offset=" + ret.offsetMs.ToStr() + " scale=" + ret.scale.ToStr() + " ms=" + elapsed.ToStr() + " confidence=" + Int(ret.confidence * 1000).ToStr())
    else if Bool_Of(ret.ok, false)
        out.ok = true
        out.applied = false
        out.reason = Str_Of(ret.reason)
        Dbg_Log("sub autosync hold reason=" + out.reason + " ms=" + elapsed.ToStr())
    else
        out.ok = false
        out.applied = false
        Dbg_Log("sub autosync reject reason=" + Str_Of(ret.reason) + " ms=" + elapsed.ToStr() + " req=" + ToInt(src.httpReq, 0).ToStr() + " bytes=" + ToInt(src.bytesUsed, 0).ToStr())
    end if
    m.top.result = out
end sub
