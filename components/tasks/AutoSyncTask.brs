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

function AsTmp_WaitTransfer(t as object, port as object, timeoutMs as integer) as dynamic
    started = CreateObject("roTimespan")
    while started.TotalMilliseconds() < timeoutMs
        if Bool_Of(m.top.cancel, false)
            t.AsyncCancel()
            return invalid
        end if
        msg = wait(200, port)
        if type(msg) = "roUrlEvent" then return msg
    end while
    t.AsyncCancel()
    return invalid
end function

' Hace la peticion Range y devuelve {ok, code, heads, bytes, reason}.
function AsTmp_HttpRange(src as object, start as longinteger, endOff as longinteger) as object
    out = { ok: false, code: 0, heads: {}, bytes: invalid, reason: "" }
    if Bool_Of(m.top.cancel, false)
        out.reason = "cancelled"
        return out
    end if
    port = CreateObject("roMessagePort")
    t = CreateObject("roUrlTransfer")
    t.SetUrl(src.url)
    t.SetPort(port)
    t.RetainBodyOnError(true)
    t.SetRequest("GET")
    if LCase(Left(src.url, 6)) = "https:" then t.SetCertificatesFile("common:/certs/ca-bundle.crt")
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
    msg = AsTmp_WaitTransfer(t, port, ToInt(src.timeoutMs, 8000))
    if msg = invalid
        DeleteFile(path)
        if Bool_Of(m.top.cancel, false) then out.reason = "cancelled" else out.reason = "timeout"
        return out
    end if
    out.code = msg.GetResponseCode()
    out.heads = msg.GetResponseHeaders()
    bytes = CreateObject("roByteArray")
    if not bytes.ReadFile(path) then bytes = CreateObject("roByteArray")
    DeleteFile(path)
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
function AsTmp_Open(src as object) as boolean
    rj = Sub_UrlRejectReason(src.url)
    if rj <> "" then
        src.err = rj
        return false
    end if
    wantEnd = ToInt(src.win, 0) - 1
    if wantEnd < 0 then wantEnd = 65535
    r = AsTmp_HttpRange(src, 0&, wantEnd)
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

function AsTmp_CacheGet(key as string) as dynamic
    cached = invalid
    try
        cached = St_Get(key, invalid)
    catch e
        cached = invalid
    end try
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
    rec = { o: offsetMs, s: scale, t: now }
    try
        St_Set(key, rec)
    catch e
    end try
end sub

sub execute()
    t0 = CreateObject("roTimespan")
    m.top.cancel = false
    subUrl = Str_Of(m.top.subUrl).Trim()
    streamUrl = Str_Of(m.top.streamUrl).Trim()
    cues = m.top.subCues
    if type(cues) <> "roArray" then cues = []
    prof = Perf_Profile()
    budget = Sub_BudgetFor(prof)
    out = { ok: false, applied: false, offsetMs: 0&, scale: 1.0, confidence: 0.0, reason: "init", cues: [], info: {}, source: "network", ms: 0 }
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
        offMs = cached.o
        sc = cached.s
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
        out.ms = Int(t0.TotalMilliseconds())
        Dbg_Log("sub autosync cache hit offset=" + offMs.ToStr() + " scale=1" + " ms=" + out.ms.ToStr())
        Dbg_Log("sub autosync apply offset=" + offMs.ToStr() + " scale=" + sc.ToStr() + " ms=" + out.ms.ToStr() + " source=cache")
        m.top.result = out
        return
    end if
    src = {
        mem: false
        url: streamUrl
        size: 0&
        win: budget.win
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
    parsed = Sub_Parse(src)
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
